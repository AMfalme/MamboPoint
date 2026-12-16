// Widget tests for the Categories management page.
//
// CategoryRepository is faked with an in-memory store (implements +
// noSuchMethod, so no Firestore instance is ever constructed): records
// creates/updates/deactivations, mirrors duplicate + in-use rejection.
// Covers list/search, create, edit visibility, deactivate-blocked and
// reactivate, and manager-only write actions. Rules behaviour itself
// is covered by the drift guard + emulator spec, not by these mocks.

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mambopoint/core/providers/firebase_providers.dart';
import 'package:mambopoint/core/theme/app_theme.dart';
import 'package:mambopoint/core/utils/error_mapper.dart';
import 'package:mambopoint/features/auth/providers/session_providers.dart';
import 'package:mambopoint/features/products/data/category_repository.dart';
import 'package:mambopoint/features/products/presentation/categories_page.dart';
import 'package:mambopoint/features/products/providers/category_providers.dart';
import 'package:mambopoint/models/category.dart';
import 'package:mambopoint/models/user_role.dart';

const String _biz = 'biz-1';
const String _uid = 'owner-1';

class _FakeUser implements User {
  _FakeUser(this._uid);
  final String _uid;
  @override
  String get uid => _uid;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

class _FakeCategoryRepository implements CategoryRepository {
  _FakeCategoryRepository(this.store, this.productCategoryIds);

  final Map<String, Category> store;
  final List<String?> productCategoryIds;
  int createCalls = 0;

  @override
  Stream<List<Category>> watchCategories({
    required String businessId,
    bool includeInactive = false,
  }) {
    final List<Category> items =
        store.values
            .where((Category c) => includeInactive || c.isActive)
            .toList()
          ..sort((a, b) => a.nameLower.compareTo(b.nameLower));
    return Stream<List<Category>>.value(items);
  }

  @override
  Future<String> createCategory({
    required String businessId,
    required String name,
    String? description,
    required String createdBy,
  }) async {
    createCalls++;
    final String trimmed = name.trim();
    final bool dup = store.values.any(
      (Category c) => c.nameLower == trimmed.toLowerCase(),
    );
    if (dup) {
      throw const AppException(
        userMessage: 'A category with this name already exists.',
        code: 'duplicate-category',
      );
    }
    final String id = 'cat-${store.length + 1}';
    store[id] = Category(
      id: id,
      name: trimmed,
      description: description,
      isActive: true,
      createdAt: DateTime(2026, 12, 15),
      updatedAt: DateTime(2026, 12, 15),
      createdBy: createdBy,
      updatedBy: createdBy,
    );
    return id;
  }

  @override
  Future<void> updateCategory({
    required String businessId,
    required Category category,
    required String updatedBy,
  }) async {
    store[category.id] = category.copyWith(updatedBy: updatedBy);
  }

  @override
  Future<int> countProductsReferencing({
    required String businessId,
    required String categoryId,
  }) async => productCategoryIds.where((String? id) => id == categoryId).length;

  @override
  Future<void> deactivateCategory({
    required String businessId,
    required String categoryId,
    required String updatedBy,
  }) async {
    final int refs = await countProductsReferencing(
      businessId: businessId,
      categoryId: categoryId,
    );
    if (refs > 0) {
      throw AppException(
        userMessage: 'This category is used by $refs products.',
        code: 'category-in-use',
      );
    }
    store[categoryId] = store[categoryId]!.copyWith(isActive: false);
  }

  @override
  Future<void> reactivateCategory({
    required String businessId,
    required String categoryId,
    required String updatedBy,
  }) async {
    store[categoryId] = store[categoryId]!.copyWith(isActive: true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

void main() {
  late Map<String, Category> store;
  late _FakeCategoryRepository repo;

  setUp(() {
    store = <String, Category>{
      'c1': Category(
        id: 'c1',
        name: 'Vegetables',
        description: 'Fresh greens',
        createdAt: DateTime(2026, 1, 2),
        updatedAt: DateTime(2026, 1, 3),
        createdBy: _uid,
        updatedBy: _uid,
      ),
      'c2': Category(
        id: 'c2',
        name: 'Old Stock',
        isActive: false,
        createdBy: _uid,
        updatedBy: _uid,
      ),
    };
    repo = _FakeCategoryRepository(store, <String?>['c1', 'c1', null]);
  });

  List<Override> overridesFor({UserRole role = UserRole.owner}) => <Override>[
    categoryRepositoryProvider.overrideWithValue(repo),
    requireBusinessIdProvider.overrideWithValue(_biz),
    currentUserIdProvider.overrideWithValue(_uid),
    currentUserRoleProvider.overrideWithValue(role),
    authStateChangesProvider.overrideWithValue(
      AsyncValue<User?>.data(_FakeUser(_uid)),
    ),
  ];

  Future<void> pumpPage(
    WidgetTester tester, {
    UserRole role = UserRole.owner,
  }) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overridesFor(role: role),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(body: CategoriesPage()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('lists categories, inactive visible, search filters', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);
    expect(find.text('Vegetables'), findsOneWidget);
    expect(find.text('Old Stock'), findsOneWidget);
    expect(find.text('Inactive'), findsWidgets);

    await tester.enterText(find.byType(TextField).first, 'veg');
    await tester.pump();
    expect(find.text('Vegetables'), findsOneWidget);
    expect(find.text('Old Stock'), findsNothing);
  });

  testWidgets('create via dialog adds a category', (WidgetTester tester) async {
    await pumpPage(tester);
    await tester.tap(find.text('Add Category'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Fruits');
    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(store.values.any((Category c) => c.name == 'Fruits'), isTrue);
    expect(repo.createCalls, 1);
  });

  testWidgets('duplicate name surfaces the mapped error, no write', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);
    await tester.tap(find.text('Add Category'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'vegetables');
    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.text('A category with this name already exists.'),
      findsWidgets,
    );
    expect(
      store.values.where((Category c) => c.nameLower == 'vegetables'),
      hasLength(1),
    );
  });

  testWidgets('deactivate blocked while products reference it', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);
    await tester.tap(find.byTooltip('Deactivate').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deactivate').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('used by 2 products'), findsWidgets);
    expect(store['c1']!.isActive, isTrue);
  });

  testWidgets('reactivate an inactive category', (WidgetTester tester) async {
    await pumpPage(tester);
    await tester.tap(find.byTooltip('Reactivate'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(store['c2']!.isActive, isTrue);
  });

  testWidgets('non-manager sees no write actions', (WidgetTester tester) async {
    await pumpPage(tester, role: UserRole.staff);
    expect(find.text('Add Category'), findsNothing);
    expect(find.byTooltip('Edit'), findsNothing);
    expect(find.byTooltip('Deactivate'), findsNothing);
  });
}
