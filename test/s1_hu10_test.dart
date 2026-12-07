import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/data/repositories/client_repository.dart';
import 'package:offline_first_bi/models/default_records.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:offline_first_bi/application/database_provider.dart';
import 'package:offline_first_bi/theme/app_theme.dart';
import 'package:offline_first_bi/presentation/pages/clients_page.dart';

void main() {
  group('S1-HU10-01', () {
    late AppDatabase db;
    late ClientRepository clients;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      clients = ClientRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    Future<List<String>> namesOf(String name) async {
      final all = await clients.getAllIncludingInactive();
      return [
        for (final c in all)
          if (c.name == name) c.name,
      ];
    }

    group('clients may share a name', () {
      test('with an active client, ignoring case and accents', () async {
        final first = await clients.save(name: 'José Pérez');
        final second = await clients.save(name: 'José Pérez');
        final third = await clients.save(name: 'JOSE PEREZ');
        final fourth = await clients.save(name: 'jose perez');

        expect({first, second, third, fourth}, hasLength(4));
        expect(await namesOf('José Pérez'), hasLength(2));
        final all = await clients.getAllIncludingInactive();
        expect(all.where((c) => c.id == third).single.name, 'JOSE PEREZ');
      });
    });
  });

  group('S1-HU10-02', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      await db.select(db.modules).get();
    });

    tearDown(() async {
      await db.close();
    });

    group('Registros desactivados se conservan', () {
      test('the default client cannot be edited or deactivated', () async {
        final clients = ClientRepository(db);
        final row = await (db.select(
          db.clients,
        )..where((c) => c.name.equals(DefaultRecords.client))).getSingle();
        expect(
          () => clients.save(id: row.id, name: 'Otro'),
          throwsA(isA<ProtectedRecordException>()),
        );
        expect(
          () => clients.save(
            id: row.id,
            name: DefaultRecords.client,
            isActive: false,
          ),
          throwsA(isA<ProtectedRecordException>()),
        );
      });
    });
  });

  group('S1-HU10-02', () {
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
          'clients: the default client is locked, the others stay editable',
          (tester) async {
            await ClientRepository(db).save(name: 'Michael Brown');
            await pumpApp(tester, const ClientsPage());

            await expectDetail(tester, DefaultRecords.client, editable: false);
            await expectDetail(tester, 'Michael Brown', editable: true);
          },
        );
      },
    );
  });
}
