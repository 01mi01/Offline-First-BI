import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/data/repositories/event_repository.dart';
import 'package:offline_first_bi/data/repositories/location_repository.dart';
import 'package:offline_first_bi/data/repositories/product_repository.dart';
import 'package:offline_first_bi/data/repositories/purchase_repository.dart';
import 'package:offline_first_bi/data/repositories/sale_repository.dart';

void main() {
  group('S1-HU12-02', () {
    late AppDatabase db;
    late ProductRepository products;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      products = ProductRepository(db);
      await db.select(db.modules).get();
    });

    tearDown(() async {
      await db.close();
    });

    group('Registros desactivados se conservan', () {
      final day = DateTime(2026, 11, 3, 12);

      test(
        'a deactivated location stays and sales, purchases and events keep it',
        () async {
          final locations = LocationRepository(db);
          final locationId = await locations.save(
            city: 'La Paz',
            country: 'Bolivia',
          );
          await EventRepository(
            db,
          ).save(name: 'Feria', locationId: locationId, startDate: day);
          await PurchaseRepository(db).createPurchase(
            supplierId: null,
            isMaterial: false,
            description: 'Pasaje',
            totalAmount: 30,
            date: day,
            locationId: locationId,
            eventId: null,
            items: const [],
          );
          await products.save(name: 'Pin', priceA: 5, stock: 5);
          final productId =
              (await products.getAllIncludingInactive()).single.id;
          await SaleRepository(db).createSale(
            clientId: null,
            locationId: locationId,
            eventId: null,
            totalAmount: 5,
            discount: 0,
            finalAmount: 5,
            date: day,
            items: [
              {'productId': productId, 'quantity': 1, 'unitPrice': 5.0},
            ],
          );
          await locations.save(
            id: locationId,
            city: 'La Paz',
            country: 'Bolivia',
            isActive: false,
          );
          final row = await (db.select(
            db.locations,
          )..where((l) => l.id.equals(locationId))).getSingle();
          expect(row.isActive, isFalse);
          expect(
            (await db.select(db.events).getSingle()).locationId,
            locationId,
          );
          expect(
            (await db.select(db.purchases).get()).single.locationId,
            locationId,
          );
          expect(
            (await db.select(db.sales).getSingle()).locationId,
            locationId,
          );
        },
      );
    });
  });
}
