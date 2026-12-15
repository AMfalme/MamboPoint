// Widget tests for account registration and business creation.
//
// Firebase Auth and Firestore are faked at the provider boundary:
//  * AuthRepository -> _FakeAuthRepository (records the calls made)
//  * UserRepository -> _FakeUserRepository (in-memory profile store)
//  * BusinessCreationRepository -> _FakeBusinessRepository
// so the tests verify exactly what the UI persists, without any backend.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mambopoint/core/providers/firebase_providers.dart';
import 'package:mambopoint/core/theme/app_theme.dart';
import 'package:mambopoint/features/auth/data/auth_repository.dart';
import 'package:mambopoint/features/auth/data/user_repository.dart';
import 'package:mambopoint/features/auth/presentation/signup_page.dart';
import 'package:mambopoint/features/auth/providers/auth_providers.dart';
import 'package:mambopoint/features/auth/providers/session_providers.dart';
import 'package:mambopoint/features/business/data/business_repository.dart';
import 'package:mambopoint/features/business/presentation/create_business_page.dart';
import 'package:mambopoint/features/business/providers/business_providers.dart';
import 'package:mambopoint/models/account_type.dart';
import 'package:mambopoint/models/app_user.dart';

class _FakeUser implements User {
  _FakeUser(this._uid, {this._email = 'user@example.com', this._name = 'Test User'});

  final String _uid;
  final String _email;
  final String _name;

  @override
  String get uid => _uid;

  @override
  String? get email => _email;

  @override
  String? get displayName => _name;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

/// Records auth calls; sign-up/Google can simulate a new user.
class _FakeAuthRepository implements AuthRepository {
  bool googleIsNewUser = true;
  int signUpCalls = 0;
  int googleCalls = 0;

  @override
  Future<User> signUpWithEmail({
    required String email,
    required String password,
    required String displayName,
  }) async {
    signUpCalls++;
    return _FakeUser('uid-$signUpCalls', email: email, name: displayName);
  }

  @override
  Future<UserCredential> signInWithGoogleCredential() async {
    googleCalls++;
    return _FakeGoogleCredential(
      user: _FakeUser('google-uid', email: 'g@example.com', name: 'G User'),
      isNewUser: googleIsNewUser,
    );
  }

  @override
  Future<User> signInWithGoogle() async {
    final UserCredential credential = await signInWithGoogleCredential();
    return credential.user!;
  }

  @override
  Future<void> signOut() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

class _FakeGoogleCredential implements UserCredential {
  _FakeGoogleCredential({required this.user, required bool isNewUser})
    : additionalUserInfo = _FakeAdditionalUserInfo(isNewUser);

  @override
  final User user;

  @override
  final AdditionalUserInfo additionalUserInfo;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

class _FakeAdditionalUserInfo implements AdditionalUserInfo {
  _FakeAdditionalUserInfo(this.isNewUser);

  @override
  final bool isNewUser;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

/// In-memory profile store: captures exactly what the UI asks to persist.
///
/// Implements [UserRepository] directly (rather than extending it) so
/// constructing the fake never touches `FirebaseFirestore.instance`,
/// which does not exist in unit tests.
class _FakeUserRepository implements UserRepository {
  AppUser? createdProfile;
  AccountType? createdAccountType;
  int createProfileCalls = 0;

  @override
  Future<void> createUserProfile({
    required String uid,
    required String email,
    required String displayName,
    required AccountType accountType,
    required FieldValue serverTimestamp,
  }) async {
    createProfileCalls++;
    createdAccountType = accountType;
    createdProfile = AppUser.fromMap(uid, <String, dynamic>{
      'uid': uid,
      'accountType': accountType.value,
      'businessId': '',
      'role': accountType == AccountType.customer ? 'customer' : 'staff',
      'email': email,
      'displayName': displayName,
      'isActive': true,
    });
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

/// Records business creation and pretends the bootstrap succeeded.
///
/// Implements [BusinessCreationRepository] directly so constructing the
/// fake never touches Firestore.
class _FakeBusinessRepository implements BusinessCreationRepository {
  int createCalls = 0;
  String? lastName;
  String? lastType;
  String? lastEmail;
  String? lastPhone;

  @override
  Future<String> createBusinessForOwner({
    required String uid,
    required String name,
    required String businessType,
    required String contactEmail,
    required String contactPhone,
    String? address,
  }) async {
    createCalls++;
    lastName = name;
    lastType = businessType;
    lastEmail = contactEmail;
    lastPhone = contactPhone;
    return 'biz-created-$createCalls';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en', null);
  });

  late _FakeAuthRepository fakeAuth;
  late _FakeUserRepository fakeUsers;
  late _FakeBusinessRepository fakeBusinesses;

  setUp(() {
    fakeAuth = _FakeAuthRepository();
    fakeUsers = _FakeUserRepository();
    fakeBusinesses = _FakeBusinessRepository();
  });

  Future<void> pumpSignup(WidgetTester tester, {User? signedInUser}) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(fakeAuth),
          userRepositoryProvider.overrideWithValue(fakeUsers),
          businessRepositoryProvider.overrideWithValue(fakeBusinesses),
          authStateChangesProvider.overrideWithValue(
            AsyncValue<User?>.data(signedInUser),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (BuildContext context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).push<String>(
                    MaterialPageRoute<String>(
                      builder: (_) => const SignupPage(),
                    ),
                  ),
                  child: const Text('OPEN-SIGNUP'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('OPEN-SIGNUP'));
    await tester.pumpAndSettle();
  }

  Future<void> fillSignupForm(
    WidgetTester tester, {
    bool selectOwner = false,
  }) async {
    if (selectOwner) {
      await tester.tap(find.text('Business Owner'));
      await tester.pumpAndSettle();
    }

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Full name'),
      'Ada Tester',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'ada@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'secret123',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm password'),
      'secret123',
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows Customer and Business Owner account choices', (
    WidgetTester tester,
  ) async {
    await pumpSignup(tester);

    expect(find.text('I am registering as'), findsOneWidget);
    expect(find.text('Customer'), findsOneWidget);
    expect(find.text('Business Owner'), findsOneWidget);
    expect(find.text('Shop for products'), findsOneWidget);
    expect(find.text('Sell & manage a shop'), findsOneWidget);
  });

  testWidgets('customer registration saves a customer profile, no business', (
    WidgetTester tester,
  ) async {
    await pumpSignup(tester);
    await fillSignupForm(tester);

    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();

    expect(fakeAuth.signUpCalls, 1);
    expect(fakeUsers.createProfileCalls, 1);
    expect(fakeUsers.createdAccountType, AccountType.customer);
    expect(fakeUsers.createdProfile?.accountType, AccountType.customer);
    expect(fakeUsers.createdProfile?.businessId, '');
    expect(fakeBusinesses.createCalls, 0);

    // Back on the host page (popped), no creation form was shown.
    expect(find.byType(SignupPage), findsNothing);
    expect(find.byType(CreateBusinessPage), findsNothing);
  });

  testWidgets('business owner registration continues into business creation', (
    WidgetTester tester,
  ) async {
    await pumpSignup(tester);
    await fillSignupForm(tester, selectOwner: true);

    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();

    expect(fakeUsers.createdAccountType, AccountType.businessOwner);
    expect(fakeUsers.createdProfile?.accountType, AccountType.businessOwner);
    expect(find.byType(CreateBusinessPage), findsOneWidget);
    expect(find.text('Set up your business'), findsOneWidget);
  });

  testWidgets('owner cancelling business creation returns without a business', (
    WidgetTester tester,
  ) async {
    await pumpSignup(tester);
    await fillSignupForm(tester, selectOwner: true);

    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();
    expect(find.byType(CreateBusinessPage), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(fakeBusinesses.createCalls, 0);
    expect(find.byType(CreateBusinessPage), findsNothing);
    expect(find.byType(SignupPage), findsNothing);
    expect(find.text('OPEN-SIGNUP'), findsOneWidget);
  });

  testWidgets('creating a business from the form returns its id', (
    WidgetTester tester,
  ) async {
    // Business creation requires a signed-in owner.
    await pumpSignup(tester, signedInUser: _FakeUser('uid-1'));
    await fillSignupForm(tester, selectOwner: true);

    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Business name'),
      'Mama Njoroge Groceries',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Business type'),
      'Grocery',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Business contact email'),
      'shop@groceries.co.ke',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Business contact phone'),
      '+254700000000',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create business'));
    await tester.pumpAndSettle();

    expect(fakeBusinesses.createCalls, 1);
    expect(fakeBusinesses.lastName, 'Mama Njoroge Groceries');
    expect(fakeBusinesses.lastType, 'Grocery');
    expect(fakeBusinesses.lastEmail, 'shop@groceries.co.ke');
    expect(fakeBusinesses.lastPhone, '+254700000000');
    expect(find.byType(CreateBusinessPage), findsNothing);
  });

  testWidgets('Google sign-up for a new user saves the selected account type', (
    WidgetTester tester,
  ) async {
    await pumpSignup(tester);

    await tester.tap(find.text('Business Owner'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sign up with Google'));
    await tester.pumpAndSettle();

    expect(fakeAuth.googleCalls, 1);
    expect(fakeUsers.createProfileCalls, 1);
    expect(fakeUsers.createdAccountType, AccountType.businessOwner);
    expect(find.byType(CreateBusinessPage), findsOneWidget);
  });

  testWidgets('Google sign-in for a returning user never overwrites the profile', (
    WidgetTester tester,
  ) async {
    fakeAuth.googleIsNewUser = false;
    await pumpSignup(tester);

    await tester.tap(find.text('Sign up with Google'));
    await tester.pumpAndSettle();

    expect(fakeUsers.createProfileCalls, 0);
    expect(find.byType(CreateBusinessPage), findsNothing);
    expect(find.byType(SignupPage), findsNothing);
  });
}
