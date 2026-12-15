import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/error_mapper.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../models/account_type.dart';
import '../../business/presentation/create_business_page.dart';
import '../providers/auth_providers.dart';
import '../providers/session_providers.dart';

/// Sign up page with email/password and Google sign in options.
class SignupPage extends ConsumerStatefulWidget {
  const SignupPage({super.key});

  @override
  ConsumerState<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends ConsumerState<SignupPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _displayNameController = TextEditingController();

  /// Registration-time account choice. Customers are the default so the
  /// common shopper path needs no extra step.
  AccountType _accountType = AccountType.customer;
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _displayNameController.dispose();
    super.dispose();
  }

  Future<void> _signUpWithEmail() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    try {
      final User user = await ref
          .read(authRepositoryProvider)
          .signUpWithEmail(
            email: _emailController.text.trim(),
            password: _passwordController.text.trim(),
            displayName: _displayNameController.text.trim(),
          );

      // Persist the global profile with the selected account type. The
      // security rules accept this self-created document only with the
      // matching accountType/role pair.
      await ref
          .read(userRepositoryProvider)
          .createUserProfile(
            uid: user.uid,
            email: _emailController.text.trim(),
            displayName: _displayNameController.text.trim(),
            accountType: _accountType,
            serverTimestamp: FieldValue.serverTimestamp(),
          );

      if (!mounted) return;
      AppSnack.success(context, 'Account created successfully!');
      await _continueAfterRegistration(isNewProfile: true);
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
    } catch (e, stackTrace) {
      logError(e, stackTrace, context: 'SignupPage.signUpWithEmail');
      if (!mounted) return;
      AppSnack.error(context, "We couldn't create your account. Try again.");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _signUpWithGoogle() async {
    setState(() => _isLoading = true);
    try {
      final UserCredential credential = await ref
          .read(authRepositoryProvider)
          .signInWithGoogleCredential();
      final User? user = credential.user;
      if (user == null) {
        throw const AppException(
          userMessage: "We couldn't sign you up with Google. Please try again.",
          code: 'google-user-missing',
        );
      }

      final bool isNewUser = credential.additionalUserInfo?.isNewUser ?? false;

      // Only brand-new Google accounts get a profile, with the account
      // type selected above. Returning users keep their stored profile
      // (and account type) untouched.
      if (isNewUser) {
        await ref
            .read(userRepositoryProvider)
            .createUserProfile(
              uid: user.uid,
              email: user.email ?? '',
              displayName:
                  user.displayName ?? _displayNameController.text.trim(),
              accountType: _accountType,
              serverTimestamp: FieldValue.serverTimestamp(),
            );
      }

      if (!mounted) return;
      AppSnack.success(context, 'Signed up with Google.');
      await _continueAfterRegistration(isNewProfile: isNewUser);
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
    } catch (e, stackTrace) {
      logError(e, stackTrace, context: 'SignupPage.signUpWithGoogle');
      if (!mounted) return;
      AppSnack.error(context,
          "We couldn't sign you up with Google. Please try again.");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Routes a freshly registered user onward.
  ///
  /// New business owners go straight into business creation; everyone
  /// else (customers, returning Google users) returns to the public
  /// Shop. If the owner cancels creation they stay signed in on the
  /// Shop and can resume from its "Create business" action.
  Future<void> _continueAfterRegistration({required bool isNewProfile}) async {
    String? createdBusinessId;

    if (isNewProfile && _accountType.canCreateBusiness) {
      createdBusinessId = await Navigator.of(context).push<String>(
        MaterialPageRoute<String>(
          builder: (_) => const CreateBusinessPage(),
        ),
      );
      if (!mounted) return;
    }

    // Pop with the new business id (when one was created) so the caller
    // under this page — the Shop, directly or via Login — can route to
    // the business dashboard.
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(createdBusinessId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Card(
              margin: const EdgeInsets.all(24),
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: _buildForm(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildForm() {
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'MamboPoint',
            style: TextStyle(fontSize: 36, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          const Text(
            'Create your account',
            style: TextStyle(fontSize: 16, color: Colors.grey),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),
          _buildAccountTypeField(),
          const SizedBox(height: 16),
          _buildDisplayNameField(),
          const SizedBox(height: 16),
          _buildEmailField(),
          const SizedBox(height: 16),
          _buildPasswordField(),
          const SizedBox(height: 16),
          _buildConfirmPasswordField(),
          const SizedBox(height: 24),
          _buildButtons(),
          const SizedBox(height: 24),
          _buildSignInLink(),
        ],
      ),
    );
  }

  Widget _buildAccountTypeField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'I am registering as',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: RadioListTile<AccountType>(
                title: const Text('Customer'),
                subtitle: const Text('Shop for products'),
                value: AccountType.customer,
                groupValue: _accountType,
                onChanged: _isLoading
                    ? null
                    : (AccountType? value) {
                        if (value != null) {
                          setState(() => _accountType = value);
                        }
                      },
              ),
            ),
            Expanded(
              child: RadioListTile<AccountType>(
                title: const Text('Business Owner'),
                subtitle: const Text('Sell & manage a shop'),
                value: AccountType.businessOwner,
                groupValue: _accountType,
                onChanged: _isLoading
                    ? null
                    : (AccountType? value) {
                        if (value != null) {
                          setState(() => _accountType = value);
                        }
                      },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDisplayNameField() {
    return TextFormField(
      controller: _displayNameController,
      decoration: const InputDecoration(
        labelText: 'Full name',
        border: OutlineInputBorder(),
        prefixIcon: Icon(Icons.person_outlined),
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Please enter your full name';
        }
        return null;
      },
    );
  }

  Widget _buildEmailField() {
    return TextFormField(
      controller: _emailController,
      keyboardType: TextInputType.emailAddress,
      decoration: const InputDecoration(
        labelText: 'Email',
        border: OutlineInputBorder(),
        prefixIcon: Icon(Icons.email_outlined),
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Please enter your email';
        }
        if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$')
            .hasMatch(value.trim())) {
          return 'Please enter a valid email';
        }
        return null;
      },
    );
  }

  Widget _buildPasswordField() {
    return TextFormField(
      controller: _passwordController,
      obscureText: true,
      decoration: const InputDecoration(
        labelText: 'Password',
        border: OutlineInputBorder(),
        prefixIcon: Icon(Icons.lock_outlined),
      ),
      validator: (value) {
        if (value == null || value.isEmpty) {
          return 'Please enter a password';
        }
        if (value.length < 6) {
          return 'Password must be at least 6 characters';
        }
        return null;
      },
    );
  }

  Widget _buildConfirmPasswordField() {
    return TextFormField(
      controller: _confirmPasswordController,
      obscureText: true,
      decoration: const InputDecoration(
        labelText: 'Confirm password',
        border: OutlineInputBorder(),
        prefixIcon: Icon(Icons.lock_outlined),
      ),
      validator: (value) {
        if (value == null || value.isEmpty) {
          return 'Please confirm your password';
        }
        if (value != _passwordController.text) {
          return 'Passwords do not match';
        }
        return null;
      },
    );
  }

  Widget _buildButtons() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    return Column(
      children: [
        FilledButton.icon(
          onPressed: _signUpWithEmail,
          icon: const Icon(Icons.person_add_outlined),
          label: const Text('Create Account'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _signUpWithGoogle,
          icon: const Icon(Icons.g_mobiledata),
          label: const Text('Sign up with Google'),
        ),
      ],
    );
  }

  Widget _buildSignInLink() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Flexible(child: Text("Already have an account? ")),
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: const Text('Sign in'),
        ),
      ],
    );
  }
}