import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/application/auth_provider.dart';
import 'package:offline_first_bi/config/app_clock.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/data/db/sensitive_data_guard.dart';
import 'package:offline_first_bi/data/repositories/auth_repository.dart';
import 'package:offline_first_bi/data/repositories/failed_login_attempts.dart';
import 'package:offline_first_bi/data/repositories/user_repository.dart';
import 'package:offline_first_bi/data/services/totp.dart';
import 'helpers/user_management_helpers.dart';
import 'package:flutter/material.dart';
import 'package:offline_first_bi/presentation/pages/users_page.dart'
    show twoFactorActionTitle;
import 'package:offline_first_bi/presentation/dialogs/two_factor_setup_sheet.dart';
import 'package:offline_first_bi/presentation/pages/login_page.dart';

DateTime _at(int seconds) =>
    DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);

void main() {
  group('S2-HU18-01', () {
    group('login with two-factor', () {
      late AppDatabase db;
      late FailedLoginAttempts passwords;
      late FailedLoginAttempts codes;
      late UserRepository users;
      final now = _at(1800000000);

      setUp(() async {
        setAppClockForTesting(() => now);
        db = AppDatabase.guarded(NativeDatabase.memory());
        await addStandardUsers(db);
        passwords = FailedLoginAttempts();
        codes = FailedLoginAttempts();
        users = SystemUserRepository(
          db,
          failedAttempts: passwords,
          failedCodeAttempts: codes,
        );
      });

      tearDown(() async {
        setAppClockForTesting();
        await db.close();
      });

      Future<User> row(String username) => (db.select(
        db.users,
      )..where((u) => u.username.equals(username))).getSingle();

      Future<String> enable(String username) async =>
          users.enableTwoFactor((await row(username)).id);

      test(
        'enabling stores a new secret, disabling clears it, re-enabling makes a new one',
        () async {
          final first = await enable(employeeName);
          var user = await row(employeeName);
          expect(user.mfaEnabled, isTrue);
          expect(user.mfaSecret, first);
          await users.disableTwoFactor(user.id);
          user = await row(employeeName);
          expect(user.mfaEnabled, isFalse);
          expect(user.mfaSecret, isNull);
          final second = await enable(employeeName);
          expect(second, isNot(first));
        },
      );
    });
  });

  group('S2-HU18-01', () {
    late AppDatabase db;
    final now = DateTime.utc(2027, 1, 15, 10, 0, 0);

    setUp(() async {
      setAppClockForTesting(() => now);
      db = newTestDatabase();
      await addStandardUsers(db);
    });

    tearDown(() async {
      setAppClockForTesting();
      await db.close();
    });

    Future<String?> secretOf(String username) async => (await (db.select(
      db.users,
    )..where((u) => u.username.equals(username))).getSingle()).mfaSecret;

    Finder codeField() => find.byKey(const ValueKey('two_factor_code_field'));

    testWidgets(
      'the administrador turns it on in Usuarios and the employee needs a code',
      (tester) async {
        await pumpUserApp(tester, db);
        await loginAs(tester, adminName, adminPassword);
        await openUsersPage(tester);
        await tapUserRow(tester, employeeName);
        expect(find.text('Desactivada'), findsOneWidget);
        await tapSheetButton(tester, twoFactorActionTitle);
        await confirmDialog(tester, 'Activar');

        expect(find.text(twoFactorSetupTitle), findsOneWidget);
        expect(find.text('Basada en el tiempo'), findsOneWidget);
        final secret = await secretOf(employeeName);
        expect(secret, isNotNull);
        expect(find.text(formatSetupKey(secret!)), findsOneWidget);
        await tapSheetButton(tester, 'Listo');

        await tapUserRow(tester, employeeName);
        expect(find.text('Activada'), findsOneWidget);
        expect(
          find.descendant(
            of: sheetAction(twoFactorActionTitle),
            matching: find.text('Activada'),
          ),
          findsOneWidget,
        );
        await tapSheetButton(tester, 'Cerrar');
        await tester.tap(find.text('Atrás').last);
        await tester.pumpAndSettle();
        await logoutFromSettings(tester);

        await loginAs(tester, employeeName, employeePassword);
        expect(find.text(twoFactorTitle), findsOneWidget);
        expect(codeField(), findsOneWidget);

        final right = totpCodeAt(secret, now);
        final wrong = right == '000000' ? '111111' : '000000';
        await tester.enterText(codeField(), wrong);
        await tester.tap(find.widgetWithText(ElevatedButton, 'Verificar'));
        await tester.pumpAndSettle();
        expect(find.text(wrongCodeMessage), findsOneWidget);
        expect(find.text(twoFactorTitle), findsOneWidget);

        await tester.enterText(codeField(), right);
        await tester.tap(find.widgetWithText(ElevatedButton, 'Verificar'));
        await tester.pumpAndSettle();
        expect(find.text('Hola, $employeeName'), findsOneWidget);
      },
    );
  });

  group('S2-HU18-02', () {
    group('login with two-factor', () {
      late AppDatabase db;
      late FailedLoginAttempts passwords;
      late FailedLoginAttempts codes;
      late AuthRepository auth;
      late UserRepository users;
      final now = _at(1800000000);

      setUp(() async {
        setAppClockForTesting(() => now);
        db = AppDatabase.guarded(NativeDatabase.memory());
        await addStandardUsers(db);
        passwords = FailedLoginAttempts();
        codes = FailedLoginAttempts();
        auth = AuthRepository(
          db,
          failedAttempts: passwords,
          failedCodeAttempts: codes,
        );
        users = SystemUserRepository(
          db,
          failedAttempts: passwords,
          failedCodeAttempts: codes,
        );
      });

      tearDown(() async {
        setAppClockForTesting();
        await db.close();
      });

      Future<User> row(String username) => (db.select(
        db.users,
      )..where((u) => u.username.equals(username))).getSingle();

      Future<String> enable(String username) async =>
          users.enableTwoFactor((await row(username)).id);

      Future<bool> sensitiveReadable() async {
        try {
          await db.customSelect('SELECT * FROM clients').get();
          return true;
        } on SensitiveDataLockedException {
          return false;
        }
      }

      test(
        'correct credentials ask for the code and open no session',
        () async {
          await enable(employeeName);
          expect(await auth.login(employeeName, employeePassword), isNull);
          final challenge = auth.takeTwoFactorChallenge(employeeName);
          expect(challenge?.username, employeeName);
          expect(await auth.getSesionActual(), isNull);
          expect(await sensitiveReadable(), isFalse);
        },
      );

      test('the code step signs in through the notifier', () async {
        final secret = await enable(employeeName);
        final notifier = AuthNotifier(auth);
        await notifier.login(employeeName, employeePassword);
        await notifier.verifyCode(totpCodeAt(secret, now));
        expect(notifier.state.user?.username, employeeName);
        expect(notifier.state.twoFactor, isNull);
      });
    });
  });

  group('S2-HU18-03', () {
    group('login with two-factor', () {
      late AppDatabase db;
      late FailedLoginAttempts passwords;
      late FailedLoginAttempts codes;
      late AuthRepository auth;
      late UserRepository users;
      final now = _at(1800000000);

      setUp(() async {
        setAppClockForTesting(() => now);
        db = AppDatabase.guarded(NativeDatabase.memory());
        await addStandardUsers(db);
        passwords = FailedLoginAttempts();
        codes = FailedLoginAttempts();
        auth = AuthRepository(
          db,
          failedAttempts: passwords,
          failedCodeAttempts: codes,
        );
        users = SystemUserRepository(
          db,
          failedAttempts: passwords,
          failedCodeAttempts: codes,
        );
      });

      tearDown(() async {
        setAppClockForTesting();
        await db.close();
      });

      Future<User> row(String username) => (db.select(
        db.users,
      )..where((u) => u.username.equals(username))).getSingle();

      Future<String> enable(String username) async =>
          users.enableTwoFactor((await row(username)).id);

      Future<bool> sensitiveReadable() async {
        try {
          await db.customSelect('SELECT * FROM clients').get();
          return true;
        } on SensitiveDataLockedException {
          return false;
        }
      }

      String wrongCode(String secret) {
        final right = {
          for (var d = -1; d <= 1; d++)
            totpCodeForStep(secret, totpStepAt(now) + d),
        };
        for (var i = 0; i < 1000000; i++) {
          final candidate = i.toString().padLeft(6, '0');
          if (!right.contains(candidate)) return candidate;
        }
        throw StateError('no wrong code');
      }

      test('a wrong code gives no session; the right code signs in', () async {
        final secret = await enable(employeeName);
        await auth.login(employeeName, employeePassword);
        final challenge = auth.takeTwoFactorChallenge(employeeName)!;
        expect(
          await auth.verifyCode(challenge.userId, wrongCode(secret)),
          isNull,
        );
        expect(await auth.getSesionActual(), isNull);
        expect(await sensitiveReadable(), isFalse);
        final user = await auth.verifyCode(
          challenge.userId,
          totpCodeAt(secret, now),
        );
        expect(user?.username, employeeName);
        expect((await auth.getSesionActual())?.username, employeeName);
        expect(await sensitiveReadable(), isTrue);
      });
    });
  });

  group('S2-HU18-04', () {
    group('login with two-factor', () {
      late AppDatabase db;
      late FailedLoginAttempts passwords;
      late FailedLoginAttempts codes;
      late AuthRepository auth;
      late UserRepository users;
      final now = _at(1800000000);

      setUp(() async {
        setAppClockForTesting(() => now);
        db = AppDatabase.guarded(NativeDatabase.memory());
        await addStandardUsers(db);
        passwords = FailedLoginAttempts();
        codes = FailedLoginAttempts();
        auth = AuthRepository(
          db,
          failedAttempts: passwords,
          failedCodeAttempts: codes,
        );
        users = SystemUserRepository(
          db,
          failedAttempts: passwords,
          failedCodeAttempts: codes,
        );
      });

      tearDown(() async {
        setAppClockForTesting();
        await db.close();
      });

      Future<User> row(String username) => (db.select(
        db.users,
      )..where((u) => u.username.equals(username))).getSingle();

      Future<String> enable(String username) async =>
          users.enableTwoFactor((await row(username)).id);

      String wrongCode(String secret) {
        final right = {
          for (var d = -1; d <= 1; d++)
            totpCodeForStep(secret, totpStepAt(now) + d),
        };
        for (var i = 0; i < 1000000; i++) {
          final candidate = i.toString().padLeft(6, '0');
          if (!right.contains(candidate)) return candidate;
        }
        throw StateError('no wrong code');
      }

      test(
        '5 consecutive wrong codes block propietario and empleado',
        () async {
          for (final (name, password) in [
            (employeeName, employeePassword),
            (ownerName, ownerPassword),
          ]) {
            final secret = await enable(name);
            await auth.login(name, password);
            final id = auth.takeTwoFactorChallenge(name)!.userId;
            for (var i = 0; i < 4; i++) {
              await auth.verifyCode(id, wrongCode(secret));
            }
            expect((await row(name)).isActive, isTrue, reason: name);
            expect(auth.takeJustLocked(name), isFalse);
            await auth.verifyCode(id, wrongCode(secret));
            expect((await row(name)).isActive, isFalse, reason: name);
            expect(auth.takeJustLocked(name), isTrue);
            expect(await auth.login(name, password), isNull);
            expect(auth.takeTwoFactorChallenge(name), isNull);
            expect(
              await auth.verifyCode(id, totpCodeAt(secret, now)),
              isNull,
              reason: 'a blocked account stays blocked',
            );
          }
        },
      );
    });
  });

  group('S2-HU18-05', () {
    group('login with two-factor', () {
      late AppDatabase db;
      late FailedLoginAttempts passwords;
      late FailedLoginAttempts codes;
      late AuthRepository auth;
      late UserRepository users;
      final now = _at(1800000000);

      setUp(() async {
        setAppClockForTesting(() => now);
        db = AppDatabase.guarded(NativeDatabase.memory());
        await addStandardUsers(db);
        passwords = FailedLoginAttempts();
        codes = FailedLoginAttempts();
        auth = AuthRepository(
          db,
          failedAttempts: passwords,
          failedCodeAttempts: codes,
        );
        users = SystemUserRepository(
          db,
          failedAttempts: passwords,
          failedCodeAttempts: codes,
        );
      });

      tearDown(() async {
        setAppClockForTesting();
        await db.close();
      });

      Future<User> row(String username) => (db.select(
        db.users,
      )..where((u) => u.username.equals(username))).getSingle();

      Future<String> enable(String username) async =>
          users.enableTwoFactor((await row(username)).id);

      test('after disabling, the user logs in with credentials only', () async {
        await enable(employeeName);
        await users.disableTwoFactor((await row(employeeName)).id);
        final user = await auth.login(employeeName, employeePassword);
        expect(user?.username, employeeName);
        expect(auth.takeTwoFactorChallenge(employeeName), isNull);
      });
    });
  });
}
