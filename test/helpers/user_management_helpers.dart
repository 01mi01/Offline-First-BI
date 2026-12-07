import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/application/database_provider.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/data/repositories/module_permission_repository.dart';
import 'package:offline_first_bi/data/repositories/user_repository.dart';
import 'package:offline_first_bi/main.dart';
import 'package:offline_first_bi/models/access_control.dart';
import 'package:offline_first_bi/models/app_role.dart';
import 'package:offline_first_bi/presentation/dialogs/permissions_dialog.dart';

const String adminName = 'james.miller';
const String adminPassword = 'admin123';
const String ownerName = 'mary.wilson';
const String ownerPassword = 'owner123';
const String employeeName = 'john.smith';
const String employeePassword = 'employee123';

AppDatabase newTestDatabase() => AppDatabase.forTesting(NativeDatabase.memory());

Future<int> addTestUser(
  AppDatabase db,
  String username,
  String password,
  AppRole role, {
  String? email,
}) => db.sensitiveData.runAsSystem(
  () => UserRepository(db).create(
    username: username,
    email: email ?? '$username@example.com',
    password: password,
    role: role,
  ),
);

Future<void> addStandardUsers(AppDatabase db) async {
  await addTestUser(db, adminName, adminPassword, AppRole.administrador);
  await addTestUser(db, ownerName, ownerPassword, AppRole.propietario);
  final employee = await addTestUser(
    db,
    employeeName,
    employeePassword,
    AppRole.empleado,
  );
  await db.sensitiveData.runAsSystem(
    () => ModulePermissionRepository(db).savePermissions(employee, {
      for (final module in AppModule.configurable) module: PermissionSet.full,
    }),
  );
}

Future<void> pumpUserApp(
  WidgetTester tester,
  AppDatabase db, {
  List<Override> overrides = const [],
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db), ...overrides],
      child: const MyApp(),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

Future<void> loginAs(
  WidgetTester tester,
  String username,
  String password,
) async {
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Nombre de usuario'),
    username,
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Contraseña'),
    password,
  );
  await tester.tap(find.widgetWithText(ElevatedButton, 'Iniciar sesión'));
  await tester.pumpAndSettle();
}

Future<void> openSettingsPage(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Ajustes').first);
  await tester.pumpAndSettle();
}

Future<void> openUsersPage(WidgetTester tester) async {
  await openSettingsPage(tester);
  await tester.tap(find.text('Usuarios'));
  await tester.pumpAndSettle();
}

Future<void> logoutFromSettings(WidgetTester tester) async {
  final settingsOpen = find.text('Cerrar sesión').evaluate().isNotEmpty;
  if (!settingsOpen) await openSettingsPage(tester);
  await tester.ensureVisible(find.byKey(const ValueKey('settings-logout')));
  await tester.tap(find.byKey(const ValueKey('settings-logout')));
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(ElevatedButton, 'Cerrar sesión'),
    ),
  );
  await tester.pumpAndSettle();
}

Finder userRow(String username) => find.ancestor(
  of: find.text(username),
  matching: find.byWidgetPredicate(
    (w) => w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('user_row_'),
  ),
);

Future<void> tapUserRow(WidgetTester tester, String username) async {
  await tester.ensureVisible(userRow(username));
  await tester.tap(userRow(username));
  await tester.pumpAndSettle();
}

Finder sheetAction(String label) {
  final button = find.widgetWithText(ElevatedButton, label);
  if (button.evaluate().isNotEmpty) return button.last;
  final keyed = find.byKey(ValueKey('user_action_$label'));
  if (keyed.evaluate().isNotEmpty) return keyed;
  final tip = find.byTooltip(label);
  return tip.evaluate().isEmpty ? keyed : tip.last;
}

Future<void> tapSheetButton(WidgetTester tester, String label) async {
  final button = sheetAction(label);
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> confirmDialog(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(ElevatedButton, label),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> pickRole(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip('Rol'));
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(
      of: find.byType(PopupMenuItem<int>),
      matching: find.text(label),
    ),
  );
  await tester.pumpAndSettle();
}

Finder fieldError(String message) => find.byWidgetPredicate(
  (w) => w is Text && w.data == message && w.maxLines == 3,
);

Future<void> tapBack(WidgetTester tester) async {
  await tester.tap(find.text('Atrás').last);
  await tester.pumpAndSettle();
}

Future<void> openPermissionModule(WidgetTester tester, AppModule module) async {
  if (find.byKey(permissionSwitchKey(module, ModuleAction.read)).evaluate().isNotEmpty) {
    return;
  }
  final label = find.descendant(
    of: find.byKey(permissionModuleKey(module)),
    matching: find.text(module.label),
  );
  await tester.ensureVisible(label);
  await tester.tap(label);
  await tester.pumpAndSettle();
}

Future<void> togglePermission(
  WidgetTester tester,
  AppModule module,
  ModuleAction action,
) async {
  await openPermissionModule(tester, module);
  final row = find.byKey(permissionSwitchKey(module, action));
  await tester.ensureVisible(row);
  await tester.tap(find.descendant(of: row, matching: find.byType(Switch)));
  await tester.pumpAndSettle();
}

class SystemUserRepository extends UserRepository {
  SystemUserRepository(
    super.database, {
    super.failedAttempts,
    super.failedCodeAttempts,
  });

  Future<T> _system<T>(Future<T> Function() action) =>
      database.sensitiveData.runAsSystem(action);

  @override
  Future<int> create({
    required String username,
    required String email,
    required String password,
    required AppRole role,
  }) => _system(
    () => super.create(
      username: username,
      email: email,
      password: password,
      role: role,
    ),
  );

  @override
  Future<void> update({
    required int id,
    required String username,
    required String email,
    required AppRole role,
  }) => _system(
    () => super.update(id: id, username: username, email: email, role: role),
  );

  @override
  Future<void> setBlocked(int id, bool blocked) =>
      _system(() => super.setBlocked(id, blocked));

  @override
  Future<String> enableTwoFactor(int id) =>
      _system(() => super.enableTwoFactor(id));

  @override
  Future<void> disableTwoFactor(int id) =>
      _system(() => super.disableTwoFactor(id));

  @override
  Future<void> resetPassword(int id, String newPassword) =>
      _system(() => super.resetPassword(id, newPassword));
}

class SystemModulePermissionRepository extends ModulePermissionRepository {
  SystemModulePermissionRepository(super.database);

  @override
  Future<void> savePermissions(
    int userId,
    Map<AppModule, PermissionSet> permissions,
  ) => database.sensitiveData.runAsSystem(
    () => super.savePermissions(userId, permissions),
  );
}
