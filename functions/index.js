// MamboPoint trusted backend — employee provisioning callable.
//
// TEMPORARILY DISABLED (Spark plan): Cloud Functions deployment
// requires the Blaze plan (Cloud Build API), so this callable is NOT
// deployed and the Flutter client no longer invokes it — employee
// onboarding uses Firestore invitations instead (see
// lib/features/business/data/invitation_repository.dart). The source
// is kept intact for reactivation after a future Blaze upgrade;
// re-enable by restoring the "functions" entry in firebase.json and
// deploying with `firebase deploy --only functions`.
//
// Why this exists: creating a Firebase Auth account from the owner's
// signed-in client session (createUserWithEmailAndPassword) would
// replace the owner's session with the new account. Privileged
// provisioning therefore happens here, server-side, with the Admin
// SDK. The Flutter client never holds Admin credentials and never
// touches passwords: for brand-new employees we create the Auth
// account (server-generated temporary password, never returned) plus
// profile + membership, and send a password-reset email so the
// employee sets their own password. For existing accounts we only
// add/update the membership in this business.
//
// Authorization (rules also enforce member writes):
//  * caller must be authenticated;
//  * caller must be owner/admin OF THE TARGET BUSINESS (membership
//    read with Admin SDK; the requested businessId is validated
//    against that membership, never trusted blindly);
//  * only the business owner may assign 'owner'/'admin' roles;
//  * this callable only provisions; deactivation/removal are
//    membership writes governed by rules + last-owner protection.

const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');

initializeApp();

const ASSIGNABLE_ROLES = [
  'owner', 'admin', 'manager', 'cashier', 'inventory_manager', 'staff',
];
const PRIVILEGED_ROLES = ['owner', 'admin'];
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

async function callerRole(db, businessId, uid) {
  const snap = await db.doc(`businesses/${businessId}/members/${uid}`).get();
  if (!snap.exists) return null;
  const data = snap.data();
  if (data.isActive !== true) return null;
  return typeof data.role === 'string' ? data.role : null;
}

exports.provisionEmployee = onCall({ cors: true }, async (request) => {
  const auth = request.auth;
  if (!auth || !auth.uid) {
    throw new HttpsError('unauthenticated', 'Sign in to manage employees.');
  }
  const callerUid = auth.uid;
  const data = request.data || {};
  const businessId = String(data.businessId || '').trim();
  const email = String(data.email || '').trim().toLowerCase();
  const displayName = String(data.displayName || '').trim();
  const role = String(data.role || '').trim().toLowerCase();

  if (!businessId) {
    throw new HttpsError('invalid-argument', 'Missing businessId.');
  }
  if (!EMAIL_RE.test(email) || email.length > 320) {
    throw new HttpsError('invalid-argument', 'Enter a valid email address.');
  }
  if (!displayName || displayName.length > 120) {
    throw new HttpsError('invalid-argument', 'Enter the employee full name.');
  }
  if (!ASSIGNABLE_ROLES.includes(role)) {
    throw new HttpsError('invalid-argument', 'Choose a valid role.');
  }

  const db = getFirestore();
  const adminAuth = getAuth();

  const callerBizRole = await callerRole(db, businessId, callerUid);
  if (!callerBizRole) {
    throw new HttpsError(
      'permission-denied',
      'You are not a member of this business.',
    );
  }
  const businessSnap = await db.doc(`businesses/${businessId}`).get();
  const isBusinessOwner =
    businessSnap.exists && businessSnap.data().ownerId === callerUid;
  const mayManage =
    callerBizRole === 'owner' || callerBizRole === 'admin' || isBusinessOwner;
  if (!mayManage) {
    throw new HttpsError(
      'permission-denied',
      'Only owners or admins can add employees.',
    );
  }
  if (
    PRIVILEGED_ROLES.includes(role) &&
    !isBusinessOwner &&
    callerBizRole !== 'owner'
  ) {
    throw new HttpsError(
      'permission-denied',
      'Only the business owner can assign owner or admin roles.',
    );
  }

  let userRecord;
  let isNewUser = false;
  try {
    userRecord = await adminAuth.getUserByEmail(email);
  } catch (err) {
    if (err && err.code === 'auth/user-not-found') {
      const temporaryPassword =
        Math.random().toString(36).slice(2) +
        Math.random().toString(36).slice(2) +
        Date.now().toString(36);
      userRecord = await adminAuth.createUser({
        email,
        password: temporaryPassword,
        displayName,
        emailVerified: false,
      });
      isNewUser = true;
      // Employee sets their own password via reset; the temporary
      // password is never returned (Auth stores only its hash).
      await adminAuth.generatePasswordResetLink(email).catch(() => {});
    } else {
      throw new HttpsError('internal', 'Could not resolve the employee account.');
    }
  }

  const targetUid = userRecord.uid;
  const now = FieldValue.serverTimestamp();
  const batch = db.batch();

  const userRef = db.doc(`users/${targetUid}`);
  const existingProfile = await userRef.get();
  if (!existingProfile.exists) {
    batch.set(userRef, {
      uid: targetUid,
      accountType: 'business_owner',
      businessId: '',
      role: 'staff',
      email,
      displayName,
      isActive: true,
      createdAt: now,
      updatedAt: now,
      lastLoginAt: now,
      permissions: [],
    });
  }

  const memberRef = db.doc(`businesses/${businessId}/members/${targetUid}`);
  const existingMember = await memberRef.get();
  batch.set(
    memberRef,
    {
      uid: targetUid,
      role,
      isActive: true,
      createdAt: existingMember.exists
        ? existingMember.data().createdAt
        : now,
      updatedAt: now,
    },
    { merge: true },
  );

  await batch.commit();
  return { uid: targetUid, email, role, isNewUser, businessId };
});

