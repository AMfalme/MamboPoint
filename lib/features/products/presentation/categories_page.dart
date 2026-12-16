import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/skeletons.dart';
import '../../../models/category.dart';
import '../../auth/providers/session_providers.dart';
import '../data/category_repository.dart';
import '../providers/category_providers.dart';
import '../providers/product_list_provider.dart';

/// Categories management for the active business.
///
/// Reads the live categories stream (active + inactive, so deactivated
/// categories can be reactivated here and appear in product forms when
/// active). Writes go through [CategoryRepository]: create/update
/// require a category manager (owner/admin/manager per rules);
/// deletion is deactivation only and refused while products still
/// reference the category. Product counts are aggregate counts
/// (no product documents are read to compute them).
class CategoriesPage extends ConsumerStatefulWidget {
  const CategoriesPage({super.key});

  @override
  ConsumerState<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends ConsumerState<CategoriesPage> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  final Map<String, int> _productCounts = <String, int>{};
  final Set<String> _countRequested = <String>{};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _requestCount(String businessId, Category category) {
    if (_countRequested.contains(category.id)) return;
    _countRequested.add(category.id);
    unawaited(
      ref
          .read(categoryRepositoryProvider)
          .countProductsReferencing(
            businessId: businessId,
            categoryId: category.id,
          )
          .then((int count) {
            if (!mounted) return;
            setState(() => _productCounts[category.id] = count);
          })
          .catchError((Object _) {
            // Decorative here; deactivate re-checks authoritatively.
          }),
    );
  }

  Future<void> _createCategory() async {
    final String? uid = ref.read(currentUserIdProvider);
    if (uid == null || uid.isEmpty) {
      AppSnack.error(context, ErrorMessages.sessionExpired);
      return;
    }
    final String businessId = ref.read(requireBusinessIdProvider);
    final ({String name, String? description})? form =
        await _showCategoryForm();
    if (form == null || !mounted) return;

    try {
      await ref
          .read(categoryRepositoryProvider)
          .createCategory(
            businessId: businessId,
            name: form.name,
            description: form.description,
            createdBy: uid,
          );
      if (!mounted) return;
      AppSnack.success(context, 'Category created');
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
    } catch (error, stackTrace) {
      logError(error, stackTrace, context: 'CategoriesPage.create');
      if (!mounted) return;
      AppSnack.error(
        context,
        mapError(
          error,
          fallbackMessage: ErrorMessages.saveCategory,
        ).userMessage,
      );
    }
  }

  Future<void> _editCategory(Category category) async {
    final String? uid = ref.read(currentUserIdProvider);
    if (uid == null || uid.isEmpty) {
      AppSnack.error(context, ErrorMessages.sessionExpired);
      return;
    }
    final String businessId = ref.read(requireBusinessIdProvider);
    final ({String name, String? description})? form = await _showCategoryForm(
      initial: category,
    );
    if (form == null || !mounted) return;

    try {
      await ref
          .read(categoryRepositoryProvider)
          .updateCategory(
            businessId: businessId,
            category: category.copyWith(
              name: form.name,
              description: form.description,
            ),
            updatedBy: uid,
          );
      if (!mounted) return;
      AppSnack.success(context, 'Category updated');
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
    } catch (error, stackTrace) {
      logError(error, stackTrace, context: 'CategoriesPage.update');
      if (!mounted) return;
      AppSnack.error(
        context,
        mapError(
          error,
          fallbackMessage: ErrorMessages.saveCategory,
        ).userMessage,
      );
    }
  }

  Future<void> _deactivateCategory(Category category) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Deactivate category?'),
        content: Text(
          '"${category.name}" will no longer be available in product '
          'forms. Products using it must be reassigned first.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Deactivate'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final String? uid = ref.read(currentUserIdProvider);
    if (uid == null || uid.isEmpty) {
      AppSnack.error(context, ErrorMessages.sessionExpired);
      return;
    }
    try {
      await ref
          .read(categoryRepositoryProvider)
          .deactivateCategory(
            businessId: ref.read(requireBusinessIdProvider),
            categoryId: category.id,
            updatedBy: uid,
          );
      if (!mounted) return;
      AppSnack.success(context, 'Category deactivated');
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
    } catch (error, stackTrace) {
      logError(error, stackTrace, context: 'CategoriesPage.deactivate');
      if (!mounted) return;
      AppSnack.error(
        context,
        mapError(
          error,
          fallbackMessage: ErrorMessages.saveCategory,
        ).userMessage,
      );
    }
  }

  Future<void> _reactivateCategory(Category category) async {
    final String? uid = ref.read(currentUserIdProvider);
    if (uid == null || uid.isEmpty) {
      AppSnack.error(context, ErrorMessages.sessionExpired);
      return;
    }
    try {
      await ref
          .read(categoryRepositoryProvider)
          .reactivateCategory(
            businessId: ref.read(requireBusinessIdProvider),
            categoryId: category.id,
            updatedBy: uid,
          );
      if (!mounted) return;
      AppSnack.success(context, 'Category reactivated');
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
    }
  }

  Future<({String name, String? description})?> _showCategoryForm({
    Category? initial,
  }) {
    final TextEditingController nameController = TextEditingController(
      text: initial?.name ?? '',
    );
    final TextEditingController descriptionController = TextEditingController(
      text: initial?.description ?? '',
    );
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();

    return showDialog<({String name, String? description})>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(initial == null ? 'Add category' : 'Edit category'),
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
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String businessId = ref.watch(requireBusinessIdProvider);
    final bool canManage = ref.watch(canManageProductsProvider);
    final AsyncValue<List<Category>> asyncCategories = ref.watch(
      businessCategoriesProvider,
    );

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(businessCategoriesProvider);
        try {
          await ref.read(businessCategoriesProvider.future);
        } catch (_) {
          // Error state renders from the provider; refresh is best-effort.
        }
      },
      child: ListView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Categories',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Organize your products into categories.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (canManage)
                FilledButton.icon(
                  onPressed: _createCategory,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add Category'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _searchController,
            decoration: const InputDecoration(
              hintText: 'Search categories...',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (String value) =>
                setState(() => _query = value.trim().toLowerCase()),
          ),
          const SizedBox(height: AppSpacing.md),
          _buildBody(context, businessId, asyncCategories, canManage),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    String businessId,
    AsyncValue<List<Category>> asyncCategories,
    bool canManage,
  ) {
    return asyncCategories.when(
      loading: () => const Card(child: SkeletonRows(rows: 4)),
      error: (Object error, StackTrace _) => Card(
        child: ErrorState(
          message: mapError(
            error,
            fallbackMessage: ErrorMessages.loadCategories,
          ).userMessage,
          onRetry: () => ref.invalidate(businessCategoriesProvider),
        ),
      ),
      data: (List<Category> categories) {
        final List<Category> filtered = _query.isEmpty
            ? categories
            : categories
                  .where(
                    (Category c) =>
                        c.nameLower.contains(_query) ||
                        (c.description ?? '').toLowerCase().contains(_query),
                  )
                  .toList(growable: false);
        if (filtered.isEmpty) {
          return Card(
            child: EmptyState(
              icon: Icons.category_outlined,
              title: categories.isEmpty ? 'No categories yet' : 'No matches',
              message: categories.isEmpty
                  ? 'Create your first category to organize products.'
                  : 'Try a different search.',
              actionLabel: canManage && categories.isEmpty
                  ? 'Add Category'
                  : null,
              onAction: canManage && categories.isEmpty
                  ? _createCategory
                  : null,
              actionIcon: Icons.add,
            ),
          );
        }
        return Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: <Widget>[
              for (int i = 0; i < filtered.length; i++) ...<Widget>[
                Builder(
                  builder: (BuildContext _) {
                    _requestCount(businessId, filtered[i]);
                    return const SizedBox.shrink();
                  },
                ),
                _CategoryRow(
                  category: filtered[i],
                  productCount: _productCounts[filtered[i].id],
                  canManage: canManage,
                  onEdit: () => _editCategory(filtered[i]),
                  onDeactivate: () => _deactivateCategory(filtered[i]),
                  onReactivate: () => _reactivateCategory(filtered[i]),
                ),
                if (i != filtered.length - 1) const Divider(height: 1),
              ],
            ],
          ),
        );
      },
    );
  }
}

String _formatDate(DateTime? value) {
  if (value == null) return '—';
  final DateTime local = value.toLocal();
  final String month = local.month.toString().padLeft(2, '0');
  final String day = local.day.toString().padLeft(2, '0');
  return '${local.year}-$month-$day';
}

/// One category line: name, description, product count, dates, status,
/// and manager actions (edit / deactivate / reactivate).
class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.category,
    required this.productCount,
    required this.canManage,
    required this.onEdit,
    required this.onDeactivate,
    required this.onReactivate,
  });

  final Category category;
  final int? productCount;
  final bool canManage;
  final VoidCallback onEdit;
  final VoidCallback onDeactivate;
  final VoidCallback onReactivate;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool active = category.isActive;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: <Widget>[
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  category.name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: active ? null : scheme.onSurfaceVariant,
                    decoration: active ? null : TextDecoration.lineThrough,
                  ),
                ),
                if ((category.description ?? '').isNotEmpty)
                  Text(
                    category.description!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              productCount == null ? '—' : '$productCount',
              textAlign: TextAlign.center,
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              'Created ${_formatDate(category.createdAt)}\n'
              'Updated ${_formatDate(category.updatedAt)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Chip(
            label: Text(active ? 'Active' : 'Inactive'),
            visualDensity: VisualDensity.compact,
          ),
          if (canManage) ...<Widget>[
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined, size: 18),
              onPressed: onEdit,
            ),
            if (active)
              IconButton(
                tooltip: 'Deactivate',
                icon: const Icon(Icons.block_outlined, size: 18),
                onPressed: onDeactivate,
              )
            else
              IconButton(
                tooltip: 'Reactivate',
                icon: const Icon(Icons.restart_alt_rounded, size: 18),
                onPressed: onReactivate,
              ),
          ],
        ],
      ),
    );
  }
}
