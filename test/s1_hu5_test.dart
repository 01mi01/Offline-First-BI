import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/application/category_provider.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/data/repositories/category_repository.dart';
import 'package:offline_first_bi/data/repositories/product_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:offline_first_bi/application/database_provider.dart';
import 'package:offline_first_bi/models/category_model.dart';
import 'package:offline_first_bi/presentation/dialogs/category_dialog.dart';
import 'package:offline_first_bi/theme/app_theme.dart';
import 'helpers/user_management_helpers.dart';

void main() {
  group('S1-HU5-01', () {
    late AppDatabase db;
    late CategoryRepository categories;
    late ProductRepository products;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      categories = CategoryRepository(db);
      products = ProductRepository(db);
      await db.select(db.modules).get();
    });

    tearDown(() async {
      await db.close();
    });

    group('Gestión de categorías', () {
      test('a category with active products cannot be deactivated', () async {
        await categories.save(name: 'Bolsas');
        final bolsas = (await categories.getAllIncludingInactive()).firstWhere(
          (c) => c.name == 'Bolsas',
        );
        await products.save(
          categoryId: bolsas.id,
          name: 'Tote',
          priceA: 10,
          stock: 1,
        );
        final notifier = CategoryNotifier(categories);
        await Future<void>.delayed(Duration.zero);
        await notifier.save(id: bolsas.id, name: 'Bolsas', isActive: false);
        expect(notifier.state.error, contains('productos activos'));
        final row = await (db.select(
          db.categories,
        )..where((c) => c.id.equals(bolsas.id))).getSingle();
        expect(row.isActive, isTrue);
      });
    });
  });

  group('S1-HU5-01', () {
    late AppDatabase db;
    late CategoryRepository categories;

    setUp(() async {
      db = newTestDatabase();
      categories = CategoryRepository(db);
      await db.select(db.modules).get();
    });

    tearDown(() async {
      await db.close();
    });

    Future<CategoryModel> category(
      String name, {
      bool withProduct = false,
    }) async {
      await categories.save(name: name);
      final saved = (await categories.getAllIncludingInactive()).firstWhere(
        (c) => c.name == name,
      );
      if (withProduct) {
        await ProductRepository(
          db,
        ).save(categoryId: saved.id, name: 'Tote', priceA: 10, stock: 1);
      }
      return saved;
    }

    Future<void> openForm(WidgetTester tester, CategoryModel category) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: lightTheme,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => CategoryDialog(category: category),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    Future<void> turnOff(WidgetTester tester) async {
      final toggle = find.byType(Switch);
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
    }

    testWidgets(
      'a category with active products is refused before any dialog and the '
      'switch stays on',
      (tester) async {
        await openForm(tester, await category('Bolsas', withProduct: true));

        await turnOff(tester);

        expect(find.text(categoryWithActiveProductsMessage), findsOneWidget);
        expect(find.text('¿Desactivar la categoría?'), findsNothing);
        expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
        final row = await (db.select(
          db.categories,
        )..where((c) => c.name.equals('Bolsas'))).getSingle();
        expect(row.isActive, isTrue);
      },
    );
  });
}
