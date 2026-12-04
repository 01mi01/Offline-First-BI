import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/data/repositories/material_repository.dart';
import 'package:offline_first_bi/data/repositories/product_repository.dart';
import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:flutter/material.dart' hide Material;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:offline_first_bi/application/database_provider.dart';
import 'package:offline_first_bi/models/unit_model.dart';
import 'package:offline_first_bi/presentation/dialogs/material_dialog.dart';
import 'package:offline_first_bi/theme/app_theme.dart';
import 'helpers/form_finders.dart';

void main() {
  group('S1-HU7-01', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      await db.select(db.modules).get();
    });

    tearDown(() async {
      await db.close();
    });

    group('Gestión de materiales', () {
      late MaterialRepository materials;

      Future<int> unitId(String name) async => (await (db.select(
        db.units,
      )..where((u) => u.name.equals(name))).getSingle()).id;

      setUp(() {
        materials = MaterialRepository(db);
      });

      test('stock above zero creates a purchase for that quantity', () async {
        final id = await materials.save(
          name: 'Cartulina',
          unitId: await unitId('paquete'),
          stock: 5,
          pricePerUnit: 15,
        );
        final items = await db.select(db.purchaseItems).get();
        expect(items, hasLength(1));
        expect(items.single.materialId, id);
        expect(items.single.quantity, 5);
        final purchase = await db.select(db.purchases).getSingle();
        expect(purchase.totalAmount, 75);
        expect(purchase.notes, MaterialRepository.initialStockPurchaseNote);
      });
    });
  });

  group('S1-HU7-02', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    late AppDatabase db;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> openSheet(
      WidgetTester tester,
      Widget sheet, {
      Size size = const Size(412, 1600),
    }) async {
      tester.view.physicalSize = size;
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
                    builder: (_) => sheet,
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

    Future<void> chooseUnit(WidgetTester tester, String name) async {
      await chooseOption(tester, 'Unidad', unitDisplayName(name));
    }

    Future<void> type(WidgetTester tester, String label, String text) async {
      await tester.enterText(fieldLabeled(label), text);
      await tester.pumpAndSettle();
    }

    String textOf(WidgetTester tester, String label) =>
        tester.widget<TextFormField>(fieldLabeled(label)).controller!.text;

    Future<Material> materialNamed(String name) => (db.select(
      db.materials,
    )..where((m) => m.name.equals(name))).getSingle();

    group('Nuevo material', () {
      testWidgets('Bs. 35 paid for 0.5 shows 70 per unit and stores it', (
        tester,
      ) async {
        await openSheet(tester, const MaterialDialog());
        await type(tester, 'Nombre', 'Resina parte B');
        await chooseUnit(tester, 'contenedor');
        await type(tester, 'Stock', '0.5');
        await type(tester, 'Total pagado (Bs.)', '35');
        expect(textOf(tester, 'Precio por unidad (Bs.)'), '70.00');

        await tester.tap(find.text('Crear'));
        await tester.pumpAndSettle();
        final m = await materialNamed('Resina parte B');
        expect(m.pricePerUnit, 70);
        expect(m.stock, 0.5);
        final purchase = await db.select(db.purchases).getSingle();
        expect(purchase.totalAmount, 35);
      });
    });
  });

  group('S1-HU7-03', () {
    late AppDatabase db;
    late MaterialRepository repository;

    Future<double> stockOf(int materialId) async => (await (db.select(
      db.materials,
    )..where((m) => m.id.equals(materialId))).getSingle()).stock;

    Future<ProductMaterial> recordFor(int productId, int materialId) =>
        (db.select(db.productMaterials)..where(
              (pm) =>
                  pm.productId.equals(productId) &
                  pm.materialId.equals(materialId),
            ))
            .getSingle();

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repository = MaterialRepository(db);

      await db
          .into(db.products)
          .insert(
            ProductsCompanion.insert(
              categoryId: 1,
              name: 'Tote bag negra',
              priceA: 10,
              priceB: 8,
              stock: const Value(5),
            ),
          );
      final unit = await (db.select(
        db.units,
      )..where((u) => u.name.equals('contenedor'))).getSingle();
      for (final name in ['Tela beige', 'Resina parte A']) {
        await db
            .into(db.materials)
            .insert(
              MaterialsCompanion.insert(
                name: name,
                unitId: unit.id,
                pricePerUnit: 3.5,
                stock: const Value(10),
              ),
            );
      }
    });

    tearDown(() async {
      await db.close();
    });

    group('registering usage again for an already-linked product+material', () {
      Future<int> rowCount() async =>
          (await db.select(db.productMaterials).get()).length;

      test(
        'adds to quantity_used instead of replacing it (0.25 + 0.75 = 1.0)',
        () async {
          expect(
            await repository.registerMaterialUsage(
              productId: 1,
              materialId: 1,
              quantityUsed: 0.25,
            ),
            isNull,
          );
          expect((await recordFor(1, 1)).quantityUsed, 0.25);

          expect(
            await repository.registerMaterialUsage(
              productId: 1,
              materialId: 1,
              quantityUsed: 0.75,
            ),
            isNull,
          );

          expect((await recordFor(1, 1)).quantityUsed, 1.0);
          expect(
            await rowCount(),
            1,
            reason: 'sigue siendo una sola fila por par',
          );
        },
      );

      test('stock goes down only by each newly registered amount', () async {
        await repository.registerMaterialUsage(
          productId: 1,
          materialId: 1,
          quantityUsed: 0.25,
        );
        expect(await stockOf(1), 9.75);

        await repository.registerMaterialUsage(
          productId: 1,
          materialId: 1,
          quantityUsed: 0.75,
        );
        expect(await stockOf(1), 9.0);
      });
    });
  });

  group('S1-HU7-04', () {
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

    group('Gestión de materiales', () {
      late MaterialRepository materials;

      Future<int> unitId(String name) async => (await (db.select(
        db.units,
      )..where((u) => u.name.equals(name))).getSingle()).id;

      setUp(() {
        materials = MaterialRepository(db);
      });

      test('usage above the available stock is rejected', () async {
        final materialId = await materials.save(
          name: 'Base',
          unitId: await unitId('unidad'),
          stock: 3,
          pricePerUnit: 2,
        );
        await products.save(name: 'Pin', priceA: 5, stock: 1);
        final productId = (await products.getAllIncludingInactive()).single.id;
        final error = await materials.registerMaterialUsage(
          productId: productId,
          materialId: materialId,
          quantityUsed: 4,
        );
        expect(error, contains('Stock insuficiente'));
        expect(await db.select(db.productMaterials).get(), isEmpty);
      });
    });
  });

  group('S1-HU7-05', () {
    group('material usage', () {
      late AppDatabase db;
      late MaterialRepository repository;

      Future<double> stockOf(int materialId) async => (await (db.select(
        db.materials,
      )..where((m) => m.id.equals(materialId))).getSingle()).stock;

      Future<ProductMaterial> recordFor(int productId, int materialId) =>
          (db.select(db.productMaterials)..where(
                (pm) =>
                    pm.productId.equals(productId) &
                    pm.materialId.equals(materialId),
              ))
              .getSingle();

      setUp(() async {
        db = AppDatabase.forTesting(NativeDatabase.memory());
        repository = MaterialRepository(db);

        await db
            .into(db.products)
            .insert(
              ProductsCompanion.insert(
                categoryId: 1,
                name: 'Tote bag negra',
                priceA: 10,
                priceB: 8,
                stock: const Value(5),
              ),
            );
        final unit = await (db.select(
          db.units,
        )..where((u) => u.name.equals('contenedor'))).getSingle();
        for (final name in ['Tela beige', 'Resina parte A']) {
          await db
              .into(db.materials)
              .insert(
                MaterialsCompanion.insert(
                  name: name,
                  unitId: unit.id,
                  pricePerUnit: 3.5,
                  stock: const Value(10),
                ),
              );
        }
      });

      tearDown(() async {
        await db.close();
      });

      test(
        'gives the used quantity back to the material and marks the record as '
        'canceled, keeping it as history',
        () async {
          await repository.registerMaterialUsage(
            productId: 1,
            materialId: 1,
            quantityUsed: 2.5,
          );
          expect(await stockOf(1), 7.5);
          final record = await recordFor(1, 1);
          expect(record.isCanceled, isFalse);
          expect(record.canceledAt, isNull);

          final error = await repository.cancelMaterialUsage(record.id);

          expect(error, isNull);
          expect(await stockOf(1), 10);
          final after = await recordFor(1, 1);
          expect(after.isCanceled, isTrue);
          expect(after.canceledAt, isNotNull);
          expect(after.quantityUsed, 2.5);
        },
      );
    });
  });
}
