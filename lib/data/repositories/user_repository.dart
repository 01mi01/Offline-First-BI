import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import '../../config/app_clock.dart';
import '../../data/db/app_database.dart';
import '../../models/app_role.dart';
import '../../models/user_model.dart';
import 'failed_login_attempts.dart';
import '../services/totp.dart';
import '../db/audit_log.dart';

class UserManagementException implements Exception {
  final String message;

  const UserManagementException(this.message);

  @override
  String toString() => message;
}

const String duplicateUsernameMessage = 'Ya existe un usuario con ese nombre';
const String duplicateEmailMessage = 'Ya existe un usuario con ese correo';
const String userNotFoundMessage = 'El usuario no existe';

const String adminOnlyUserManagementMessage =
    'Solo el administrador puede gestionar usuarios';

String hashPassword(String password) =>
    sha256.convert(utf8.encode(password)).toString();

Future<void> requireAdminSession(AppDatabase database, String message) async {
  if (database.sensitiveData.isSystem) return;
  final actor = database.auditActor.userId;
  if (actor == null || !database.sensitiveData.sessionActive) {
    throw UserManagementException(message);
  }
  final row = await database.customSelect(
    'SELECT r.name AS role FROM users u '
    'JOIN user_roles ur ON ur.user_id = u.id '
    'JOIN roles r ON r.id = ur.role_id '
    'WHERE u.id = ? AND u.is_active = 1 LIMIT 1',
    variables: [Variable.withInt(actor)],
  ).getSingleOrNull();
  if (row?.read<String>('role') != AppRole.administrador.dbName) {
    throw UserManagementException(message);
  }
}

class UserRepository {
  final AppDatabase database;
  final FailedLoginAttempts? failedAttempts;
  final FailedLoginAttempts? failedCodeAttempts;

  UserRepository(this.database, {this.failedAttempts, this.failedCodeAttempts});

  Future<List<UserModel>> getAll() async {
    final query =
        database.select(database.users).join([
            leftOuterJoin(
              database.userRoles,
              database.userRoles.userId.equalsExp(database.users.id),
            ),
            leftOuterJoin(
              database.roles,
              database.roles.id.equalsExp(database.userRoles.roleId),
            ),
          ])
          ..orderBy([OrderingTerm.asc(database.users.username.lower())]);
    final rows = await query.get();
    final byId = <int, UserModel>{};
    for (final row in rows) {
      final user = row.readTable(database.users);
      final role = row.readTableOrNull(database.roles);
      byId.putIfAbsent(
        user.id,
        () => UserModel(
          id: user.id,
          username: user.username,
          email: user.email,
          role: role?.name ?? AppRole.empleado.dbName,
          mfaEnabled: user.mfaEnabled,
          darkMode: user.darkMode,
          isActive: user.isActive,
        ),
      );
    }
    return byId.values.toList();
  }

  Future<UserModel?> getById(int id) async {
    final users = await getAll();
    return users.where((u) => u.id == id).firstOrNull;
  }

  Future<void> _checkUnique({
    int? id,
    required String username,
    required String email,
  }) async {
    final sameUsername =
        await (database.select(database.users)..where(
              (u) => u.username.lower().equals(username.toLowerCase()),
            ))
            .get();
    if (sameUsername.any((u) => u.id != id)) {
      throw const UserManagementException(duplicateUsernameMessage);
    }
    final sameEmail =
        await (database.select(
              database.users,
            )..where((u) => u.email.lower().equals(email.toLowerCase())))
            .get();
    if (sameEmail.any((u) => u.id != id)) {
      throw const UserManagementException(duplicateEmailMessage);
    }
  }

  Future<void> _requireAdmin() =>
      requireAdminSession(database, adminOnlyUserManagementMessage);

  Future<int> _roleId(AppRole role) async {
    final row = await (database.select(
      database.roles,
    )..where((r) => r.name.equals(role.dbName))).getSingle();
    return row.id;
  }

  Future<void> _setRole(int userId, AppRole role) async {
    final roleId = await _roleId(role);
    await (database.delete(
      database.userRoles,
    )..where((ur) => ur.userId.equals(userId))).go();
    final now = appNow();
    await database
        .into(database.userRoles)
        .insert(
          UserRolesCompanion.insert(
            userId: userId,
            roleId: roleId,
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
  }

  Future<void> _requireUser(int id) async {
    final user = await (database.select(
      database.users,
    )..where((u) => u.id.equals(id))).getSingleOrNull();
    if (user == null) {
      throw const UserManagementException(userNotFoundMessage);
    }
  }

  Future<Map<String, Object?>?> _auditUser(int id) async {
    final row = await database.auditRow('users', id);
    if (row == null) return null;
    final role = await database.customSelect(
      'SELECT r.name AS role FROM user_roles ur JOIN roles r ON r.id = ur.role_id '
      'WHERE ur.user_id = ? LIMIT 1',
      variables: [Variable.withInt(id)],
    ).getSingleOrNull();
    return {...row, 'role': role?.read<String>('role')};
  }

  Future<void> _recordUser(
    int id,
    Map<String, Object?>? before,
    String action,
  ) => database.recordChange(
    module: AuditModule.usuarios,
    entity: 'users',
    id: id,
    before: before,
    action: action,
    after: () => _auditUser(id),
  );

  Future<int> create({
    required String username,
    required String email,
    required String password,
    required AppRole role,
  }) async {
    await _requireAdmin();
    username = username.trim();
    email = email.trim();
    return database.transaction(() async {
      await _checkUnique(username: username, email: email);
      final now = appNow();
      final id = await database
          .into(database.users)
          .insert(
            UsersCompanion.insert(
              username: username,
              email: email,
              passwordHash: hashPassword(password),
              createdAt: Value(now),
              updatedAt: Value(now),
            ),
          );
      await _setRole(id, role);
      final modules = await database.select(database.modules).get();
      for (final module in modules) {
        await database
            .into(database.modulePermissions)
            .insert(
              ModulePermissionsCompanion.insert(
                userId: id,
                moduleId: module.id,
              ),
            );
      }
      await _recordUser(id, null, AuditAction.create);
      await database.recordChange(
        module: AuditModule.usuarios,
        entity: 'module_permissions',
        id: id,
        before: null,
        action: AuditAction.create,
        label: username,
        after: () => database.auditPermissions(id),
      );
      return id;
    });
  }

  Future<void> update({
    required int id,
    required String username,
    required String email,
    required AppRole role,
  }) async {
    await _requireAdmin();
    username = username.trim();
    email = email.trim();
    await database.transaction(() async {
      await _requireUser(id);
      await _checkUnique(id: id, username: username, email: email);
      final before = await _auditUser(id);
      await (database.update(
        database.users,
      )..where((u) => u.id.equals(id))).write(
        UsersCompanion(
          username: Value(username),
          email: Value(email),
          updatedAt: Value(appNow()),
        ),
      );
      final current = await getById(id);
      final roleChanged = current?.appRole != role;
      if (roleChanged) await _setRole(id, role);
      await _recordUser(id, before, AuditAction.update);
      if (roleChanged && role == AppRole.empleado) {
        await _clearPermissions(id, username);
      }
    });
  }

  Future<void> _clearPermissions(int id, String username) async {
    final granted =
        await (database.select(database.modulePermissions)..where(
              (p) =>
                  p.userId.equals(id) &
                  (p.canRead.equals(true) |
                      p.canCreate.equals(true) |
                      p.canUpdate.equals(true) |
                      p.canDelete.equals(true)),
            ))
            .get();
    if (granted.isEmpty) return;
    final before = await database.auditPermissions(id);
    await (database.update(
      database.modulePermissions,
    )..where((p) => p.userId.equals(id))).write(
      ModulePermissionsCompanion(
        canRead: const Value(false),
        canCreate: const Value(false),
        canUpdate: const Value(false),
        canDelete: const Value(false),
        updatedAt: Value(appNow()),
      ),
    );
    await database.recordChange(
      module: AuditModule.usuarios,
      entity: 'module_permissions',
      id: id,
      before: before,
      action: AuditAction.permissionsUpdate,
      label: username,
      after: () => database.auditPermissions(id),
    );
  }

  Future<void> setBlocked(int id, bool blocked) async {
    await _requireAdmin();
    await database.transaction(() async {
      await _requireUser(id);
      final before = await _auditUser(id);
      await (database.update(
        database.users,
      )..where((u) => u.id.equals(id))).write(
        UsersCompanion(isActive: Value(!blocked), updatedAt: Value(appNow())),
      );
      await _recordUser(
        id,
        before,
        blocked ? AuditAction.block : AuditAction.unblock,
      );
    });
    if (!blocked) {
      final user = await (database.select(
        database.users,
      )..where((u) => u.id.equals(id))).getSingle();
      await failedAttempts?.reset(user.username);
      await failedCodeAttempts?.reset(user.username);
    }
  }

  Future<String> enableTwoFactor(int id) async {
    await _requireAdmin();
    final secret = generateTotpSecret();
    await database.transaction(() async {
      await _requireUser(id);
      final before = await _auditUser(id);
      await (database.update(
        database.users,
      )..where((u) => u.id.equals(id))).write(
        UsersCompanion(
          mfaEnabled: const Value(true),
          mfaSecret: Value(secret),
          updatedAt: Value(appNow()),
        ),
      );
      await _recordUser(id, before, AuditAction.twoFactorEnable);
    });
    return secret;
  }

  Future<void> disableTwoFactor(int id) async {
    await _requireAdmin();
    await database.transaction(() async {
      await _requireUser(id);
      final before = await _auditUser(id);
      await (database.update(
        database.users,
      )..where((u) => u.id.equals(id))).write(
        UsersCompanion(
          mfaEnabled: const Value(false),
          mfaSecret: const Value(null),
          updatedAt: Value(appNow()),
        ),
      );
      await _recordUser(id, before, AuditAction.twoFactorDisable);
    });
  }

  Future<void> resetPassword(int id, String newPassword) async {
    await _requireAdmin();
    await database.transaction(() async {
      await _requireUser(id);
      final before = await _auditUser(id);
      await (database.update(
        database.users,
      )..where((u) => u.id.equals(id))).write(
        UsersCompanion(
          passwordHash: Value(hashPassword(newPassword)),
          updatedAt: Value(appNow()),
        ),
      );
      await _recordUser(id, before, AuditAction.passwordReset);
    });
  }
}
