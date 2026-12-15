import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/firebase_providers.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../core/widgets/app_snack.dart';
import '../../auth/providers/session_providers.dart';
import '../providers/business_providers.dart';

/// Business creation form for signed-in business owners.
///
/// Collects the trading identity of a new business and runs the
/// three-step rules-verified bootstrap (create business → founding
/// owner membership → link primary business) via
/// `BusinessCreationRepository`. On success the page pops with the new
/// business id so the caller can route to the business dashboard;
/// cancelling simply returns to the public Shop, and setup can be
/// resumed at any time from the Shop's "Create business" action.
class CreateBusinessPage extends ConsumerStatefulWidget {
  const CreateBusinessPage({super.key});

  @override
  ConsumerState<CreateBusinessPage> createState() => _CreateBusinessPageState();
}

class _CreateBusinessPageState extends ConsumerState<CreateBusinessPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _typeController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _typeController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _createBusiness() async {
    if (!_formKey.currentState!.validate()) return;

    final User? user = ref.read(authStateChangesProvider).value;
    if (user == null) {
      AppSnack.error(context, ErrorMessages.sessionExpired);
      return;
    }

    setState(() => _isLoading = true);
    try {
      final String businessId = await ref
          .read(businessRepositoryProvider)
          .createBusinessForOwner(
            uid: user.uid,
            name: _nameController.text.trim(),
            businessType: _typeController.text.trim(),
            contactEmail: _emailController.text.trim(),
            contactPhone: _phoneController.text.trim(),
            address: _addressController.text.trim(),
          );

      if (!mounted) return;
      // Make the new business the active one immediately; the profile
      // link step makes it the primary business as streams refresh.
      ref.read(selectedBusinessIdProvider.notifier).select(businessId);
      AppSnack.success(context, 'Business created successfully!');
      Navigator.of(context).pop(businessId);
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
    } catch (error, stackTrace) {
      logError(
        error,
        stackTrace,
        context: 'CreateBusinessPage.createBusiness',
      );
      if (!mounted) return;
      AppSnack.error(
        context,
        "We couldn't create your business. Please try again.",
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(title: const Text('Create your business')),
      body: Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Card(
              margin: const EdgeInsets.all(24),
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Set up your business',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Tell shoppers who you are. You can update these '
                        'details later.',
                        style: TextStyle(fontSize: 16, color: Colors.grey),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 32),
                      _buildNameField(),
                      const SizedBox(height: 16),
                      _buildTypeField(),
                      const SizedBox(height: 16),
                      _buildContactEmailField(),
                      const SizedBox(height: 16),
                      _buildContactPhoneField(),
                      const SizedBox(height: 16),
                      _buildAddressField(),
                      const SizedBox(height: 24),
                      _buildButtons(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNameField() {
    return TextFormField(
      controller: _nameController,
      decoration: const InputDecoration(
        labelText: 'Business name',
        border: OutlineInputBorder(),
        prefixIcon: Icon(Icons.store_outlined),
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Please enter your business name';
        }
        if (value.trim().length > 120) {
          return 'Business name is too long';
        }
        return null;
      },
    );
  }

  Widget _buildTypeField() {
    return TextFormField(
      controller: _typeController,
      decoration: const InputDecoration(
        labelText: 'Business type',
        hintText: 'e.g. Grocery, Pharmacy, Restaurant',
        border: OutlineInputBorder(),
        prefixIcon: Icon(Icons.category_outlined),
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Please enter your business type';
        }
        if (value.trim().length > 120) {
          return 'Business type is too long';
        }
        return null;
      },
    );
  }

  Widget _buildContactEmailField() {
    return TextFormField(
      controller: _emailController,
      keyboardType: TextInputType.emailAddress,
      decoration: const InputDecoration(
        labelText: 'Business contact email',
        border: OutlineInputBorder(),
        prefixIcon: Icon(Icons.email_outlined),
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Please enter a contact email';
        }
        if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(value.trim())) {
          return 'Please enter a valid email';
        }
        return null;
      },
    );
  }

  Widget _buildContactPhoneField() {
    return TextFormField(
      controller: _phoneController,
      keyboardType: TextInputType.phone,
      decoration: const InputDecoration(
        labelText: 'Business contact phone',
        border: OutlineInputBorder(),
        prefixIcon: Icon(Icons.phone_outlined),
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'Please enter a contact phone';
        }
        if (value.trim().length > 32) {
          return 'Phone number is too long';
        }
        return null;
      },
    );
  }

  Widget _buildAddressField() {
    return TextFormField(
      controller: _addressController,
      maxLines: 2,
      decoration: const InputDecoration(
        labelText: 'Address (optional)',
        border: OutlineInputBorder(),
        prefixIcon: Icon(Icons.location_on_outlined),
      ),
      validator: (value) {
        if (value != null && value.trim().length > 500) {
          return 'Address is too long';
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
          onPressed: _createBusiness,
          icon: const Icon(Icons.store_outlined),
          label: const Text('Create business'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
