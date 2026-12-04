import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/data/repositories/product_repository.dart';
import 'package:offline_first_bi/data/repositories/sale_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:offline_first_bi/application/database_provider.dart';
import 'package:offline_first_bi/models/product_model.dart';
import 'package:offline_first_bi/presentation/dialogs/product_dialog.dart';
import 'package:offline_first_bi/theme/app_theme.dart';
import 'helpers/form_finders.dart';
import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:offline_first_bi/models/sale_model.dart';
import 'package:offline_first_bi/presentation/dialogs/sale_dialog.dart';
import 'helpers/search_helpers.dart';

Future<void> _openProductDialog(
  WidgetTester tester,
  AppDatabase db, {
  ProductModel? product,
}) async {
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
                builder: (_) => ProductDialog(product: product),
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

Future<void> _type(WidgetTester tester, String label, String text) async {
  final field = fieldLabeled(label);
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

void main() {
  group('S1-HU6-01', () {
    late AppDatabase db;
    late ProductRepository products;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      products = ProductRepository(db);
      await db.select(db.modules).get();
    });

    tearDown(() async {
      await db.close();
    });

    group('Gestión de inventario', () {
      test('only one sale price fills the other with the same value', () async {
        await products.save(name: 'Solo A', priceA: 12.5, stock: 1);
        await products.save(name: 'Solo B', priceB: 7, stock: 1);
        final all = await products.getAllIncludingInactive();
        final a = all.firstWhere((p) => p.name == 'Solo A');
        final b = all.firstWhere((p) => p.name == 'Solo B');
        expect([a.priceA, a.priceB], [12.5, 12.5]);
        expect([b.priceA, b.priceB], [7, 7]);
      });
    });
  });

  group('S1-HU6-01', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> create(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Crear'));
      await tester.tap(find.text('Crear'));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'only Precio A is enough: Precio B is saved with the same value',
      (tester) async {
        await _openProductDialog(tester, db);

        await _type(tester, 'Nombre', 'Estuches');
        await _type(tester, 'Precio A (Bs.)', '55');
        await _type(tester, 'Stock', '10');
        await create(tester);

        expect(find.byType(ProductDialog), findsNothing);
        final product = (await ProductRepository(
          db,
        ).getAllIncludingInactive()).single;
        expect(product.priceA, 55.0);
        expect(product.priceB, 55.0);
      },
    );
  });

  group('S1-HU6-02', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets('the production cost must be lower than BOTH sale prices', (
      tester,
    ) async {
      await _openProductDialog(tester, db);

      await _type(tester, 'Nombre', 'Estuches');
      await _type(tester, 'Precio A (Bs.)', '55');
      await _type(tester, 'Precio B (Bs.)', '40');
      await _type(tester, 'Costo de producción (Bs.)', '45');
      await _type(tester, 'Stock', '10');

      await tester.ensureVisible(find.text('Crear'));
      await tester.tap(find.text('Crear'));
      await tester.pumpAndSettle();

      expect(
        find.text('Debe ser menor a los precios de venta'),
        findsOneWidget,
      );
      expect(await ProductRepository(db).getAllIncludingInactive(), isEmpty);
    });
  });

  group('S1-HU6-03', () {
    late AppDatabase db;
    late ProductRepository products;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      products = ProductRepository(db);
      await db.select(db.modules).get();
    });

    tearDown(() async {
      await db.close();
    });

    group('Gestión de inventario', () {
      test(
        'a name already used, even by an inactive product, is rejected',
        () async {
          await products.save(name: 'Llavero', priceA: 5, stock: 0);
          final id = (await products.getAllIncludingInactive()).single.id;
          await products.save(
            id: id,
            name: 'Llavero',
            priceA: 5,
            stock: 0,
            isActive: false,
          );
          expect(
            () => products.save(name: ' llavero ', priceA: 6, stock: 1),
            throwsA(
              predicate((e) => e.toString().contains('Ya existe un producto')),
            ),
          );
        },
      );
    });
  });

  group('S1-HU6-04', () {
    late AppDatabase db;
    late int cuadro;
    late int marco;

    Future<SaleModel> seedSale({
      required List<(int, int, double, String)> lines,
      double discount = 0,
    }) async {
      final repository = SaleRepository(db);
      final subtotal = lines.fold<double>(0, (t, l) => t + l.$2 * l.$3);
      await repository.createSale(
        clientId: 1,
        locationId: null,
        eventId: null,
        totalAmount: subtotal,
        discount: discount,
        finalAmount: subtotal - discount,
        date: DateTime(2024, 1, 1),
        items: [
          for (final l in lines)
            {
              'productId': l.$1,
              'quantity': l.$2,
              'unitPrice': l.$3,
              'priceType': l.$4,
            },
        ],
      );
      return (await repository.getAll()).single;
    }

    Future<void> openEdit(WidgetTester tester, SaleModel sale) async {
      tester.view.physicalSize = const Size(412, 1400);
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
                    builder: (_) => SaleDialog(sale: sale),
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

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      cuadro = await db
          .into(db.products)
          .insert(
            ProductsCompanion.insert(
              categoryId: 1,
              name: 'Cuadro',
              priceA: 20,
              priceB: 25,
              stock: const Value(10),
            ),
          );
      marco = await db
          .into(db.products)
          .insert(
            ProductsCompanion.insert(
              categoryId: 1,
              name: 'Marco',
              priceA: 10,
              priceB: 12,
              stock: const Value(10),
            ),
          );
    });

    tearDown(() async {
      await db.close();
    });

    group('editing a sale with a product that is now inactive', () {
      Future<SaleModel> seedAndDeactivate() async {
        final sale = await seedSale(
          lines: [(cuadro, 1, 25.0, 'B'), (marco, 2, 12.0, 'B')],
        );
        await (db.update(db.products)..where((p) => p.id.equals(marco))).write(
          const ProductsCompanion(isActive: Value(false)),
        );
        return sale;
      }

      testWidgets('the product search does not offer inactive products', (
        tester,
      ) async {
        final sale = await seedAndDeactivate();

        await openEdit(tester, sale);
        await searchProducts(tester, 'Marco');

        expect(find.textContaining('Stock:'), findsNothing);
        expect(find.byIcon(Icons.add_circle_rounded), findsNothing);
      });
    });
  });
}
