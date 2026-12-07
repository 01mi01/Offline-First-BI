import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/data/repositories/supplier_repository.dart';
import 'package:offline_first_bi/models/default_records.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:offline_first_bi/application/database_provider.dart';
import 'package:offline_first_bi/presentation/pages/suppliers_page.dart';
import 'package:offline_first_bi/theme/app_theme.dart';

void main() {
  group('S1-HU11-02', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      await db.select(db.modules).get();
    });

    tearDown(() async {
      await db.close();
    });

    group('Registros desactivados se conservan', () {
      test('the default supplier cannot be edited or deactivated', () async {
        final suppliers = SupplierRepository(db);
        final row = await (db.select(
          db.suppliers,
        )..where((s) => s.name.equals(DefaultRecords.supplier))).getSingle();
        expect(
          () => suppliers.save(id: row.id, name: 'Otro'),
          throwsA(isA<ProtectedRecordException>()),
        );
        expect(
          () => suppliers.save(
            id: row.id,
            name: DefaultRecords.supplier,
            isActive: false,
          ),
          throwsA(isA<ProtectedRecordException>()),
        );
      });
    });
  });

  group('S1-HU11-02', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    void bigScreen(WidgetTester tester) {
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }

    Future<void> pumpApp(WidgetTester tester, Widget home) async {
      bigScreen(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(theme: lightTheme, home: home),
        ),
      );
      await tester.pumpAndSettle();
    }

    group(
      'default records show a lock and cannot be edited from their detail',
      () {
        Future<void> expectDetail(
          WidgetTester tester,
          String name, {
          required bool editable,
        }) async {
          await tester.tap(find.text(name));
          await tester.pumpAndSettle();
          expect(
            find.text('Editar'),
            editable ? findsOneWidget : findsNothing,
            reason: name,
          );
          await tester.tap(find.byTooltip('Cerrar'));
          await tester.pumpAndSettle();
        }

        testWidgets(
          'suppliers: "Sin proveedor" is locked, the others stay editable',
          (tester) async {
            await SupplierRepository(db).save(name: 'Riverside Supply Co.');
            await pumpApp(tester, const SuppliersPage());

            await expectDetail(
              tester,
              DefaultRecords.supplier,
              editable: false,
            );
            await expectDetail(tester, 'Riverside Supply Co.', editable: true);
          },
        );
      },
    );
  });
}
