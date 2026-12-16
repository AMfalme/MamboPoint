// Checkout security-rules regression tests (Firebase Emulator Suite).
//
// NOT RUN where authored: no emulator jar was cached locally and no
// installations were permitted. To run (one-time install required):
//   npm i -D @firebase/rules-unit-testing firebase
//   firebase emulators:exec --only firestore \
//     "node --test test/rules/checkout.rules.test.mjs"
//
// Exercises the REAL firestore.rules with seeded tenants, mirroring
// SaleRepository.completeSale writes. Until this runs green in CI, the
// Dart drift guard (test/features/sales/checkout_rules_contract_test.dart)
// is the automated regression net for payload/rules shape.

import { readFileSync } from 'node:fs';
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} from '@firebase/rules-unit-testing';
import {
  doc, setDoc, updateDoc, getDoc, deleteDoc, runTransaction, Timestamp,
} from 'firebase/firestore';

const BIZ = 'biz-a';
const BIZ_B = 'biz-b';
const OWNER = 'owner-1';
const CASHIER = 'cashier-1';
const STAFF = 'staff-1';
const OUTSIDER = 'outsider-1';
let env;

const now = () => Timestamp.now();

function productDoc(overrides = {}) {
  return {
    id: 'p1', businessId: BIZ, ownerId: OWNER,
    name: 'Fresh Tomatoes', nameLower: 'fresh tomatoes',
    nameTokens: ['fr', 'fre', 'fresh'], sku: 'TOM-001', skuLower: 'tom-001',
    barcode: null, categoryId: null, categoryName: null, description: null,
    unit: 'Kg', purchasePrice: 60, sellingPrice: 120,
    stockQuantity: 45, lowStockThreshold: 5,
    imageUrl: null, imagePublicId: null, imageFormat: null,
    imageWidth: null, imageHeight: null, imageResourceType: null,
    isActive: true, isPublic: false,
    createdAt: now(), updatedAt: now(), createdBy: OWNER, updatedBy: OWNER,
    ...overrides,
  };
}

function cashSale(overrides = {}) {
  return {
    id: 'sale-1', businessId: BIZ,
    items: [{
      productId: 'p1', productName: 'Fresh Tomatoes', sku: 'TOM-001',
      unit: 'Kg', unitPrice: 120, quantity: 2, lineTotal: 240,
    }],
    total: 240, itemCount: 1, totalQuantity: 2, soldBy: OWNER,
    paymentMethod: 'cash', amountDue: 240, amountReceived: 1000,
    changeGiven: 760, mpesaTransactionCode: null,
    paymentStatus: 'completed', currency: 'KES',
    createdAt: now(), updatedAt: now(), createdBy: OWNER,
    ...overrides,
  };
}

function movement(overrides = {}) {
  return {
    id: 'mv-1', businessId: BIZ, productId: 'p1', saleId: 'sale-1',
    quantityDelta: -2, resultingStock: 43, reason: 'sale',
    createdBy: OWNER, createdAt: now(),
    ...overrides,
  };
}

function business(id, ownerId) {
  return {
    id, name: 'Shop', ownerId, currency: 'KES', isActive: true,
    createdAt: now(), updatedAt: now(), createdBy: ownerId,
    businessType: 'Grocery', contactEmail: 'a@b.co',
    contactPhone: '0700000000', address: '',
  };
}

async function seed() {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, `businesses/${BIZ}`), business(BIZ, OWNER));
    await setDoc(doc(db, `businesses/${BIZ_B}`), business(BIZ_B, OUTSIDER));
    for (const [uid, role] of [[OWNER, 'owner'], [CASHIER, 'cashier'], [STAFF, 'staff']]) {
      await setDoc(doc(db, `businesses/${BIZ}/members/${uid}`), {
        uid, role, isActive: true, createdAt: now(), updatedAt: now(),
      });
      await setDoc(doc(db, `users/${uid}`), {
        uid, accountType: 'business_owner', businessId: BIZ, role,
        email: `${uid}@x.co`, displayName: uid, isActive: true,
        createdAt: now(), updatedAt: now(), lastLoginAt: now(), permissions: [],
      });
    }
    await setDoc(doc(db, `businesses/${BIZ}/products/p1`), productDoc());
  });
}

before(async () => {
  const rules = readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8');
  env = await initializeTestEnvironment({
    projectId: 'mambo-point-test',
    firestore: { rules, host: '127.0.0.1', port: 8080 },
  });
  await seed();
});

after(async () => { await env.cleanup(); });

const as = (uid) => env.authenticatedContext(uid).firestore();
const productRef = (db) => doc(db, `businesses/${BIZ}/products/p1`);

test('1+4+5+6: owner cash sale writes sale, movement, stock (tx)', async () => {
  const db = as(OWNER);
  const saleRef = doc(db, `businesses/${BIZ}/sales/sale-1`);
  const moveRef = doc(db, `businesses/${BIZ}/inventory_movements/mv-1`);
  await assertSucceeds(runTransaction(db, async (tx) => {
    const snap = await tx.get(productRef(db));
    assert.equal(snap.exists(), true);
    tx.update(productRef(db), { stockQuantity: 43, updatedAt: now(), updatedBy: OWNER });
    tx.set(moveRef, movement());
    tx.set(saleRef, cashSale());
  }));
  assert.equal((await getDoc(saleRef)).exists(), true);
  assert.equal((await getDoc(moveRef)).exists(), true);
  assert.equal((await getDoc(productRef(db))).data().stockQuantity, 43);
});

test('2: cashier reads product and decreases stock (seller path)', async () => {
  const db = as(CASHIER);
  await assertSucceeds(getDoc(productRef(db)));
  await assertSucceeds(updateDoc(productRef(db), {
    stockQuantity: 41, updatedAt: now(), updatedBy: CASHIER,
  }));
});

test('16: staff cannot decrease stock; owner full edit still works', async () => {
  const staffDb = as(STAFF);
  await assertFails(updateDoc(productRef(staffDb), {
    stockQuantity: 1, updatedAt: now(), updatedBy: STAFF,
  }));
  const db = as(OWNER);
  const current = (await getDoc(productRef(db))).data();
  await assertSucceeds(setDoc(productRef(db), {
    ...current, stockQuantity: 50, updatedAt: now(), updatedBy: OWNER,
  }));
});

test('3: M-PESA recorded with code (never verified)', async () => {
  const db = as(OWNER);
  await assertSucceeds(setDoc(doc(db, `businesses/${BIZ}/sales/sale-mpesa`), cashSale({
    id: 'sale-mpesa', paymentMethod: 'mpesa', amountReceived: 240,
    changeGiven: 0, mpesaTransactionCode: 'QK7X2ABC123',
    paymentStatus: 'recorded',
  })));
});

test('7: atomic batch - one bad write rejects the whole transaction', async () => {
  const db = as(OWNER);
  const beforeStock = (await getDoc(productRef(db))).data().stockQuantity;
  await assertFails(runTransaction(db, async (tx) => {
    tx.update(productRef(db), {
      stockQuantity: beforeStock - 1, updatedAt: now(), updatedBy: OWNER,
    });
    tx.set(doc(db, `businesses/${BIZ}/sales/sale-bad`), cashSale({
      id: 'sale-bad', paymentMethod: 'mpesa', paymentStatus: 'completed',
      amountReceived: 240, changeGiven: 0, mpesaTransactionCode: 'QK7X2ABC123',
    }));
  }));
  assert.equal((await getDoc(productRef(db))).data().stockQuantity, beforeStock);
});

test('8: negative resulting stock rejected by update rule', async () => {
  const db = as(OWNER);
  await assertFails(updateDoc(productRef(db), {
    stockQuantity: -1, updatedAt: now(), updatedBy: OWNER,
  }));
});

test('9+10: unauthorized and cross-business sale creation denied', async () => {
  await assertFails(setDoc(
    doc(as(OUTSIDER), `businesses/${BIZ}/sales/x1`), cashSale({ id: 'x1' })));
  await assertFails(setDoc(
    doc(as(OWNER), `businesses/${BIZ_B}/sales/x2`),
    cashSale({ id: 'x2', businessId: BIZ_B })));
  const anon = env.unauthenticatedContext().firestore();
  await assertFails(setDoc(doc(anon, `businesses/${BIZ}/sales/x3`), cashSale({ id: 'x3' })));
});

test('11+12: stock increase and price change via checkout denied', async () => {
  const db = as(OWNER);
  const cur = (await getDoc(productRef(db))).data().stockQuantity;
  await assertFails(updateDoc(productRef(db), {
    stockQuantity: cur + 5, updatedAt: now(), updatedBy: OWNER,
  }));
  await assertFails(updateDoc(productRef(db), {
    stockQuantity: cur - 1, sellingPrice: 999, updatedAt: now(), updatedBy: OWNER,
  }));
});

test('13: arbitrary movement creation denied', async () => {
  const db = as(OWNER);
  await assertFails(setDoc(
    doc(db, `businesses/${BIZ}/inventory_movements/bad1`),
    movement({ id: 'bad1', quantityDelta: 5 })));
  await assertFails(setDoc(
    doc(db, `businesses/${BIZ}/inventory_movements/bad2`),
    movement({ id: 'bad2', createdBy: CASHIER })));
  await assertFails(setDoc(
    doc(as(STAFF), `businesses/${BIZ}/inventory_movements/bad3`),
    movement({ id: 'bad3', createdBy: STAFF })));
});

function adjustmentMovement(overrides = {}) {
  return {
    id: 'adj-1', businessId: BIZ, productId: 'p1', saleId: null,
    quantityDelta: 5, resultingStock: 50, previousStock: 45,
    adjustmentType: 'increase', reasonCode: 'opening_stock',
    notes: null, reference: null, reason: 'adjustment',
    createdBy: OWNER, createdAt: now(),
    ...overrides,
  };
}

test('17: inventory manager adjusts stock + movement atomically', async () => {
  const db = as(OWNER);
  const productRef = doc(db, `businesses/${BIZ}/products/p1`);
  const moveRef = doc(db, `businesses/${BIZ}/inventory_movements/adj-1`);
  const current = (await getDoc(productRef)).data().stockQuantity;
  await assertSucceeds(runTransaction(db, async (tx) => {
    tx.update(productRef, {
      stockQuantity: current + 5, updatedAt: now(), updatedBy: OWNER,
      stockAdjustmentId: 'adj-1',
    });
    tx.set(moveRef, adjustmentMovement({
      previousStock: current, resultingStock: current + 5,
    }));
  }));
  assert.equal((await getDoc(productRef)).data().stockQuantity, current + 5);
});

test('18: cashier cannot adjust stock or forge adjustment movements', async () => {
  const cashierDb = as(CASHIER);
  await assertFails(setDoc(
    doc(cashierDb, `businesses/${BIZ}/inventory_movements/adj-c1`),
    adjustmentMovement({ id: 'adj-c1', createdBy: CASHIER },
  )));
  await assertFails(updateDoc(productRef(cashierDb), {
    stockQuantity: 999, updatedAt: now(), updatedBy: CASHIER,
    stockAdjustmentId: 'adj-c1',
  }));
});

test('19: adjustment without paired movement (or mismatched) rejected', async () => {
  const db = as(OWNER);
  await assertFails(updateDoc(productRef(db), {
    stockQuantity: 999, updatedAt: now(), updatedBy: OWNER,
    stockAdjustmentId: 'missing-movement',
  }));
  // Movement whose product link disagrees with the stock write.
  await assertFails(runTransaction(db, async (tx) => {
    tx.update(productRef(db), {
      stockQuantity: 12, updatedAt: now(), updatedBy: OWNER,
      stockAdjustmentId: 'adj-x',
    });
    tx.set(doc(db, `businesses/${BIZ}/inventory_movements/adj-x`),
      adjustmentMovement({ id: 'adj-x', resultingStock: 50 }));
  }));
});

test('20: category CRUD permissions (manager ok, cashier/staff no)', async () => {
  const cat = (id) => ({
    id, name: 'Vegetables', nameLower: 'vegetables', description: null,
    isActive: true, createdAt: now(), updatedAt: now(),
    createdBy: OWNER, updatedBy: OWNER,
  });
  await assertSucceeds(setDoc(doc(as(OWNER), `businesses/${BIZ}/categories/c-ok`), cat('c-ok')));
  await assertFails(setDoc(doc(as(CASHIER), `businesses/${BIZ}/categories/c-no`), cat('c-no')));
  await assertFails(setDoc(doc(as(STAFF), `businesses/${BIZ}/categories/c-no2`), cat('c-no2')));
  await assertFails(setDoc(doc(as(OUTSIDER), `businesses/${BIZ}/categories/c-no3`), cat('c-no3')));
  // Hard delete denied for everyone (deactivation only).
  await assertFails(deleteDoc(doc(as(OWNER), `businesses/${BIZ}/categories/c-ok`)));
});

test('21: member management - escalation + last-owner guards', async () => {
  const member = (uid, role, over = {}) => ({
    uid, role, isActive: true, createdAt: now(), updatedAt: now(), ...over,
  });
  // Admin-roled caller path uses OWNER here (seeded); a cashier member
  // seeded separately would be denied canManageBusiness.
  const ownerDb = as(OWNER);
  // Owner creating a cashier member: allowed.
  await assertSucceeds(setDoc(
    doc(ownerDb, `businesses/${BIZ}/members/new-cashier`),
    member('new-cashier', 'cashier')));
  // Cashier (member) cannot manage members.
  await assertFails(updateDoc(
    doc(as(CASHIER), `businesses/${BIZ}/members/new-cashier`),
    { role: 'admin', updatedAt: now() }));
  // Bootstrapped owner membership cannot be demoted/deactivated/deleted.
  const ownerMember = (await getDoc(doc(ownerDb, `businesses/${BIZ}/members/${OWNER}`))).data();
  await assertFails(setDoc(
    doc(ownerDb, `businesses/${BIZ}/members/${OWNER}`),
    { ...ownerMember, role: 'manager', updatedAt: now() }));
  await assertFails(deleteDoc(doc(ownerDb, `businesses/${BIZ}/members/${OWNER}`)));
  // Cross-business member write denied.
  await assertFails(setDoc(
    doc(ownerDb, `businesses/${BIZ_B}/members/intruder`),
    member('intruder', 'staff')));
});

test('14: invalid payment data rejected', async () => {
  const db = as(OWNER);
  const sale = (id, over) => setDoc(
    doc(db, `businesses/${BIZ}/sales/${id}`), cashSale({ id, ...over }));
  await assertFails(sale('bp1', { paymentStatus: 'verified' }));
  await assertFails(sale('bp2', { amountReceived: 100 }));
  await assertFails(sale('bp3', { mpesaTransactionCode: 'QK7X2ABC123' }));
  await assertFails(sale('bp4', {
    paymentMethod: 'mpesa', paymentStatus: 'recorded',
    mpesaTransactionCode: 'AB1', amountReceived: 240, changeGiven: 0,
  }));
  await assertFails(sale('bp5', {
    paymentMethod: 'mpesa', paymentStatus: 'recorded',
    mpesaTransactionCode: 'QK7X2ABC123', amountReceived: 1000, changeGiven: 760,
  }));
  await assertFails(sale('bp6', { soldBy: CASHIER }));
  await assertFails(sale('bp7', { unexpectedField: 1 }));
});
