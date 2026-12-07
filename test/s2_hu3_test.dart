import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/application/auth_provider.dart';
import 'package:offline_first_bi/application/database_provider.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/data/repositories/auth_repository.dart';
import 'package:offline_first_bi/main.dart';
import 'package:offline_first_bi/presentation/navigation/nav_resolver.dart';
import 'package:offline_first_bi/application/category_provider.dart';
import 'package:offline_first_bi/application/material_provider.dart';
import 'package:offline_first_bi/application/product_provider.dart';
import 'package:offline_first_bi/data/repositories/user_repository.dart';
import 'package:offline_first_bi/models/access_control.dart';
import 'package:offline_first_bi/models/app_role.dart';
import 'helpers/access_helpers.dart';
import 'helpers/user_management_helpers.dart';
import 'package:offline_first_bi/application/client_provider.dart';
import 'package:offline_first_bi/application/event_provider.dart';
import 'package:offline_first_bi/application/location_provider.dart';
import 'package:offline_first_bi/application/module_permission_provider.dart';
import 'package:offline_first_bi/application/sale_provider.dart';
import 'package:offline_first_bi/application/supplier_provider.dart';
import 'package:offline_first_bi/application/unit_provider.dart';
import 'package:offline_first_bi/data/repositories/module_permission_repository.dart';

String _hashSecurity(String password) =>
    sha256.convert(utf8.encode(password)).toString();

ProviderContainer container(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MyApp)));

String _hashFinalCheckAccess(String password) =>
    sha256.convert(utf8.encode(password)).toString();

void main() {
  group('S2-HU3-01', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      await db.select(db.modules).get();
      final userId = await db
          .into(db.users)
          .insert(
            UsersCompanion.insert(
              username: 'usuario_prueba',
              email: 'prueba@test.com',
              passwordHash: _hashSecurity('123456'),
            ),
          );
      for (final module in await db.select(db.modules).get()) {
        await db
            .into(db.modulePermissions)
            .insert(
              ModulePermissionsCompanion.insert(
                userId: userId,
                moduleId: module.id,
                canRead: const Value(true),
              ),
            );
      }
    });

    tearDown(() async {
      await db.close();
    });

    test('zero module access still shows only Home', () {
      expect(resolveVisibleGroups([]), [NavGroupId.home]);
    });
  });

  group('S2-HU3-01', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    group('new users', () {
      late AppDatabase db;
      late UserRepository users;
      late AuthRepository auth;

      setUp(() async {
        db = AppDatabase.guarded(NativeDatabase.memory());
        await addStandardUsers(db);
        users = SystemUserRepository(db);
        auth = AuthRepository(db);
      });

      tearDown(() => db.close());

      Future<List<ModulePermission>> rowsOf(int id) => (db.select(
        db.modulePermissions,
      )..where((p) => p.userId.equals(id))).get();

      test('a new empleado starts with no permission on any module', () async {
        final id = await users.create(
          username: 'daniel.brooks',
          email: 'daniel.brooks@example.com',
          password: 'daniel123',
          role: AppRole.empleado,
        );
        final rows = await rowsOf(id);
        expect(rows, isNotEmpty);
        for (final row in rows) {
          expect(row.canRead, isFalse);
          expect(row.canCreate, isFalse);
          expect(row.canUpdate, isFalse);
          expect(row.canDelete, isFalse);
        }
        final permissions = await SystemModulePermissionRepository(
          db,
        ).getPermissions(id);
        for (final module in AppModule.configurable) {
          expect(permissions[module], PermissionSet.none, reason: module.name);
        }
        final session = await auth.login('daniel.brooks', 'daniel123');
        expect(session?.access.readableModuleNames, isEmpty);
      });
    });
  });

  group('S2-HU3-02', () {
    group('enforcement in the providers', () {
      late AppDatabase db;
      late ProviderContainer c;
      late int savedProductId;

      setUp(() async {
        db = newTestDatabase();
        await addStandardUsers(db);
        c = ProviderContainer(
          overrides: [databaseProvider.overrideWithValue(db)],
        );
        await c.read(categoryProvider.notifier).load();
        await c
            .read(productProvider.notifier)
            .save(name: 'Tote bag negra', priceA: 85, priceB: 75, stock: 10);
        await c.read(clientProvider.notifier).save(name: 'John Smith');
        await c
            .read(supplierProvider.notifier)
            .save(name: 'Riverside Supply Co.');
        await c
            .read(locationProvider.notifier)
            .save(city: 'La Paz', country: 'Bolivia', description: 'Calacoto');
        await c.read(unitProvider.notifier).load();
        await c
            .read(materialProvider.notifier)
            .save(
              name: 'Tela negra',
              unitId: c.read(unitProvider).units.first.id,
              stock: 10,
              pricePerUnit: 2,
            );
        await c
            .read(eventProvider.notifier)
            .save(name: 'Feria de Arte', startDate: DateTime(2026, 11, 1));
        savedProductId = c
            .read(productProvider)
            .products
            .firstWhere((p) => p.name == 'Tote bag negra')
            .id;
      });

      tearDown(() async {
        c.dispose();
        await db.close();
      });

      Future<void> employeeWith(Map<AppModule, PermissionSet> perms) async {
        await setPermissionsFor(db, employeeName, perms);
        await signInContainer(c, employeeName, employeePassword);
        expect(c.read(authProvider).user?.username, employeeName);
      }

      int productId() => savedProductId;

      Future<String?> newSale() => c
          .read(saleProvider.notifier)
          .createSale(
            clientId: null,
            locationId: null,
            eventId: null,
            totalAmount: 85,
            discount: 0,
            finalAmount: 85,
            date: DateTime(2026, 11, 2),
            items: [
              {
                'productId': productId(),
                'quantity': 1,
                'unitPrice': 85.0,
                'priceType': 'A',
              },
            ],
          );

      test(
        'permissions stay fixed during the session and apply on the next login',
        () async {
          await employeeWith({AppModule.ventas: readCreate});
          await setPermissionsFor(db, employeeName, {
            AppModule.ventas: readOnly,
          });
          expect(
            c.read(accessControlProvider).canCreate(AppModule.ventas),
            isTrue,
          );
          expect(await newSale(), isNull);

          await c.read(authProvider.notifier).logout();
          await signInContainer(c, employeeName, employeePassword);
          expect(
            c.read(accessControlProvider).canCreate(AppModule.ventas),
            isFalse,
          );
          expect(await newSale(), accessDeniedMessage);
        },
      );
    });

    group('EmployeePermissionsService', () {
      late AppDatabase db;
      late ProviderContainer c;

      setUp(() async {
        db = newTestDatabase();
        await addStandardUsers(db);
        c = ProviderContainer(
          overrides: [databaseProvider.overrideWithValue(db)],
        );
      });

      tearDown(() async {
        c.dispose();
        await db.close();
      });

      test('the administrador saves the permissions of an empleado', () async {
        await signInContainer(c, adminName, adminPassword);
        final service = c.read(employeePermissionsProvider);
        final id = await userIdOf(db, employeeName);
        final wanted = permissions({AppModule.ventas: readCreate});
        expect(
          await service.save(
            userId: id,
            role: AppRole.empleado.dbName,
            permissions: wanted,
          ),
          isNull,
        );
        final loaded = await service.load(id);
        expect(loaded.keys, AppModule.configurable);
        expect(loaded[AppModule.ventas], readCreate);
        expect(loaded[AppModule.compras], PermissionSet.none);
      });
    });
  });

  group('S2-HU3-02', () {
    late AppDatabase db;
    late ModulePermissionRepository permissions;
    late int userId;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      permissions = ModulePermissionRepository(db);
      userId = await db
          .into(db.users)
          .insert(
            UsersCompanion.insert(
              username: 'empleada',
              email: 'empleada@example.com',
              passwordHash: _hashFinalCheckAccess('clave123'),
            ),
          );
      final role = await (db.select(
        db.roles,
      )..where((r) => r.name.equals('empleado'))).getSingle();
      await db
          .into(db.userRoles)
          .insert(UserRolesCompanion.insert(userId: userId, roleId: role.id));
    });

    tearDown(() async {
      await db.close();
    });

    group('Control de acceso', () {
      Future<void> grant(String module, {required bool read}) async {
        final mod = await (db.select(
          db.modules,
        )..where((m) => m.name.equals(module))).getSingle();
        await db
            .into(db.modulePermissions)
            .insertOnConflictUpdate(
              ModulePermissionsCompanion.insert(
                userId: userId,
                moduleId: mod.id,
                canRead: Value(read),
              ),
            );
      }

      test('only modules with read permission are readable', () async {
        await grant('ventas', read: true);
        await grant('compras', read: false);
        final readable = await permissions.getReadableModuleNames(userId);
        expect(readable, ['ventas']);
        expect(resolveVentasComprasCards(readable), [VentasComprasCard.ventas]);
        expect(resolveVisibleGroups(readable), [
          NavGroupId.home,
          NavGroupId.ventasCompras,
        ]);
      });
    });
  });

  group('S2-HU3-03', () {
    group('enforcement in the providers', () {
      late AppDatabase db;
      late ProviderContainer c;

      setUp(() async {
        db = newTestDatabase();
        await addStandardUsers(db);
        c = ProviderContainer(
          overrides: [databaseProvider.overrideWithValue(db)],
        );
        await c.read(categoryProvider.notifier).load();
        await c
            .read(productProvider.notifier)
            .save(name: 'Tote bag negra', priceA: 85, priceB: 75, stock: 10);
        await c.read(clientProvider.notifier).save(name: 'John Smith');
        await c
            .read(supplierProvider.notifier)
            .save(name: 'Riverside Supply Co.');
        await c
            .read(locationProvider.notifier)
            .save(city: 'La Paz', country: 'Bolivia', description: 'Calacoto');
        await c.read(unitProvider.notifier).load();
        await c
            .read(materialProvider.notifier)
            .save(
              name: 'Tela negra',
              unitId: c.read(unitProvider).units.first.id,
              stock: 10,
              pricePerUnit: 2,
            );
        await c
            .read(eventProvider.notifier)
            .save(name: 'Feria de Arte', startDate: DateTime(2026, 11, 1));
      });

      tearDown(() async {
        c.dispose();
        await db.close();
      });

      Future<void> employeeWith(Map<AppModule, PermissionSet> perms) async {
        await setPermissionsFor(db, employeeName, perms);
        await signInContainer(c, employeeName, employeePassword);
        expect(c.read(authProvider).user?.username, employeeName);
      }

      int clientId() => c
          .read(clientProvider)
          .clients
          .firstWhere((x) => x.name == 'John Smith')
          .id;

      test(
        'clientes, proveedores, eventos and ubicaciones are checked',
        () async {
          await employeeWith({});
          expect(
            await c.read(clientProvider.notifier).save(name: 'Emily Johnson'),
            accessDeniedMessage,
          );
          expect(
            await c.read(clientProvider.notifier).setActive(clientId(), false),
            accessDeniedMessage,
          );
          expect(
            await c.read(supplierProvider.notifier).save(name: 'Lino & Co.'),
            accessDeniedMessage,
          );
          expect(
            () => c
                .read(eventProvider.notifier)
                .save(name: 'Feria Activa', startDate: DateTime(2026, 11, 5)),
            throwsA(isA<AccessDeniedException>()),
          );
          expect(
            await c
                .read(eventProvider.notifier)
                .setActive(c.read(eventProvider).events.first.id, false),
            accessDeniedMessage,
          );
          expect(
            () => c
                .read(locationProvider.notifier)
                .save(city: 'Santa Cruz', country: 'Bolivia'),
            throwsA(isA<AccessDeniedException>()),
          );
          expect(
            c.read(clientProvider).clients.map((x) => x.name),
            isNot(contains('Emily Johnson')),
          );
        },
      );
    });
  });

  group('S2-HU3-04', () {
    group('enforcement in the providers', () {
      late AppDatabase db;
      late ProviderContainer c;

      setUp(() async {
        db = newTestDatabase();
        await addStandardUsers(db);
        c = ProviderContainer(
          overrides: [databaseProvider.overrideWithValue(db)],
        );
        await c.read(categoryProvider.notifier).load();
        await c
            .read(productProvider.notifier)
            .save(name: 'Tote bag negra', priceA: 85, priceB: 75, stock: 10);
        await c.read(clientProvider.notifier).save(name: 'John Smith');
        await c
            .read(supplierProvider.notifier)
            .save(name: 'Riverside Supply Co.');
        await c
            .read(locationProvider.notifier)
            .save(city: 'La Paz', country: 'Bolivia', description: 'Calacoto');
        await c.read(unitProvider.notifier).load();
        await c
            .read(materialProvider.notifier)
            .save(
              name: 'Tela negra',
              unitId: c.read(unitProvider).units.first.id,
              stock: 10,
              pricePerUnit: 2,
            );
        await c
            .read(eventProvider.notifier)
            .save(name: 'Feria de Arte', startDate: DateTime(2026, 11, 1));
      });

      tearDown(() async {
        c.dispose();
        await db.close();
      });

      Future<void> employeeWith(Map<AppModule, PermissionSet> perms) async {
        await setPermissionsFor(db, employeeName, perms);
        await signInContainer(c, employeeName, employeePassword);
        expect(c.read(authProvider).user?.username, employeeName);
      }

      test(
        'quick-add from ventas, compras and eventos without the other modules',
        () async {
          await employeeWith({
            AppModule.ventas: const PermissionSet(read: true, create: true),
            AppModule.compras: const PermissionSet(read: true, create: true),
            AppModule.eventos: const PermissionSet(read: true, create: true),
          });
          final client = await c
              .read(clientProvider.notifier)
              .saveWithId(name: 'Emily Johnson', from: AppModule.ventas);
          expect(client.error, isNull);
          expect(
            await c
                .read(supplierProvider.notifier)
                .save(name: 'Lino & Co.', from: AppModule.compras),
            isNull,
          );
          final materialId = await c
              .read(materialProvider.notifier)
              .save(
                name: 'Tela beige',
                unitId: c.read(unitProvider).units.first.id,
                stock: 0,
                pricePerUnit: 1,
                from: AppModule.compras,
              );
          expect(materialId, greaterThan(0));
          for (final from in [
            AppModule.ventas,
            AppModule.compras,
            AppModule.eventos,
          ]) {
            final id = await c
                .read(locationProvider.notifier)
                .save(
                  city: 'Santa Cruz',
                  country: 'Bolivia',
                  description: 'Zona ${from.dbName}',
                  from: from,
                );
            expect(id, greaterThan(0));
          }
        },
      );
    });
  });
}
