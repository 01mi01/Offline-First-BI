import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/data/repositories/client_repository.dart';
import 'package:offline_first_bi/data/repositories/sale_repository.dart';
import 'package:offline_first_bi/data/sync/cloud_gateway.dart';

import 'helpers/fake_cloud.dart';
import 'helpers/sync_devices.dart';

void main() {
  late Directory root;
  late FakeCloud cloud;
  late SyncDevice a;
  late SyncDevice b;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('s3_hu16_');
    cloud = FakeCloud();
    a = await SyncDevice.create(cloud, Directory('${root.path}/a'));
    b = await SyncDevice.create(cloud, Directory('${root.path}/b'));
  });

  tearDown(() async {
    await a.close();
    await b.close();
    await root.delete(recursive: true);
  });

  Future<int> saveClient(SyncDevice d, String name, {int? id}) =>
      d.system(() => ClientRepository(d.db).save(id: id, name: name));

  Future<String?> clientName(SyncDevice d, int id) async =>
      (await d.rows('SELECT name FROM clients WHERE id = ?', [id]))
          .single['name'] as String?;

  Future<int> localIdOf(SyncDevice d, String name) async =>
      (await d.rows('SELECT id FROM clients WHERE name = ?', [name]))
          .single['id'] as int;

  test('S3-HU16-01 without a connection the app saves locally and keeps the '
      'records pending until the cloud is reachable', () async {
    cloud.offline = true;
    final id = await saveClient(a, 'John Smith');
    await expectLater(
      a.engine.run(),
      throwsA(isA<CloudUnavailableException>()),
    );
    expect(await clientName(a, id), 'John Smith');
    expect(await a.pending(), greaterThan(0));
    expect(cloud.rows('clients'), isEmpty);

    cloud.offline = false;
    await a.engine.run();
    expect(await a.pending(), 0);
    expect(
      cloud.rows('clients').map((c) => c['name']),
      contains('John Smith'),
    );
  });

  test('S3-HU16-02 pending records go up and the other device downloads them '
      'with their relations resolved by global id', () async {
    final category = await a.db
        .into(a.db.categories)
        .insert(CategoriesCompanion.insert(name: 'Pins'));
    final product = await a.db.into(a.db.products).insert(
      ProductsCompanion.insert(
        categoryId: category,
        name: 'Pin Luna',
        priceA: 25,
        priceB: 20,
        stock: const Value(10),
      ),
    );
    final client = await saveClient(a, 'Emily Johnson');
    await a.system(
      () => SaleRepository(a.db).createSale(
        clientId: client,
        locationId: null,
        eventId: null,
        totalAmount: 50,
        discount: 0,
        finalAmount: 50,
        date: DateTime(2026, 11, 20, 12),
        items: [
          {'productId': product, 'quantity': 2, 'unitPrice': 25.0},
        ],
      ),
    );

    await a.engine.run();
    await b.engine.run();

    final sale = await b.rows(
      'SELECT s.final_amount, c.name AS client, p.name AS product, '
      'p.stock, k.name AS category, i.quantity FROM sales s '
      'JOIN clients c ON c.id = s.client_id '
      'JOIN sale_items i ON i.sale_id = s.id '
      'JOIN products p ON p.id = i.product_id '
      'JOIN categories k ON k.id = p.category_id',
    );
    expect(sale, hasLength(1));
    expect(sale.single['client'], 'Emily Johnson');
    expect(sale.single['product'], 'Pin Luna');
    expect(sale.single['category'], 'Pins');
    expect(sale.single['quantity'], 2);
    expect(sale.single['stock'], 8);
    expect(sale.single['final_amount'], 50.0);
    expect(await a.pending(), 0);
    expect(await b.pending(), 0);
  });

  test('S3-HU16-03 when both devices change the same record the most recent '
      'modification wins everywhere', () async {
    final id = await saveClient(a, 'Michael Brown');
    await a.engine.run();
    await b.engine.run();
    final idB = await localIdOf(b, 'Michael Brown');

    await saveClient(a, 'Michael Brown Jr', id: id);
    await a.setUpdatedAt('clients', id, DateTime.utc(2027, 1, 1, 10));
    await saveClient(b, 'Michael Brown Sr', id: idB);
    await b.setUpdatedAt('clients', idB, DateTime.utc(2027, 1, 1, 11));

    await a.engine.run();
    await b.engine.run();
    await a.engine.run();

    expect(await clientName(a, id), 'Michael Brown Sr');
    expect(await clientName(b, idB), 'Michael Brown Sr');
    expect(
      cloud.rows('clients').where((c) => c['name'] == 'Michael Brown Sr'),
      hasLength(1),
    );
    expect(await a.pending(), 0);
    expect(await b.pending(), 0);
  });

  test('S3-HU16-04 a connection lost in the middle of a sync keeps the '
      'records pending and sends them later without losing changes', () async {
    await a.engine.run();
    await a.db
        .into(a.db.locations)
        .insert(
          LocationsCompanion.insert(
            city: 'La Paz',
            country: 'Bolivia',
            description: const Value('Calacoto'),
          ),
        );
    await a.db
        .into(a.db.suppliers)
        .insert(SuppliersCompanion.insert(name: 'Parker Thread Co.'));
    for (final name in ['Daniel Anderson', 'Laura Thompson', 'Robert Clark']) {
      await saveClient(a, name);
    }
    final before = await a.pending();
    cloud.failAfterCalls = cloud.calls + 3;
    await expectLater(
      a.engine.run(),
      throwsA(isA<CloudUnavailableException>()),
    );
    expect(await a.pending(), inInclusiveRange(1, before - 1));
    final id = await localIdOf(a, 'Robert Clark');
    await saveClient(a, 'Robert Clark II', id: id);

    cloud.failAfterCalls = null;
    cloud.offline = false;
    await a.engine.run();
    expect(await a.pending(), 0);
    await b.engine.run();
    final names = (await b.rows('SELECT name FROM clients ORDER BY name'))
        .map((r) => r['name'])
        .toList();
    expect(names, containsAll(['Daniel Anderson', 'Laura Thompson']));
    expect(names, contains('Robert Clark II'));
    expect(names, isNot(contains('Robert Clark')));
  });

  test('S3-HU16-05 repeated syncs and two fresh seeded installs never '
      'duplicate records', () async {
    await saveClient(a, 'Sarah Davis');
    for (var i = 0; i < 3; i++) {
      await a.engine.run();
      await b.engine.run();
    }
    expect(cloud.rows('roles'), hasLength(3));
    expect(cloud.rows('modules'), hasLength(12));
    expect(cloud.rows('units'), hasLength(12));
    expect(cloud.rows('categories'), hasLength(1));
    expect(cloud.rows('suppliers'), hasLength(1));
    expect(cloud.rows('clients'), hasLength(2));
    expect(await b.rows('SELECT id FROM clients'), hasLength(2));
    expect(await b.rows('SELECT id FROM roles'), hasLength(3));
    expect(await a.pending(), 0);
    expect(await b.pending(), 0);
  });
}
