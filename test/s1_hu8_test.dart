import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/data/repositories/product_repository.dart';
import 'package:offline_first_bi/data/repositories/sale_repository.dart';
import 'package:offline_first_bi/models/default_records.dart';
import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:offline_first_bi/application/database_provider.dart';
import 'package:offline_first_bi/presentation/dialogs/sale_dialog.dart';
import 'package:offline_first_bi/presentation/widgets/searchable_picker.dart';
import 'package:offline_first_bi/theme/app_theme.dart';
import 'helpers/search_helpers.dart';

Future<void> _openSaleDialog(WidgetTester tester, AppDatabase db) async {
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
                builder: (_) => const SaleDialog(),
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

void main() {
  group('S1-HU8-01', () {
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

    group('Gestión de ventas', () {
      late SaleRepository sales;

      setUp(() {
        sales = SaleRepository(db);
      });

      Future<int> product(String name, {int stock = 10}) async {
        await products.save(name: name, priceA: 20, priceB: 15, stock: stock);
        return (await products.getAllIncludingInactive())
            .firstWhere((p) => p.name == name)
            .id;
      }

      Future<void> sell(int productId, int quantity, {int? clientId}) =>
          sales.createSale(
            clientId: clientId,
            locationId: null,
            eventId: null,
            totalAmount: 15.0 * quantity,
            discount: 0,
            finalAmount: 15.0 * quantity,
            date: DateTime(2026, 11, 3, 12),
            items: [
              {
                'productId': productId,
                'quantity': quantity,
                'unitPrice': 15.0,
                'priceType': 'B',
              },
            ],
          );

      test(
        'registering a sale takes the sold quantity out of the stock',
        () async {
          final id = await product('Pin');
          await sell(id, 4);
          expect((await products.getAllIncludingInactive()).single.stock, 6);
        },
      );
    });
  });

  group('S1-HU8-01', () {
    group('selling', () {
      late AppDatabase db;
      late SaleRepository repository;

      setUp(() async {
        db = AppDatabase.forTesting(NativeDatabase.memory());
        repository = SaleRepository(db);
        await db
            .into(db.products)
            .insert(
              ProductsCompanion.insert(
                categoryId: 1,
                name: 'Producto 1',
                priceA: 10,
                priceB: 10,
                stock: const Value(10),
              ),
            );
        await db
            .into(db.products)
            .insert(
              ProductsCompanion.insert(
                categoryId: 1,
                name: 'Producto 2',
                priceA: 5,
                priceB: 5,
                stock: const Value(5),
              ),
            );
      });

      tearDown(() async {
        await db.close();
      });

      test('createSale deducts stock for every item sold', () async {
        await repository.createSale(
          clientId: null,
          locationId: null,
          eventId: null,
          totalAmount: 3 * 10 + 2 * 5,
          discount: 0,
          finalAmount: 3 * 10 + 2 * 5,
          date: DateTime(2024, 1, 1),
          items: [
            {'productId': 1, 'quantity': 3, 'unitPrice': 10.0},
            {'productId': 2, 'quantity': 2, 'unitPrice': 5.0},
          ],
        );

        final p1 = await (db.select(
          db.products,
        )..where((p) => p.id.equals(1))).getSingle();
        final p2 = await (db.select(
          db.products,
        )..where((p) => p.id.equals(2))).getSingle();

        expect(p1.stock, 7);
        expect(p2.stock, 3);

        final sales = await repository.getAll();
        expect(sales, hasLength(1));
        expect(sales.first.finalAmount, 40);

        final items = await repository.getItemsForSale(sales.first.id);
        expect(items, hasLength(2));
      });
    });
  });

  group('S1-HU8-03', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      await db
          .into(db.products)
          .insert(
            ProductsCompanion.insert(
              categoryId: 1,
              name: 'Libro',
              priceA: 20.0,
              priceB: 20.0,
              stock: const Value(50),
            ),
          );
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets(
      'shows a validation error instead of saving when the discount exceeds the subtotal',
      (tester) async {
        await _openSaleDialog(tester, db);

        await pickFromSearch(
          tester,
          find.byType(SearchablePickerField<int>).at(0),
          'Sin nombre',
          'Sin nombre',
        );

        await searchProducts(tester, 'Libro');
        await tester.tap(find.byIcon(Icons.add_circle_rounded));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, '0.00'),
          '999',
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Registrar venta'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Registrar venta'));
        await tester.pumpAndSettle();

        expect(
          find.text('El descuento no puede ser mayor al subtotal'),
          findsOneWidget,
        );
        expect(find.byType(SaleDialog), findsOneWidget);

        final repository = SaleRepository(db);
        expect(await repository.getAll(), isEmpty);
      },
    );
  });

  group('S1-HU8-03', () {
    group('SaleRepository pure calculations (no database needed)', () {
      late AppDatabase db;
      late SaleRepository repository;

      setUpAll(() {
        db = AppDatabase.forTesting(NativeDatabase.memory());
        repository = SaleRepository(db);
      });

      tearDownAll(() async {
        await db.close();
      });

      test('calculateTotal subtracts the discount from the subtotal', () {
        expect(repository.calculateTotal(100, 20), 80);
      });
    });
  });

  group('S1-HU8-04', () {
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

    group('Gestión de ventas', () {
      late SaleRepository sales;

      setUp(() {
        sales = SaleRepository(db);
      });

      Future<int> product(String name, {int stock = 10}) async {
        await products.save(name: name, priceA: 20, priceB: 15, stock: stock);
        return (await products.getAllIncludingInactive())
            .firstWhere((p) => p.name == name)
            .id;
      }

      Future<void> sell(int productId, int quantity, {int? clientId}) =>
          sales.createSale(
            clientId: clientId,
            locationId: null,
            eventId: null,
            totalAmount: 15.0 * quantity,
            discount: 0,
            finalAmount: 15.0 * quantity,
            date: DateTime(2026, 11, 3, 12),
            items: [
              {
                'productId': productId,
                'quantity': quantity,
                'unitPrice': 15.0,
                'priceType': 'B',
              },
            ],
          );

      test(
        'a sale without client goes to the default client Sin nombre',
        () async {
          final id = await product('Pin');
          await sell(id, 2);
          final sale = await db.select(db.sales).getSingle();
          final client = await (db.select(
            db.clients,
          )..where((c) => c.id.equals(sale.clientId!))).getSingle();
          expect(client.name, DefaultRecords.client);
        },
      );
    });
  });

  group('S1-HU8-05', () {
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

    group('Gestión de ventas', () {
      late SaleRepository sales;

      setUp(() {
        sales = SaleRepository(db);
      });

      Future<int> product(String name, {int stock = 10}) async {
        await products.save(name: name, priceA: 20, priceB: 15, stock: stock);
        return (await products.getAllIncludingInactive())
            .firstWhere((p) => p.name == name)
            .id;
      }

      Future<void> sell(int productId, int quantity, {int? clientId}) =>
          sales.createSale(
            clientId: clientId,
            locationId: null,
            eventId: null,
            totalAmount: 15.0 * quantity,
            discount: 0,
            finalAmount: 15.0 * quantity,
            date: DateTime(2026, 11, 3, 12),
            items: [
              {
                'productId': productId,
                'quantity': quantity,
                'unitPrice': 15.0,
                'priceType': 'B',
              },
            ],
          );

      test(
        'canceling returns the stock and keeps the sale and its items',
        () async {
          final id = await product('Pin');
          await sell(id, 4);
          final saleId = (await db.select(db.sales).getSingle()).id;
          expect(await sales.cancelSale(saleId), isNull);
          expect((await products.getAllIncludingInactive()).single.stock, 10);
          final sale = await db.select(db.sales).getSingle();
          expect(sale.isCanceled, isTrue);
          expect(await db.select(db.saleItems).get(), hasLength(1));
        },
      );
    });
  });

  group('S1-HU8-05', () {
    group('canceling a sale', () {
      late AppDatabase db;
      late SaleRepository repository;

      Future<int> stockOf(int productId) async => (await (db.select(
        db.products,
      )..where((p) => p.id.equals(productId))).getSingle()).stock;

      setUp(() async {
        db = AppDatabase.forTesting(NativeDatabase.memory());
        repository = SaleRepository(db);
        for (final entry in {'Producto 1': 5, 'Producto 2': 4}.entries) {
          await db
              .into(db.products)
              .insert(
                ProductsCompanion.insert(
                  categoryId: 1,
                  name: entry.key,
                  priceA: 10,
                  priceB: 10,
                  stock: Value(entry.value),
                ),
              );
        }
      });

      tearDown(() async {
        await db.close();
      });

      test(
        'cancelSale gives the sold units back to the stock, marks the sale as '
        'canceled and keeps it (and its items) as history',
        () async {
          await repository.createSale(
            clientId: null,
            locationId: null,
            eventId: null,
            totalAmount: 3 * 10.0 + 2 * 10.0,
            discount: 5,
            finalAmount: 45,
            date: DateTime(2024, 1, 1),
            items: [
              {'productId': 1, 'quantity': 3, 'unitPrice': 10.0},
              {'productId': 2, 'quantity': 2, 'unitPrice': 10.0},
            ],
          );
          final sale = (await repository.getAll()).single;
          expect(sale.isCanceled, isFalse);
          expect(sale.canceledAt, isNull);
          expect(await stockOf(1), 2);
          expect(await stockOf(2), 2);

          final error = await repository.cancelSale(sale.id);

          expect(error, isNull);
          expect(await stockOf(1), 5);
          expect(await stockOf(2), 4);

          final all = await repository.getAll();
          expect(all, hasLength(1));
          expect(all.single.isCanceled, isTrue);
          expect(all.single.canceledAt, isNotNull);
          expect(all.single.finalAmount, 45);
          expect(all.single.discount, 5);
          expect(await repository.getItemsForSale(sale.id), hasLength(2));
        },
      );
    });
  });
}
