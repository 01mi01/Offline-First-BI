import 'dart:io';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/application/auth_provider.dart';
import 'package:offline_first_bi/application/database_provider.dart';
import 'package:offline_first_bi/application/theme_provider.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/data/repositories/theme_choice_store.dart';
import 'package:offline_first_bi/data/repositories/theme_preference_repository.dart';
import 'helpers/access_helpers.dart';
import 'helpers/user_management_helpers.dart';

void main() {
  group('S2-HU4-01', () {
    late AppDatabase db;
    late Directory folder;
    late ProviderContainer container;

    Future<ProviderContainer> newContainer() async {
      final store = ThemeChoiceStore(directory: () async => folder);
      await store.load();
      final c = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          themeChoiceStoreProvider.overrideWithValue(store),
        ],
      );
      c.listen(themeModeProvider, (_, _) {});
      return c;
    }

    setUp(() async {
      db = newTestDatabase();
      await addStandardUsers(db);
      folder = await Directory.systemTemp.createTemp('theme_choices');
      container = await newContainer();
    });

    tearDown(() async {
      container.dispose();
      await db.close();
      await folder.delete(recursive: true);
    });

    ThemeMode mode([ProviderContainer? c]) =>
        (c ?? container).read(themeModeProvider);

    Future<void> setDark(bool dark) =>
        container.read(themeModeProvider.notifier).setDarkMode(dark);

    Future<bool> storedDark(String username) async =>
        ThemePreferenceRepository(db).isDarkMode(await userIdOf(db, username));

    test('switching applies at once and is saved for that user', () async {
      await signInContainer(container, adminName, adminPassword);
      final saving = setDark(true);
      expect(mode(), ThemeMode.dark, reason: 'before the save finishes');
      await saving;
      expect(await storedDark(adminName), isTrue);
      await setDark(false);
      expect(mode(), ThemeMode.light);
      expect(await storedDark(adminName), isFalse);
    });

    test('the choice is kept after a restart and a new login', () async {
      await signInContainer(container, employeeName, employeePassword);
      await setDark(true);
      await container.read(authProvider.notifier).logout();
      final restarted = await newContainer();
      addTearDown(restarted.dispose);
      await signInContainer(restarted, employeeName, employeePassword);
      expect(mode(restarted), ThemeMode.dark);
    });
  });

  group('S2-HU4-02', () {
    late AppDatabase db;
    late Directory folder;
    late ProviderContainer container;

    Future<ProviderContainer> newContainer() async {
      final store = ThemeChoiceStore(directory: () async => folder);
      await store.load();
      final c = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          themeChoiceStoreProvider.overrideWithValue(store),
        ],
      );
      c.listen(themeModeProvider, (_, _) {});
      return c;
    }

    setUp(() async {
      db = newTestDatabase();
      await addStandardUsers(db);
      folder = await Directory.systemTemp.createTemp('theme_choices');
      container = await newContainer();
    });

    tearDown(() async {
      container.dispose();
      await db.close();
      await folder.delete(recursive: true);
    });

    ThemeMode mode([ProviderContainer? c]) =>
        (c ?? container).read(themeModeProvider);

    Future<void> setDark(bool dark) =>
        container.read(themeModeProvider.notifier).setDarkMode(dark);

    Future<bool> storedDark(String username) async =>
        ThemePreferenceRepository(db).isDarkMode(await userIdOf(db, username));

    test(
      'without a signed-in user the app follows the phone and nothing is saved',
      () async {
        await signInContainer(container, 'nobody', 'nothing');
        expect(mode(), ThemeMode.system);
        await setDark(true);
        expect(mode(), ThemeMode.system);
        for (final name in [adminName, ownerName, employeeName]) {
          expect(await storedDark(name), isFalse);
        }
      },
    );

    test(
      'logout returns to the phone theme and the next login restores the choice',
      () async {
        await signInContainer(container, adminName, adminPassword);
        await setDark(true);
        await container.read(authProvider.notifier).logout();
        expect(mode(), ThemeMode.system);
        await signInContainer(container, adminName, adminPassword);
        expect(mode(), ThemeMode.dark);
      },
    );
  });
}
