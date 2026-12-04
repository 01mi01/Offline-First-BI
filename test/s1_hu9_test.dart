import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/data/repositories/material_repository.dart';
import 'package:offline_first_bi/data/repositories/product_repository.dart';
import 'package:offline_first_bi/data/repositories/purchase_repository.dart';
import 'package:offline_first_bi/models/default_records.dart';
import 'package:drift/drift.dart' hide Column, isNull, isNotNull;

void main() {
  group('S1-HU9-01', () {
    group('registering a purchase', () {
      late AppDatabase db;
      late PurchaseRepository repository;

      setUp(() async {
        db = AppDatabase.forTesting(NativeDatabase.memory());
        repository = PurchaseRepository(db);
        final unit = await (db.select(
          db.units,
        )..where((u) => u.name.equals('unidad'))).getSingle();
        await db
            .into(db.materials)
            .insert(
              MaterialsCompanion.insert(
                name: 'Material 1',
                unitId: unit.id,
                pricePerUnit: 2.0,
                stock: const Value(10.0),
              ),
            );
      });

      tearDown(() async {
        await db.close();
      });

      test(
        'createPurchase of materials increases stock and updates the unit price',
        () async {
          await repository.createPurchase(
            supplierId: null,
            isMaterial: true,
            description: null,
            totalAmount: 5 * 3.0,
            date: DateTime(2024, 1, 1),
            locationId: null,
            eventId: null,
            items: [
              {'materialId': 1, 'quantity': 5.0, 'unitPrice': 3.0},
            ],
          );

          final material = await (db.select(
            db.materials,
          )..where((m) => m.id.equals(1))).getSingle();

          expect(material.stock, 15);
          expect(material.pricePerUnit, 3.0);

          final purchases = await repository.getAll();
          expect(purchases, hasLength(1));
          expect(purchases.first.isMaterial, isTrue);

          final items = await repository.getItemsForPurchase(
            purchases.first.id,
          );
          expect(items, hasLength(1));
          expect(items.first.subtotal, 15);
        },
      );
    });
  });

  group('S1-HU9-02', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      await db.select(db.modules).get();
    });

    tearDown(() async {
      await db.close();
    });

    group('Gestión de compras', () {
      late PurchaseRepository purchases;
      late MaterialRepository materials;

      setUp(() {
        purchases = PurchaseRepository(db);
        materials = MaterialRepository(db);
      });

      Future<int> material(String name, double stock) async {
        final unit = await (db.select(
          db.units,
        )..where((u) => u.name.equals('unidad'))).getSingle();
        return materials.save(
          name: name,
          unitId: unit.id,
          stock: stock,
          pricePerUnit: 2,
        );
      }

      Future<double> stockOf(int id) async => (await (db.select(
        db.materials,
      )..where((m) => m.id.equals(id))).getSingle()).stock;

      test(
        'a general expense keeps its description and leaves the stock alone',
        () async {
          final id = await material('Cinta', 4);
          await purchases.createPurchase(
            supplierId: null,
            isMaterial: false,
            description: 'Pasaje de bus',
            totalAmount: 30,
            date: DateTime(2026, 11, 3, 12),
            locationId: null,
            eventId: null,
            items: const [],
          );
          expect(await stockOf(id), 4);
          final expense = (await db.select(db.purchases).get()).firstWhere(
            (p) => !p.isMaterial,
          );
          expect(expense.description, 'Pasaje de bus');
          expect(expense.totalAmount, 30);
        },
      );
    });
  });

  group('S1-HU9-03', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      await db.select(db.modules).get();
    });

    tearDown(() async {
      await db.close();
    });

    group('Gestión de compras', () {
      late PurchaseRepository purchases;
      late MaterialRepository materials;

      setUp(() {
        purchases = PurchaseRepository(db);
        materials = MaterialRepository(db);
      });

      Future<int> material(String name, double stock) async {
        final unit = await (db.select(
          db.units,
        )..where((u) => u.name.equals('unidad'))).getSingle();
        return materials.save(
          name: name,
          unitId: unit.id,
          stock: stock,
          pricePerUnit: 2,
        );
      }

      Future<void> buy(int materialId, double quantity) =>
          purchases.createPurchase(
            supplierId: null,
            isMaterial: true,
            description: null,
            totalAmount: quantity * 2,
            date: DateTime(2026, 11, 3, 12),
            locationId: null,
            eventId: null,
            items: [
              {
                'materialId': materialId,
                'quantity': quantity,
                'unitPrice': 2.0,
              },
            ],
          );

      test('a purchase without supplier goes to Sin proveedor', () async {
        final id = await material('Cinta', 0);
        await buy(id, 1);
        final purchase = await db.select(db.purchases).getSingle();
        final supplier = await (db.select(
          db.suppliers,
        )..where((s) => s.id.equals(purchase.supplierId!))).getSingle();
        expect(supplier.name, DefaultRecords.supplier);
      });
    });
  });

  group('S1-HU9-04', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      await db.select(db.modules).get();
    });

    tearDown(() async {
      await db.close();
    });

    group('Gestión de compras', () {
      late PurchaseRepository purchases;
      late MaterialRepository materials;

      setUp(() {
        purchases = PurchaseRepository(db);
        materials = MaterialRepository(db);
      });

      Future<int> material(String name, double stock) async {
        final unit = await (db.select(
          db.units,
        )..where((u) => u.name.equals('unidad'))).getSingle();
        return materials.save(
          name: name,
          unitId: unit.id,
          stock: stock,
          pricePerUnit: 2,
        );
      }

      Future<double> stockOf(int id) async => (await (db.select(
        db.materials,
      )..where((m) => m.id.equals(id))).getSingle()).stock;

      Future<void> buy(int materialId, double quantity) =>
          purchases.createPurchase(
            supplierId: null,
            isMaterial: true,
            description: null,
            totalAmount: quantity * 2,
            date: DateTime(2026, 11, 3, 12),
            locationId: null,
            eventId: null,
            items: [
              {
                'materialId': materialId,
                'quantity': quantity,
                'unitPrice': 2.0,
              },
            ],
          );

      test(
        'cancelling takes the stock back out and keeps the purchase',
        () async {
          final id = await material('Cinta', 0);
          await buy(id, 10);
          final purchaseId = (await db.select(db.purchases).getSingle()).id;
          expect(await purchases.cancelPurchase(purchaseId), isNull);
          expect(await stockOf(id), 0);
          final row = await db.select(db.purchases).getSingle();
          expect(row.isCanceled, isTrue);
          expect(await db.select(db.purchaseItems).get(), hasLength(1));
        },
      );
    });
  });

  group('S1-HU9-05', () {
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

    group('Gestión de compras', () {
      late PurchaseRepository purchases;
      late MaterialRepository materials;

      setUp(() {
        purchases = PurchaseRepository(db);
        materials = MaterialRepository(db);
      });

      Future<int> material(String name, double stock) async {
        final unit = await (db.select(
          db.units,
        )..where((u) => u.name.equals('unidad'))).getSingle();
        return materials.save(
          name: name,
          unitId: unit.id,
          stock: stock,
          pricePerUnit: 2,
        );
      }

      Future<double> stockOf(int id) async => (await (db.select(
        db.materials,
      )..where((m) => m.id.equals(id))).getSingle()).stock;

      Future<void> buy(int materialId, double quantity) =>
          purchases.createPurchase(
            supplierId: null,
            isMaterial: true,
            description: null,
            totalAmount: quantity * 2,
            date: DateTime(2026, 11, 3, 12),
            locationId: null,
            eventId: null,
            items: [
              {
                'materialId': materialId,
                'quantity': quantity,
                'unitPrice': 2.0,
              },
            ],
          );

      test(
        'cancelling is rejected when the stock would go below zero',
        () async {
          final id = await material('Cinta', 0);
          await buy(id, 10);
          final purchaseId = (await db.select(db.purchases).getSingle()).id;
          await products.save(name: 'Pin', priceA: 5, stock: 1);
          final productId =
              (await products.getAllIncludingInactive()).single.id;
          await materials.registerMaterialUsage(
            productId: productId,
            materialId: id,
            quantityUsed: 8,
          );
          expect(
            await purchases.cancelPurchase(purchaseId),
            PurchaseRepository.cancelBlockedMessage(['Cinta']),
          );
          expect(await stockOf(id), 2);
          expect(
            (await db.select(db.purchases).getSingle()).isCanceled,
            isFalse,
          );
        },
      );
    });
  });
}
