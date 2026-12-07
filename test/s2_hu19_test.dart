import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/application/audit_provider.dart';
import 'package:offline_first_bi/config/app_clock.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/data/db/audit_log.dart';
import 'package:offline_first_bi/data/db/sensitive_data_guard.dart';
import 'package:offline_first_bi/data/repositories/audit_repository.dart';
import 'package:offline_first_bi/data/repositories/auth_repository.dart';
import 'package:offline_first_bi/data/repositories/client_repository.dart';
import 'package:offline_first_bi/data/repositories/failed_login_attempts.dart';
import 'package:offline_first_bi/data/repositories/module_permission_repository.dart';
import 'package:offline_first_bi/data/repositories/supplier_repository.dart';
import 'package:offline_first_bi/data/repositories/user_repository.dart';
import 'package:offline_first_bi/models/access_control.dart';
import 'package:offline_first_bi/models/app_role.dart';
import 'helpers/user_management_helpers.dart';
import 'package:flutter/material.dart';
import 'package:offline_first_bi/main.dart' show appNavigatorKey;
import 'package:offline_first_bi/presentation/pages/audit_page.dart';

void main() {
  group('S2-HU19-01', () {
    late AppDatabase db;
    late AuthRepository auth;
    late UserRepository users;
    final now = DateTime(2027, 2, 10, 9, 30);

    setUp(() async {
      setAppClockForTesting(() => now);
      db = AppDatabase.guarded(NativeDatabase.memory());
      await addStandardUsers(db);
      final attempts = FailedLoginAttempts();
      final codes = FailedLoginAttempts();
      auth = AuthRepository(
        db,
        failedAttempts: attempts,
        failedCodeAttempts: codes,
      );
      users = UserRepository(
        db,
        failedAttempts: attempts,
        failedCodeAttempts: codes,
      );
    });

    tearDown(() async {
      setAppClockForTesting();
      await db.close();
    });

    Future<List<AuditLog>> logs() => db.sensitiveData.runAsSystem(
      () => (db.select(
        db.auditLogs,
      )..orderBy([(a) => OrderingTerm.asc(a.id)])).get(),
    );

    Future<void> loginAdmin() async {
      expect(await auth.login(adminName, adminPassword), isNotNull);
    }

    test(
      'client create, update and deactivation are recorded with values',
      () async {
        await loginAdmin();
        final clients = ClientRepository(db);
        final id = await clients.save(name: 'Megan Foster');
        await clients.save(
          id: id,
          name: 'Megan Foster',
          contactInfo: 'megan@example.com',
        );
        await clients.save(
          id: id,
          name: 'Megan Foster',
          contactInfo: 'megan@example.com',
          isActive: false,
        );
        final rows = (await logs())
            .where((l) => l.entityType == 'clients')
            .toList();
        expect(rows.map((r) => r.action), [
          AuditAction.create,
          AuditAction.update,
          AuditAction.deactivate,
        ]);
        expect(rows.every((r) => r.moduleName == AuditModule.clientes), isTrue);
        expect(rows.every((r) => r.recordId == id), isTrue);
        expect(rows.every((r) => r.userId == 1), isTrue);
        expect(rows.first.oldValue, isNull);
        expect(rows.first.newValue, contains('Megan Foster'));
        expect(rows[1].oldValue, contains('"contact_info":null'));
        expect(rows[1].newValue, contains('megan@example.com'));
        expect(rows[2].createdAt, now);
      },
    );

    test(
      'users, permissions and two-factor are recorded without secrets',
      () async {
        await loginAdmin();
        final id = await users.create(
          username: 'grace.walker',
          email: 'grace.walker@example.com',
          password: 'secret-pass-1',
          role: AppRole.empleado,
        );
        await users.update(
          id: id,
          username: 'grace.walker',
          email: 'grace@example.com',
          role: AppRole.empleado,
        );
        await users.resetPassword(id, 'secret-pass-2');
        final secret = await users.enableTwoFactor(id);
        await users.disableTwoFactor(id);
        await users.setBlocked(id, true);
        await users.setBlocked(id, false);
        await ModulePermissionRepository(db).savePermissions(id, {
          AppModule.clientes: const PermissionSet(read: true),
        });

        final rows = (await logs())
            .where(
              (l) => l.recordId == id && l.moduleName == AuditModule.usuarios,
            )
            .toList();
        expect(rows.map((r) => r.action), [
          AuditAction.create,
          AuditAction.create,
          AuditAction.update,
          AuditAction.passwordReset,
          AuditAction.twoFactorEnable,
          AuditAction.twoFactorDisable,
          AuditAction.block,
          AuditAction.unblock,
          AuditAction.permissionsUpdate,
        ]);
        final hash = (await (db.select(
          db.users,
        )..where((u) => u.id.equals(id))).getSingle()).passwordHash;
        for (final row in await logs()) {
          final text = '${row.oldValue} ${row.newValue}';
          expect(text, isNot(contains('password_hash')));
          expect(text, isNot(contains('mfa_secret')));
          expect(text, isNot(contains(hash)));
          expect(text, isNot(contains(secret)));
          expect(text, isNot(contains('secret-pass')));
        }
        expect(rows[1].entityType, 'module_permissions');
        expect(rows.every((r) => r.recordLabel == 'grace.walker'), isTrue);
        expect(rows[4].newValue, contains('"mfa_enabled":1'));
        expect(rows.last.oldValue, contains('"clientes":{"can_read":0'));
        expect(rows.last.newValue, contains('"clientes":{"can_read":1'));
        expect(rows.first.newValue, contains('"role":"empleado"'));
      },
    );

    test(
      'audit records cannot be read without a session, updated or deleted',
      () async {
        await loginAdmin();
        await ClientRepository(db).save(name: 'Megan Foster');
        await auth.logout();
        await expectLater(
          db.customSelect('SELECT * FROM audit_logs').get(),
          throwsA(isA<SensitiveDataLockedException>()),
        );
        await expectLater(
          db.customStatement("UPDATE audit_logs SET action = 'x'"),
          throwsA(anything),
        );
        await expectLater(
          db.customStatement("UPDATE audit_logs SET new_value = '{}'"),
          throwsA(anything),
        );
        await expectLater(
          db.customStatement('DELETE FROM audit_logs'),
          throwsA(anything),
        );
        await db.customStatement('UPDATE audit_logs SET sincronizado = 1');
        expect((await logs()).every((l) => l.sincronizado), isTrue);
      },
    );
  });

  group('S2-HU19-02', () {
    late AppDatabase db;
    late AuthRepository auth;
    final now = DateTime(2027, 2, 10, 9, 30);

    setUp(() async {
      setAppClockForTesting(() => now);
      db = AppDatabase.guarded(NativeDatabase.memory());
      await addStandardUsers(db);
      final attempts = FailedLoginAttempts();
      final codes = FailedLoginAttempts();
      auth = AuthRepository(
        db,
        failedAttempts: attempts,
        failedCodeAttempts: codes,
      );
    });

    tearDown(() async {
      setAppClockForTesting();
      await db.close();
    });

    Future<int> userId(String name) async => (await (db.select(
      db.users,
    )..where((u) => u.username.equals(name))).getSingle()).id;

    Future<void> loginAdmin() async {
      expect(await auth.login(adminName, adminPassword), isNotNull);
    }

    test('the audit query filters, orders newest first and pages', () async {
      await loginAdmin();
      for (final name in ['Megan Foster', 'Olivia Bennett', 'Grace Walker']) {
        await ClientRepository(db).save(name: name);
      }
      await SupplierRepository(db).save(name: 'Maple Street Supply');
      final repo = AuditRepository(db);
      final all = await repo.query(const AuditQuery(), limit: 50);
      expect(all.first.entity, 'suppliers');
      expect(all.first.username, adminName);
      final clients = await repo.query(
        const AuditQuery(module: AuditModule.clientes),
        limit: 50,
      );
      expect(clients, hasLength(3));
      expect(clients.first.after?['name'], 'Grace Walker');
      expect(
        await repo.query(
          const AuditQuery(action: AuditAction.login),
          limit: 50,
        ),
        hasLength(1),
      );
      expect(await repo.query(const AuditQuery(), limit: 2), hasLength(2));
      expect(
        await repo.query(
          AuditQuery(from: now.add(const Duration(days: 1))),
          limit: 50,
        ),
        isEmpty,
      );
      expect(
        await repo.query(
          AuditQuery(userId: await userId(ownerName)),
          limit: 50,
        ),
        isEmpty,
      );
    });
  });

  group('S2-HU19-02', () {
    late AppDatabase db;

    setUp(() async {
      db = newTestDatabase();
      await addStandardUsers(db);
    });

    tearDown(() => db.close());

    Finder entry(String title) => find.text(title);

    testWidgets('the administrador opens the audit list and a record detail', (
      tester,
    ) async {
      await pumpUserApp(tester, db);
      await loginAs(tester, adminName, adminPassword);
      await openSettingsPage(tester);
      expect(entry('Usuarios'), findsOneWidget);
      expect(entry(auditTitle), findsOneWidget);
      await tester.tap(entry(auditTitle));
      await tester.pumpAndSettle();
      final loginRow = find.textContaining('Inicio de sesión · ');
      expect(loginRow, findsOneWidget);
      await tester.tap(loginRow);
      await tester.pumpAndSettle();
      expect(find.text('Registro de auditoría'), findsOneWidget);
      await tester.tap(find.text('Ver valores completos'));
      await tester.pumpAndSettle();
      expect(find.text('Valores posteriores'), findsOneWidget);
      expect(find.text(adminName), findsWidgets);
      expect(find.text('Editar'), findsNothing);
      expect(find.text('Eliminar'), findsNothing);
      expect(find.text('Identificador'), findsNothing);
      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .where((t) => RegExp(r'#\d').hasMatch(t));
      expect(texts, isEmpty);
    });
  });

  group('S2-HU19-03', () {
    late AppDatabase db;
    late AuthRepository auth;
    final now = DateTime(2027, 2, 10, 9, 30);

    setUp(() async {
      setAppClockForTesting(() => now);
      db = AppDatabase.guarded(NativeDatabase.memory());
      await addStandardUsers(db);
      final attempts = FailedLoginAttempts();
      final codes = FailedLoginAttempts();
      auth = AuthRepository(
        db,
        failedAttempts: attempts,
        failedCodeAttempts: codes,
      );
    });

    tearDown(() async {
      setAppClockForTesting();
      await db.close();
    });

    Future<List<AuditLog>> logs() => db.sensitiveData.runAsSystem(
      () => (db.select(
        db.auditLogs,
      )..orderBy([(a) => OrderingTerm.asc(a.id)])).get(),
    );

    Future<void> loginAdmin() async {
      expect(await auth.login(adminName, adminPassword), isNotNull);
    }

    test(
      'an empleado is refused reading the audit at the database level',
      () async {
        await loginAdmin();
        await ClientRepository(db).save(name: 'Megan Foster');
        await auth.logout();
        for (final (name, password, allowed) in [
          (employeeName, employeePassword, false),
          (ownerName, ownerPassword, true),
          (adminName, adminPassword, true),
        ]) {
          expect(await auth.login(name, password), isNotNull, reason: name);
          final read = db.customSelect('SELECT * FROM audit_logs').get();
          if (allowed) {
            expect(await read, isNotEmpty, reason: name);
          } else {
            await expectLater(
              read,
              throwsA(isA<SensitiveDataLockedException>()),
              reason: name,
            );
            await expectLater(
              AuditRepository(db).query(const AuditQuery(), limit: 10),
              throwsA(isA<SensitiveDataLockedException>()),
            );
            expect(
              await ClientRepository(db).getAllIncludingInactive(),
              isNotEmpty,
            );
          }
          await auth.logout();
        }
        expect(
          (await logs()).where((l) => l.action == AuditAction.login),
          hasLength(4),
        );
      },
    );
  });

  group('S2-HU19-03', () {
    late AppDatabase db;

    setUp(() async {
      db = newTestDatabase();
      await addStandardUsers(db);
    });

    tearDown(() => db.close());

    Finder entry(String title) => find.text(title);

    testWidgets('an empleado has no entry and cannot open the audit page', (
      tester,
    ) async {
      await pumpUserApp(tester, db);
      await loginAs(tester, employeeName, employeePassword);
      await openSettingsPage(tester);
      expect(entry(auditTitle), findsNothing);
      appNavigatorKey.currentState!.push(
        MaterialPageRoute(builder: (_) => const AuditPage()),
      );
      await tester.pumpAndSettle();
      expect(find.text(auditRoleOnlyMessage), findsOneWidget);
      expect(find.textContaining('Inicio de sesión'), findsNothing);
    });
  });
}
