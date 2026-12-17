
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

  AccountType _accountType = AccountType.customer;
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  static const Color _brandGreen = Color(0xFF287A52);
  static const Color _background = Color(0xFFF5F8F5);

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

      await ref.read(userRepositoryProvider).createUserProfile(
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

      final bool isNewUser =
          credential.additionalUserInfo?.isNewUser ?? false;

      if (isNewUser) {
        await ref.read(userRepositoryProvider).createUserProfile(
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
      AppSnack.error(
        context,
        "We couldn't sign you up with Google. Please try again.",
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _continueAfterRegistration({
    required bool isNewProfile,
  }) async {
    String? createdBusinessId;

    if (isNewProfile && _accountType.canCreateBusiness) {
      createdBusinessId = await Navigator.of(context).push<String>(
        MaterialPageRoute<String>(
          builder: (_) => const CreateBusinessPage(),
        ),
      );

      if (!mounted) return;
    }

    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(createdBusinessId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 32,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: viewport.maxHeight - 64,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Card(
                      elevation: 2,
                      shadowColor: Colors.black.withOpacity(0.06),
                      color: colorScheme.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: colorScheme.outlineVariant.withOpacity(0.5),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal:
                              viewport.maxWidth < 400 ? 22 : 36,
                          vertical: 36,
                        ),
                        child: _buildForm(context),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context) {
    final theme = Theme.of(context);

    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Branding
          Center(
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: _brandGreen.withOpacity(0.10),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.storefront_rounded,
                color: _brandGreen,
                size: 30,
              ),
            ),
          ),
          const SizedBox(height: 18),

          Text(
            'MamboPoint',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -1.1,
              color: const Color(0xFF1C2921),
            ),
          ),
          const SizedBox(height: 8),

          Text(
            'Create your account',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: Colors.grey.shade600,
            ),
          ),

          const SizedBox(height: 32),

          _buildSectionLabel('I am registering as'),
          const SizedBox(height: 12),

          _buildAccountTypeField(),

          const SizedBox(height: 26),

          _buildSectionLabel('Personal information'),
          const SizedBox(height: 12),

          _buildDisplayNameField(),
          const SizedBox(height: 16),

          _buildEmailField(),
          const SizedBox(height: 26),

          _buildSectionLabel('Security'),
          const SizedBox(height: 12),

          _buildPasswordField(),
          const SizedBox(height: 16),

          _buildConfirmPasswordField(),

          const SizedBox(height: 28),

          _buildButtons(),

          const SizedBox(height: 24),

          _buildSignInLink(),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(String label) {
    return Text(
      label,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: Color(0xFF34443A),
      ),
    );
  }

  Widget _buildAccountTypeField() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 370;

        final customerCard = _buildAccountCard(
          title: 'Customer',
          description: 'Shop for products',
          icon: Icons.shopping_bag_outlined,
          value: AccountType.customer,
        );

        final ownerCard = _buildAccountCard(
          title: 'Business Owner',
          description: 'Sell and manage a shop',
          icon: Icons.storefront_outlined,
          value: AccountType.businessOwner,
        );

        if (isNarrow) {
          return Column(
            children: [
              customerCard,
              const SizedBox(height: 12),
              ownerCard,
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: customerCard),
            const SizedBox(width: 12),
            Expanded(child: ownerCard),
          ],
        );
      },
    );
  }

  Widget _buildAccountCard({
    required String title,
    required String description,
    required IconData icon,
    required AccountType value,
  }) {
    final selected = _accountType == value;

    return InkWell(
      onTap: _isLoading
          ? null
          : () => setState(() => _accountType = value),
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? _brandGreen.withOpacity(0.07)
              : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? _brandGreen
                : Colors.grey.shade300,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  color: selected ? _brandGreen : Colors.grey.shade600,
                  size: 25,
                ),
                const Spacer(),
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: selected ? _brandGreen : Colors.grey.shade400,
                  size: 20,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: selected
                    ? _brandGreen
                    : const Color(0xFF27352C),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              description,
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 20),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: const Color(0xFFFAFCFA),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 18,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: _brandGreen,
          width: 1.6,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: Colors.redAccent,
          width: 1.5,
        ),
      ),
    );
  }

  Widget _buildDisplayNameField() {
    return TextFormField(
      controller: _displayNameController,
      enabled: !_isLoading,
      textCapitalization: TextCapitalization.words,
      decoration: _inputDecoration(
        label: 'Full name',
        icon: Icons.person_outline_rounded,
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
      enabled: !_isLoading,
      keyboardType: TextInputType.emailAddress,
      autofillHints: const [AutofillHints.email],
      decoration: _inputDecoration(
        label: 'Email address',
        icon: Icons.email_outlined,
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
      enabled: !_isLoading,
      obscureText: _obscurePassword,
      autofillHints: const [AutofillHints.newPassword],
      decoration: _inputDecoration(
        label: 'Password',
        icon: Icons.lock_outline_rounded,
        suffixIcon: IconButton(
          tooltip: _obscurePassword ? 'Show password' : 'Hide password',
          onPressed: () {
            setState(() => _obscurePassword = !_obscurePassword);
          },
          icon: Icon(
            _obscurePassword
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
            size: 20,
          ),
        ),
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
      enabled: !_isLoading,
      obscureText: _obscureConfirmPassword,
      decoration: _inputDecoration(
        label: 'Confirm password',
        icon: Icons.lock_outline_rounded,
        suffixIcon: IconButton(
          tooltip: _obscureConfirmPassword
              ? 'Show password'
              : 'Hide password',
          onPressed: () {
            setState(() {
              _obscureConfirmPassword = !_obscureConfirmPassword;
            });
          },
          icon: Icon(
            _obscureConfirmPassword
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
            size: 20,
          ),
        ),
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
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: CircularProgressIndicator(
            color: _brandGreen,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            onPressed: _signUpWithEmail,
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
            label: const Text(
              'Create Account',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: _brandGreen,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 0,
            ),
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 52,
          child: OutlinedButton.icon(
            onPressed: _signUpWithGoogle,
            icon: const Icon(
              Icons.g_mobiledata_rounded,
              size: 26,
            ),
            label: const Text(
              'Continue with Google',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF34443A),
              side: BorderSide(color: Colors.grey.shade300),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSignInLink() {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          'Already have an account?',
          style: TextStyle(
            fontSize: 13,
            color: Colors.grey.shade600,
          ),
        ),
        TextButton(
          onPressed: _isLoading
              ? null
              : () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(
            foregroundColor: _brandGreen,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            visualDensity: VisualDensity.compact,
          ),
          child: const Text(
            'Sign in',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
