import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/error_mapper.dart';
import '../../../core/widgets/app_snack.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/skeletons.dart';
import '../../../models/business_membership.dart';
import '../../../models/user_role.dart';
import '../../auth/data/user_repository.dart';
import '../../auth/providers/session_providers.dart';
import '../data/member_repository.dart';
import '../providers/business_providers.dart';

/// Employee management for the active business.
///
/// Lists memberships live; add-employee goes through the trusted
/// provisioning callable (never client-side account creation);
/// role/status edits and removal are membership writes enforced by
/// rules, with last-owner protection in both layers. Global profiles
/// are read for display names/emails only and never overwritten here
/// (the callable manages profile creation for new accounts).
class UserManagementPage extends ConsumerStatefulWidget {
  const UserManagementPage({super.key});

  @override
  ConsumerState<UserManagementPage> createState() => _UserManagementPageState();
}

class _UserManagementPageState extends ConsumerState<UserManagementPage> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  UserRole? _roleFilter;
  bool? _activeFilter; // null = all

  /// uid -> (displayName, email) best-effort profile cache for rows.
  final Map<String, ({String name, String email})> _profiles =
      <String, ({String name, String email})>{};
  final Set<String> _profileRequested = <String>{};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _canManage {
    final UserRole? role = ref.read(currentUserRoleProvider);
    return role == UserRole.owner ||
        role == UserRole.admin ||
        role == UserRole.super_admin;
  }

  bool get _isOwnerRole {
    final UserRole? role = ref.read(currentUserRoleProvider);
    return role == UserRole.owner || role == UserRole.super_admin;
  }

  void _requestProfile(String uid) {
    if (_profileRequested.contains(uid)) return;
    _profileRequested.add(uid);
    // Best-effort display enrichment only: any failure (including a
    // provider that cannot construct) leaves the row on uid fallback.
    final UserRepository repository;
    try {
      repository = ref.read(userRepositoryProvider);
    } catch (_) {
      return;
    }
    unawaited(
      repository
          .getUser(uid)
          .then((user) {
            if (user == null || !mounted) return;
            setState(
              () =>
                  _profiles[uid] = (name: user.displayName, email: user.email),
            );
          })
          .catchError((Object _) {}),
    );
  }

  String _displayName(BusinessMembership m) {
    final profile = _profiles[m.uid];
    if (profile != null && profile.name.trim().isNotEmpty) {
      return profile.name;
    }
    if (profile != null && profile.email.contains('@')) {
      return profile.email.split('@').first;
    }
    return 'User ${m.uid.substring(0, m.uid.length > 8 ? 8 : m.uid.length)}';
  }

  String _email(BusinessMembership m) => _profiles[m.uid]?.email ?? '';

  bool _matches(BusinessMembership m) {
    if (_roleFilter != null && m.role != _roleFilter) return false;
    if (_activeFilter != null && m.isActive != _activeFilter) return false;
    if (_query.isEmpty) return true;
    final String haystack =
        '${_displayName(m)} ${_email(m)} ${m.role.value} ${m.uid}'
            .toLowerCase();
    return haystack.contains(_query);
  }

  List<UserRole> get _assignableRoles => _isOwnerRole
      ? const <UserRole>[
          UserRole.owner,
          UserRole.admin,
          UserRole.manager,
          UserRole.cashier,
          UserRole.inventory_manager,
          UserRole.staff,
        ]
      : const <UserRole>[
          UserRole.manager,
          UserRole.cashier,
          UserRole.inventory_manager,
          UserRole.staff,
        ];

  Future<void> _addEmployee() async {
    final String businessId = ref.read(requireBusinessIdProvider);
    final TextEditingController emailController = TextEditingController();
    final TextEditingController nameController = TextEditingController();
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();
    UserRole role = UserRole.cashier;

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            final List<UserRole> assignable = _assignableRoles;
            if (!assignable.contains(role)) role = assignable.first;
            return AlertDialog(
              title: const Text('Add employee'),
              content: Form(
                key: formKey,
                child: SizedBox(
                  width: 420,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        TextFormField(
                          controller: nameController,
                          autofocus: true,
                          decoration: const InputDecoration(
                            labelText: 'Full name',
                            border: OutlineInputBorder(),
                          ),
                          validator: (String? v) =>
                              (v ?? '').trim().isEmpty ? 'Required' : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: emailController,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Email address',
                            helperText: 'New employees receive a password-reset email to set their own password.',
                            border: OutlineInputBorder(),
                          ),
                          validator: (String? v) {
                            final String t = (v ?? '').trim();
                            if (t.isEmpty) return 'Required';
                            if (!t.contains('@') || !t.contains('.')) {
                              return 'Enter a valid email';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<UserRole>(
                          initialValue: role,
                          decoration: const InputDecoration(
                            labelText: 'Business role',
                            border: OutlineInputBorder(),
                          ),
                          items: assignable
                              .map(
                                (UserRole r) => DropdownMenuItem<UserRole>(
                                  value: r,
                                  child: Text(r.label),
                                ),
                              )
                              .toList(),
                          onChanged: (UserRole? v) {
                            if (v != null) setDialogState(() => role = v);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    if (!(formKey.currentState?.validate() ?? false)) return;
                    Navigator.of(dialogContext).pop(true);
                  },
                  child: const Text('Add employee'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) return;
    try {
      final ProvisionedEmployee result = await ref
          .read(memberRepositoryProvider)
          .provisionEmployee(
            businessId: businessId,
            email: emailController.text,
            displayName: nameController.text,
            role: role,
          );
      if (!mounted) return;
      AppSnack.success(
        context,
        result.isNewUser
            ? 'Employee added — a password-reset email was sent.'
            : 'Employee added to this business.',
      );
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
    } catch (error, stackTrace) {
      logError(error, stackTrace, context: 'UserManagement.addEmployee');
      if (!mounted) return;
      AppSnack.error(
        context,
        mapError(
          error,
          fallbackMessage: 'We could not add this employee.',
        ).userMessage,
      );
    } finally {
      // Dialog exit animation may still reference the controllers;
      // dispose on the next frame instead of synchronously.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        emailController.dispose();
        nameController.dispose();
      });
    }
  }

  Future<void> _changeRole(BusinessMembership member) async {
    final List<UserRole> assignable = _assignableRoles;
    UserRole selected = assignable.contains(member.role)
        ? member.role
        : assignable.first;
    final String businessId = ref.read(requireBusinessIdProvider);

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setDialogState) =>
            AlertDialog(
              title: Text('Role for ${_displayName(member)}'),
              content: DropdownButtonFormField<UserRole>(
                initialValue: selected,
                decoration: const InputDecoration(
                  labelText: 'Business role',
                  border: OutlineInputBorder(),
                ),
                items: assignable
                    .map(
                      (UserRole r) => DropdownMenuItem<UserRole>(
                        value: r,
                        child: Text(r.label),
                      ),
                    )
                    .toList(),
                onChanged: (UserRole? v) {
                  if (v != null) setDialogState(() => selected = v);
                },
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('Save role'),
                ),
              ],
            ),
      ),
    );
    if (confirmed != true || selected == member.role || !mounted) return;

    try {
      await ref
          .read(memberRepositoryProvider)
          .updateMembership(
            businessId: businessId,
            membership: member,
            role: selected,
          );
      if (!mounted) return;
      AppSnack.success(context, 'Role updated');
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
    }
  }

  Future<void> _toggleActive(BusinessMembership member) async {
    final String businessId = ref.read(requireBusinessIdProvider);
    final bool next = !member.isActive;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(next ? 'Reactivate employee?' : 'Deactivate employee?'),
        content: Text(
          next
              ? '${_displayName(member)} will regain access to this business.'
              : '${_displayName(member)} will lose access to this business immediately. Their account and history are kept.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(next ? 'Reactivate' : 'Deactivate'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref
          .read(memberRepositoryProvider)
          .updateMembership(
            businessId: businessId,
            membership: member,
            isActive: next,
          );
      if (!mounted) return;
      AppSnack.success(
        context,
        next ? 'Employee reactivated' : 'Employee deactivated',
      );
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
    }
  }

  Future<void> _removeMember(BusinessMembership member) async {
    final String businessId = ref.read(requireBusinessIdProvider);
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Remove from business?'),
        content: Text(
          '${_displayName(member)} will be removed from this business only. '
          'Their account and sales history are preserved.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref
          .read(memberRepositoryProvider)
          .removeMember(businessId: businessId, memberUid: member.uid);
      if (!mounted) return;
      AppSnack.success(context, 'Employee removed from this business');
    } on AppException catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e.userMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool canManage = _canManage;
    final AsyncValue<List<BusinessMembership>> members = ref.watch(
      businessMembersProvider,
    );

    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(businessMembersProvider),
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
                      'User Management',
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Employees and their roles in this business.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (canManage)
                FilledButton.icon(
                  onPressed: _addEmployee,
                  icon: const Icon(Icons.person_add_outlined, size: 18),
                  label: const Text('Add Employee'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _searchController,
            decoration: const InputDecoration(
              hintText: 'Search by name or email...',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
            ),
            onChanged: (String value) =>
                setState(() => _query = value.trim().toLowerCase()),
          ),
          const SizedBox(height: AppSpacing.sm),
          _buildFilters(),
          const SizedBox(height: AppSpacing.md),
          _buildList(members, canManage),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: <Widget>[
        DropdownButton<UserRole?>(
          value: _roleFilter,
          hint: const Text('All roles'),
          items: <DropdownMenuItem<UserRole?>>[
            const DropdownMenuItem<UserRole?>(
              value: null,
              child: Text('All roles'),
            ),
            for (final UserRole r in UserRole.values)
              if (r != UserRole.customer && r != UserRole.super_admin)
                DropdownMenuItem<UserRole?>(value: r, child: Text(r.label)),
          ],
          onChanged: (UserRole? v) => setState(() => _roleFilter = v),
        ),
        DropdownButton<bool?>(
          value: _activeFilter,
          hint: const Text('All statuses'),
          items: const <DropdownMenuItem<bool?>>[
            DropdownMenuItem<bool?>(value: null, child: Text('All statuses')),
            DropdownMenuItem<bool?>(value: true, child: Text('Active')),
            DropdownMenuItem<bool?>(value: false, child: Text('Inactive')),
          ],
          onChanged: (bool? v) => setState(() => _activeFilter = v),
        ),
      ],
    );
  }

  Widget _buildList(
    AsyncValue<List<BusinessMembership>> members,
    bool canManage,
  ) {
    return members.when(
      loading: () => const Card(child: SkeletonRows(rows: 4)),
      error: (Object error, StackTrace _) => Card(
        child: ErrorState(
          message: mapError(
            error,
            fallbackMessage: 'We could not load employees.',
          ).userMessage,
          onRetry: () => ref.invalidate(businessMembersProvider),
        ),
      ),
      data: (List<BusinessMembership> all) {
        final List<BusinessMembership> filtered = all
            .where(_matches)
            .toList(growable: false);
        if (filtered.isEmpty) {
          return Card(
            child: EmptyState(
              icon: Icons.group_outlined,
              title: all.isEmpty ? 'No employees yet' : 'No matches',
              message: all.isEmpty
                  ? 'Add your first employee to get started.'
                  : 'Try a different search or filter.',
              actionLabel: canManage && all.isEmpty ? 'Add Employee' : null,
              onAction: canManage && all.isEmpty ? _addEmployee : null,
              actionIcon: Icons.person_add_outlined,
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
                    _requestProfile(filtered[i].uid);
                    return _MemberRow(
                      member: filtered[i],
                      displayName: _displayName(filtered[i]),
                      email: _email(filtered[i]),
                      canManage: canManage,
                      onChangeRole: () => _changeRole(filtered[i]),
                      onToggleActive: () => _toggleActive(filtered[i]),
                      onRemove: () => _removeMember(filtered[i]),
                    );
                  },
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

/// One employee row: identity, role chip, status, dates, actions.
class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.displayName,
    required this.email,
    required this.canManage,
    required this.onChangeRole,
    required this.onToggleActive,
    required this.onRemove,
  });

  final BusinessMembership member;
  final String displayName;
  final String email;
  final bool canManage;
  final VoidCallback onChangeRole;
  final VoidCallback onToggleActive;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: <Widget>[
          CircleAvatar(
            radius: 18,
            child: Text(
              displayName.isEmpty ? '?' : displayName[0].toUpperCase(),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: member.isActive ? null : scheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  email.isEmpty ? member.uid : email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Chip(
            label: Text(member.role.label),
            visualDensity: VisualDensity.compact,
          ),
          const SizedBox(width: AppSpacing.sm),
          Chip(
            label: Text(member.isActive ? 'Active' : 'Inactive'),
            labelStyle: TextStyle(
              fontSize: 12,
              color: member.isActive ? scheme.primary : scheme.error,
            ),
            visualDensity: VisualDensity.compact,
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            'Added ${_formatDate(member.createdAt)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (canManage) ...<Widget>[
            IconButton(
              tooltip: 'Change role',
              icon: const Icon(Icons.badge_outlined, size: 18),
              onPressed: onChangeRole,
            ),
            IconButton(
              tooltip: member.isActive ? 'Deactivate' : 'Reactivate',
              icon: Icon(
                member.isActive
                    ? Icons.block_outlined
                    : Icons.restart_alt_rounded,
                size: 18,
              ),
              onPressed: onToggleActive,
            ),
            IconButton(
              tooltip: 'Remove from business',
              icon: const Icon(Icons.person_remove_outlined, size: 18),
              onPressed: onRemove,
            ),
          ],
        ],
      ),
    );
  }
}
