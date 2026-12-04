import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/data/repositories/auth_repository.dart';
import 'package:offline_first_bi/data/repositories/failed_login_attempts.dart';
import 'package:offline_first_bi/data/repositories/user_repository.dart';
import 'helpers/user_management_helpers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:offline_first_bi/application/auth_provider.dart';
import 'package:offline_first_bi/application/database_provider.dart';

void main() {
  group('S2-HU1-01', () {
    late AppDatabase db;
    late FailedLoginAttempts attempts;
    late AuthRepository auth;

    setUp(() async {
      db = newTestDatabase();
      await addStandardUsers(db);
      attempts = FailedLoginAttempts();
      auth = AuthRepository(db, failedAttempts: attempts);
    });

    tearDown(() async {
      await db.close();
    });

    Future<bool> isActive(String username) async => (await (db.select(
      db.users,
    )..where((u) => u.username.equals(username))).getSingle()).isActive;

    Future<void> failTimes(String username, int times) async {
      for (var i = 0; i < times; i++) {
        expect(await auth.login(username, 'wrong-password'), isNull);
      }
    }

    group('lockout', () {
      for (final (name, password) in [
        (employeeName, employeePassword),
        (ownerName, ownerPassword),
      ]) {
        test('$name is blocked on the 5th failed attempt', () async {
          await failTimes(name, maxFailedLoginAttempts - 1);
          expect(await isActive(name), isTrue);
          expect(auth.takeJustLocked(name), isFalse);
          expect(attempts.countFor(name), maxFailedLoginAttempts - 1);

          await failTimes(name, 1);
          expect(await isActive(name), isFalse);
          expect(auth.takeJustLocked(name), isTrue);
          expect(auth.takeJustLocked(name), isFalse);
        });

        test(
          '$name stays rejected with the correct password once blocked',
          () async {
            await failTimes(name, maxFailedLoginAttempts);
            expect(await auth.login(name, password), isNull);
            expect(await auth.isBlocked(name, password), isTrue);
            expect(await auth.getSesionActual(), isNull);
          },
        );
      }
    });
  });

  group('S2-HU1-01', () {
    late AppDatabase db;
    late ProviderContainer container;

    setUp(() async {
      db = newTestDatabase();
      await addStandardUsers(db);
      container = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      while (container.read(authProvider).isLoading) {
        await Future<void>.delayed(Duration.zero);
      }
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    AuthNotifier auth() => container.read(authProvider.notifier);
    AuthState state() => container.read(authProvider);

    test(
      'the attempt that reaches the limit shows the blocked message',
      () async {
        for (var i = 0; i < maxFailedLoginAttempts; i++) {
          await auth().login(ownerName, 'wrong-password');
        }
        expect(state().error, blockedUserMessage);
        await auth().login(ownerName, ownerPassword);
        expect(state().user, isNull);
        expect(state().error, blockedUserMessage);
      },
    );
  });

  group('S2-HU1-02', () {
    late AppDatabase db;
    late FailedLoginAttempts attempts;
    late AuthRepository auth;
    late UserRepository users;

    setUp(() async {
      db = newTestDatabase();
      await addStandardUsers(db);
      attempts = FailedLoginAttempts();
      auth = AuthRepository(db, failedAttempts: attempts);
      users = SystemUserRepository(db, failedAttempts: attempts);
    });

    tearDown(() async {
      await db.close();
    });

    Future<bool> isActive(String username) async => (await (db.select(
      db.users,
    )..where((u) => u.username.equals(username))).getSingle()).isActive;

    Future<void> failTimes(String username, int times) async {
      for (var i = 0; i < times; i++) {
        expect(await auth.login(username, 'wrong-password'), isNull);
      }
    }

    group('lockout', () {
      test('unblocking resets the count and the user can log in', () async {
        await failTimes(employeeName, maxFailedLoginAttempts);
        final id = (await users.getAll())
            .firstWhere((u) => u.username == employeeName)
            .id;
        await users.setBlocked(id, false);
        expect(attempts.countFor(employeeName), 0);

        await failTimes(employeeName, 1);
        expect(await isActive(employeeName), isTrue);
        expect(await auth.login(employeeName, employeePassword), isNotNull);
      });
    });
  });
}
