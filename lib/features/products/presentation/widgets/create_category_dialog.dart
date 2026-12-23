import 'package:flutter/material.dart';

import '../../data/category_repository.dart';

/// Shows a dialog to create a new category and returns its trimmed
/// [name] and optional [description], or `null` if cancelled.
///
/// Validation mirrors [CategoryRepository] (1-120 char name, optional
/// description) so the user gets immediate feedback before the write.
Future<({String name, String? description})?> showCreateCategoryDialog(
  BuildContext context,
) {
  final nameController = TextEditingController();
  final descriptionController = TextEditingController();
  final formKey = GlobalKey<FormState>();

  return showDialog<({String name, String? description})>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('New category'),
      content: Form(
        key: formKey,
        child: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextFormField(
                controller: nameController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Category name',
                  border: OutlineInputBorder(),
                ),
                validator: (String? value) {
                  final String trimmed = (value ?? '').trim();
                  if (trimmed.isEmpty) return 'Required';
                  if (trimmed.length > CategoryRepository.maxNameLength) {
                    return 'Maximum ${CategoryRepository.maxNameLength} characters';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: descriptionController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  border: OutlineInputBorder(),
                ),
                validator: (String? value) =>
                    (value ?? '').trim().length >
                            CategoryRepository.maxDescriptionLength
                        ? 'Description is too long'
                        : null,
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (!(formKey.currentState?.validate() ?? false)) return;
            Navigator.of(dialogContext).pop((
              name: nameController.text.trim(),
              description: descriptionController.text.trim().isEmpty
                  ? null
                  : descriptionController.text.trim(),
            ));
          },
          child: const Text('Create'),
        ),
      ],
    ),
  );
}