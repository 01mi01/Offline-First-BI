import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/application/auth_provider.dart';
import 'package:offline_first_bi/application/database_provider.dart';
import 'package:offline_first_bi/application/user_provider.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/models/app_role.dart';
import 'package:offline_first_bi/models/user_model.dart';
import 'helpers/user_management_helpers.dart';
import 'package:flutter/material.dart';
import 'package:offline_first_bi/data/repositories/auth_repository.dart';
import 'package:offline_first_bi/data/repositories/user_repository.dart';
import 'package:offline_first_bi/presentation/pages/users_page.dart';
import 'helpers/form_finders.dart';

class UserRepositoryProbe {
  final AppDatabase db;

  UserRepositoryProbe(this.db);

  Future<int> count() async => (await db.select(db.users).get()).length;
}

class UserModelView {
  final String email;
  final AppRole role;
  final bool blocked;

  UserModelView(this.email, this.role, this.blocked);
}

void main() {
  group('S2-HU2-01', () {
    late AppDatabase db;
    late ProviderContainer container;

    setUp(() async {
      db = newTestDatabase();
      await addStandardUsers(db);
      container = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    Future<void> waitForAuth() async {
      while (container.read(authProvider).isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    Future<void> signIn(String username, String password) async {
      await waitForAuth();
      await container.read(authProvider.notifier).login(username, password);
    }

    Future<UserManagementNotifier> managerFor(
      String username,
      String password,
    ) async {
      await signIn(username, password);
      container.listen(userManagementProvider, (_, _) {});
      final notifier = container.read(userManagementProvider.notifier);
      await notifier.load();
      return notifier;
    }

    UserModel userNamed(String username) => container
        .read(userManagementProvider)
        .users
        .firstWhere((u) => u.username == username);

    group('administrador', () {
      test('creates users with any of the three roles', () async {
        final notifier = await managerFor(adminName, adminPassword);
        for (final (name, role) in [
          ('emily.johnson', AppRole.empleado),
          ('david.brown', AppRole.propietario),
          ('sarah.davis', AppRole.administrador),
        ]) {
          expect(
            await notifier.create(
              username: name,
              email: '$name@example.com',
              password: 'secret1',
              role: role,
            ),
            isNull,
          );
          expect(userNamed(name).appRole, role);
        }
      });
    });
  });

  group('S2-HU2-01', () {
    late AppDatabase db;

    setUp(() async {
      db = newTestDatabase();
      await addStandardUsers(db);
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> asAdminOnUsers(WidgetTester tester) async {
      await pumpUserApp(tester, db);
      await loginAs(tester, adminName, adminPassword);
      await openUsersPage(tester);
      expect(find.byType(UsersPage), findsOneWidget);
    }

    Future<void> openCreateForm(WidgetTester tester) async {
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('Nuevo usuario'), findsOneWidget);
    }

    Future<void> fillAndCreate(
      WidgetTester tester, {
      required String username,
      required String email,
      required String password,
      required String role,
    }) async {
      await tester.enterText(fieldLabeled('Nombre de usuario'), username);
      await tester.enterText(fieldLabeled('Correo'), email);
      await pickRole(tester, role);
      await tester.enterText(fieldLabeled('Contraseña'), password);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Crear'));
      await tester.pumpAndSettle();
    }

    Future<UserModelView> stored(String username) async {
      final user = (await UserRepository(
        db,
      ).getAll()).firstWhere((u) => u.username == username);
      return UserModelView(user.email, user.appRole, user.isBlocked);
    }

    group('create user form', () {
      for (final (name, role, label) in [
        ('emily.johnson', AppRole.empleado, 'Empleado'),
        ('david.brown', AppRole.propietario, 'Propietario'),
        ('sarah.davis', AppRole.administrador, 'Administrador'),
      ]) {
        testWidgets('creates a $label and shows it in the list', (
          tester,
        ) async {
          await asAdminOnUsers(tester);
          await openCreateForm(tester);
          await fillAndCreate(
            tester,
            username: name,
            email: '$name@example.com',
            password: 'secret1',
            role: label,
          );
          expect(find.text('Nuevo usuario'), findsNothing);
          expect(find.text(name), findsOneWidget);
          expect(find.text(label), findsNWidgets(2));
          final user = await stored(name);
          expect(user.role, role);
          expect(await AuthRepository(db).login(name, 'secret1'), isNotNull);
        });
      }
    });
  });

  group('S2-HU2-02', () {
    late AppDatabase db;

    setUp(() async {
      db = newTestDatabase();
      await addStandardUsers(db);
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> asAdminOnUsers(WidgetTester tester) async {
      await pumpUserApp(tester, db);
      await loginAs(tester, adminName, adminPassword);
      await openUsersPage(tester);
      expect(find.byType(UsersPage), findsOneWidget);
    }

    Future<void> openCreateForm(WidgetTester tester) async {
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('Nuevo usuario'), findsOneWidget);
    }

    group('create user form', () {
      testWidgets('a repeated username or email is rejected', (tester) async {
        await asAdminOnUsers(tester);
        await openCreateForm(tester);
        await tester.enterText(fieldLabeled('Nombre de usuario'), 'John.Smith');
        await tester.enterText(
          fieldLabeled('Correo'),
          '$ownerName@example.com',
        );
        await tester.enterText(fieldLabeled('Contraseña'), 'secret1');
        await pickRole(tester, 'Empleado');
        await tester.tap(find.widgetWithText(ElevatedButton, 'Crear'));
        await tester.pumpAndSettle();
        expect(
          find.text('Ya existe un usuario con ese nombre'),
          findsOneWidget,
        );
        expect(
          find.text('Ya existe un usuario con ese correo'),
          findsOneWidget,
        );
        expect(await UserRepository(db).getAll(), hasLength(3));
      });
    });
  });

  group('S2-HU2-02', () {
    late AppDatabase db;
    late UserRepository users;

    setUp(() {
      db = newTestDatabase();
      users = SystemUserRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    group('create', () {
      test('rejects a repeated username or email, ignoring case', () async {
        await addTestUser(db, employeeName, employeePassword, AppRole.empleado);
        expect(
          () => users.create(
            username: 'John.Smith',
            email: 'other@example.com',
            password: employeePassword,
            role: AppRole.empleado,
          ),
          throwsA(
            isA<UserManagementException>().having(
              (e) => e.message,
              'message',
              duplicateUsernameMessage,
            ),
          ),
        );
        expect(
          () => users.create(
            username: 'emily.johnson',
            email: 'JOHN.SMITH@example.com',
            password: employeePassword,
            role: AppRole.empleado,
          ),
          throwsA(
            isA<UserManagementException>().having(
              (e) => e.message,
              'message',
              duplicateEmailMessage,
            ),
          ),
        );
        expect(await users.getAll(), hasLength(1));
      });
    });
  });

  group('S2-HU2-03', () {
    late AppDatabase db;

    setUp(() async {
      db = newTestDatabase();
      await addStandardUsers(db);
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> asAdminOnUsers(WidgetTester tester) async {
      await pumpUserApp(tester, db);
      await loginAs(tester, adminName, adminPassword);
      await openUsersPage(tester);
      expect(find.byType(UsersPage), findsOneWidget);
    }

    Future<UserModelView> stored(String username) async {
      final user = (await UserRepository(
        db,
      ).getAll()).firstWhere((u) => u.username == username);
      return UserModelView(user.email, user.appRole, user.isBlocked);
    }

    group('block and unblock', () {
      testWidgets('blocking asks for confirmation and marks the user', (
        tester,
      ) async {
        await asAdminOnUsers(tester);
        await tapUserRow(tester, employeeName);
        await tapSheetButton(tester, 'Bloquear');
        expect(find.text('¿Bloquear el usuario?'), findsOneWidget);
        await confirmDialog(tester, 'Bloquear');
        expect(sheetAction('Desbloquear'), findsOneWidget);
        expect((await stored(employeeName)).blocked, isTrue);

        await tapSheetButton(tester, 'Cerrar');
        expect(find.text('Bloqueado'), findsOneWidget);

        await tapUserRow(tester, employeeName);
        await tapSheetButton(tester, 'Desbloquear');
        await confirmDialog(tester, 'Desbloquear');
        expect((await stored(employeeName)).blocked, isFalse);
        await tapSheetButton(tester, 'Cerrar');
        expect(find.text('Bloqueado'), findsNothing);
      });
    });
  });

  group('S2-HU2-03', () {
    late AppDatabase db;
    late UserRepository users;
    late AuthRepository auth;

    setUp(() {
      db = newTestDatabase();
      users = SystemUserRepository(db);
      auth = AuthRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    group('block and unblock', () {
      test('a blocked user cannot log in until unblocked', () async {
        final id = await addTestUser(
          db,
          employeeName,
          employeePassword,
          AppRole.empleado,
        );
        await users.setBlocked(id, true);
        expect((await users.getById(id))!.isBlocked, isTrue);
        expect(await auth.login(employeeName, employeePassword), isNull);
        expect(await auth.isBlocked(employeeName, employeePassword), isTrue);

        await users.setBlocked(id, false);
        expect((await users.getById(id))!.isBlocked, isFalse);
        expect(await auth.isBlocked(employeeName, employeePassword), isFalse);
        expect(await auth.login(employeeName, employeePassword), isNotNull);
      });
    });
  });

  group('S2-HU2-04', () {
    late AppDatabase db;
    late ProviderContainer container;

    setUp(() async {
      db = newTestDatabase();
      await addStandardUsers(db);
      container = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    Future<void> waitForAuth() async {
      while (container.read(authProvider).isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    Future<void> signIn(String username, String password) async {
      await waitForAuth();
      await container.read(authProvider.notifier).login(username, password);
    }

    Future<UserManagementNotifier> managerFor(
      String username,
      String password,
    ) async {
      await signIn(username, password);
      container.listen(userManagementProvider, (_, _) {});
      final notifier = container.read(userManagementProvider.notifier);
      await notifier.load();
      return notifier;
    }

    UserModel userNamed(String username) => container
        .read(userManagementProvider)
        .users
        .firstWhere((u) => u.username == username);

    group('administrador', () {
      test('cannot block their own user or change their own role', () async {
        final notifier = await managerFor(adminName, adminPassword);
        final self = userNamed(adminName);
        expect(await notifier.setBlocked(self.id, true), selfBlockMessage);
        expect(userNamed(adminName).isBlocked, isFalse);
        expect(
          await notifier.update(
            id: self.id,
            username: adminName,
            email: self.email,
            role: AppRole.empleado,
          ),
          selfRoleMessage,
        );
        expect(userNamed(adminName).appRole, AppRole.administrador);
      });
    });
  });

  group('S2-HU2-04', () {
    late AppDatabase db;

    setUp(() async {
      db = newTestDatabase();
      await addStandardUsers(db);
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> asAdminOnUsers(WidgetTester tester) async {
      await pumpUserApp(tester, db);
      await loginAs(tester, adminName, adminPassword);
      await openUsersPage(tester);
      expect(find.byType(UsersPage), findsOneWidget);
    }

    group('edit user', () {
      testWidgets('the administrador cannot change their own role', (
        tester,
      ) async {
        await asAdminOnUsers(tester);
        await tapUserRow(tester, adminName);
        expect(find.text('Usuario con la sesión actual'), findsOneWidget);
        expect(sheetAction('Bloquear'), findsNothing);
        await tapSheetButton(tester, 'Editar');
        expect(find.text(selfRoleMessage), findsOneWidget);
        final menu = tester.widget<PopupMenuButton<int>>(
          find.byWidgetPredicate(
            (w) => w is PopupMenuButton<int> && w.tooltip == 'Rol',
          ),
        );
        expect(menu.enabled, isFalse);
      });
    });
  });

  group('S2-HU2-05', () {
    late AppDatabase db;

    setUp(() async {
      db = newTestDatabase();
      await addStandardUsers(db);
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> asAdminOnUsers(WidgetTester tester) async {
      await pumpUserApp(tester, db);
      await loginAs(tester, adminName, adminPassword);
      await openUsersPage(tester);
      expect(find.byType(UsersPage), findsOneWidget);
    }

    group('reset password', () {
      testWidgets('validates and then sets the new password', (tester) async {
        await asAdminOnUsers(tester);
        await tapUserRow(tester, ownerName);
        await tapSheetButton(tester, 'Restablecer contraseña');
        expect(find.text('Nueva contraseña para $ownerName'), findsOneWidget);

        await tester.tap(find.widgetWithText(ElevatedButton, 'Guardar'));
        await tester.pumpAndSettle();
        expect(find.text('Campo requerido'), findsOneWidget);

        final field = find.byType(TextFormField).last;
        await tester.enterText(field, '12');
        await tester.tap(find.widgetWithText(ElevatedButton, 'Guardar'));
        await tester.pumpAndSettle();
        expect(fieldError('Mínimo 6 caracteres'), findsOneWidget);

        await tester.enterText(field, 'brandnew1');
        await tester.tap(find.widgetWithText(ElevatedButton, 'Guardar'));
        await tester.pumpAndSettle();
        expect(find.text('Restablecer contraseña'), findsNothing);
        expect(
          find.text('Contraseña de $ownerName restablecida'),
          findsOneWidget,
        );

        final auth = AuthRepository(db);
        expect(await auth.login(ownerName, ownerPassword), isNull);
        expect(await auth.login(ownerName, 'brandnew1'), isNotNull);
      });
    });
  });

  group('S2-HU2-05', () {
    late AppDatabase db;
    late UserRepository users;
    late AuthRepository auth;

    setUp(() {
      db = newTestDatabase();
      users = SystemUserRepository(db);
      auth = AuthRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    group('reset password', () {
      test('the old password stops working and the new one works', () async {
        final id = await addTestUser(
          db,
          employeeName,
          employeePassword,
          AppRole.empleado,
        );
        await users.resetPassword(id, 'newpass99');
        expect(await auth.login(employeeName, employeePassword), isNull);
        expect(await auth.login(employeeName, 'newpass99'), isNotNull);
      });
    });
  });
}
