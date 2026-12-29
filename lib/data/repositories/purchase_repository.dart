import 'package:drift/drift.dart';
import '../../config/rounding.dart';
import '../../data/db/app_database.dart';
import '../db/audit_log.dart';
import 'stock_rounding.dart';
import '../../models/purchase_model.dart';
import '../../models/purchase_item_model.dart';
import '../../config/app_clock.dart';

class PurchaseRepository {
  final AppDatabase database;

  PurchaseRepository(this.database);

  double calculateMaterialsTotal(List<Map<String, dynamic>> items) {
    double total = 0;
    for (final item in items) {
      total += round2(
        (item['quantity'] as double) * (item['unitPrice'] as double),
      );
    }
    return round2(total);
  }

  Future<int> _defaultSupplierId() async {
    final existing =
        await (database.select(database.suppliers)
              ..where((s) => s.name.equals(AppDatabase.defaultSupplierName)))
            .getSingleOrNull();
    if (existing != null) return existing.id;
    final now = appNow();
    return database.auditedInsert('suppliers', () => database
        .into(database.suppliers)
        .insert(
          SuppliersCompanion.insert(
            name: AppDatabase.defaultSupplierName,
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        ));
  }

  DateTime get _startOfTomorrow {
    final now = appNow();
    return DateTime(now.year, now.month, now.day + 1);
  }

  bool _isFutureDated(DateTime date) => !date.isBefore(_startOfTomorrow);

  Future<bool> _hasLaterPurchaseOf(
    int materialId, {
    required int excludingPurchaseId,
    required DateTime date,
  }) async {
    final query = database.select(database.purchaseItems).join([
      innerJoin(
        database.purchases,
        database.purchases.id.equalsExp(database.purchaseItems.purchaseId),
      ),
    ])
      ..where(
        database.purchaseItems.materialId.equals(materialId) &
            database.purchaseItems.purchaseId.equals(excludingPurchaseId).not() &
            database.purchases.isCanceled.equals(false) &
            database.purchases.date.isBiggerThanValue(date) &
            database.purchases.date.isSmallerThanValue(_startOfTomorrow),
      )
      ..limit(1);
    return (await query.get()).isNotEmpty;
  }

  PurchaseModel _toModel(Purchase row) {
    return PurchaseModel(
      id: row.id,
      supplierId: row.supplierId,
      locationId: row.locationId,
      eventId: row.eventId,
      isMaterial: row.isMaterial,
      description: row.description,
      totalAmount: row.totalAmount,
      date: row.date,
      notes: row.notes,
      createdAt: row.createdAt,
      isCanceled: row.isCanceled,
      canceledAt: row.canceledAt,
    );
  }

  Future<List<PurchaseModel>> getAll() async {
    final rows = await (database.select(
      database.purchases,
    )..orderBy([(p) => OrderingTerm.desc(p.date)])).get();
    return rows.map(_toModel).toList();
  }

  Future<List<PurchaseItemModel>> getItemsForPurchase(int purchaseId) async {
    final rows = await (database.select(
      database.purchaseItems,
    )..where((pi) => pi.purchaseId.equals(purchaseId))).get();

    final result = <PurchaseItemModel>[];
    for (final row in rows) {
      final material = await (database.select(
        database.materials,
      )..where((m) => m.id.equals(row.materialId))).getSingleOrNull();
      final unit = material == null
          ? null
          : await (database.select(
              database.units,
            )..where((u) => u.id.equals(material.unitId))).getSingleOrNull();
      result.add(
        PurchaseItemModel(
          id: row.id,
          purchaseId: row.purchaseId,
          materialId: row.materialId,
          materialName: material?.name ?? 'Material eliminado',
          quantity: row.quantity,
          unitPrice: row.unitPrice,
          subtotal: row.subtotal,
          unitName: unit?.name ?? '',
          unitType: unit?.type ?? 'medida',
        ),
      );
    }
    return result;
  }

  Future<void> createPurchase({
    required int? supplierId,
    required bool isMaterial,
    required String? description,
    required double totalAmount,
    required DateTime date,
    required int? locationId,
    required int? eventId,
    String? notes,
    required List<Map<String, dynamic>> items,
    bool adjustStock = true,
  }) async {
    await database.transaction(() async {
      final resolvedSupplierId = supplierId ?? await _defaultSupplierId();
      final purchaseId = await database
          .into(database.purchases)
          .insert(
            PurchasesCompanion.insert(
              supplierId: Value(resolvedSupplierId),
              isMaterial: Value(isMaterial),
              description: Value(description),
              totalAmount: round2(totalAmount),
              date: date,
              locationId: Value(locationId),
              eventId: Value(eventId),
              notes: Value(notes),
            ),
          );

      if (isMaterial) {
        for (final item in items) {
          final materialId = item['materialId'] as int;
          final quantity = await roundForMaterial(
            database,
            materialId,
            item['quantity'] as double,
          );
          final unitPrice = round2(item['unitPrice'] as double);

          await database
              .into(database.purchaseItems)
              .insert(
                PurchaseItemsCompanion.insert(
                  purchaseId: purchaseId,
                  materialId: materialId,
                  quantity: quantity,
                  unitPrice: unitPrice,
                  subtotal: round2(quantity * unitPrice),
                ),
              );

          if (!adjustStock) continue;

          final later = await _hasLaterPurchaseOf(
            materialId,
            excludingPurchaseId: purchaseId,
            date: date,
          );
          final material = await (database.select(
            database.materials,
          )..where((m) => m.id.equals(materialId))).getSingleOrNull();

          if (material != null) {
            await database.auditedStockUpdate('materials', materialId, () async {
              await (database.update(
                database.materials,
              )..where((m) => m.id.equals(materialId))).write(
                MaterialsCompanion(
                  stock: Value(
                    await roundForUnit(
                      database,
                      material.unitId,
                      material.stock + quantity,
                    ),
                  ),
                  pricePerUnit: later || _isFutureDated(date)
                      ? const Value.absent()
                      : Value(unitPrice),
                  updatedAt: Value(appNow()),
                ),
              );
            });
          }
        }
      }
      await database.recordChange(
        module: AuditModule.compras,
        entity: 'purchases',
        id: purchaseId,
        before: null,
        after: () async =>
            await database.auditRowWithItems('purchases', purchaseId, 'purchase_items', 'purchase_id'),
      );
    });
  }

  static String _joinNames(List<String> names) => names.length == 1
      ? names.first
      : '${names.sublist(0, names.length - 1).join(', ')} y ${names.last}';

  static String _blockedMessage(
    String action,
    String reason,
    List<String> names,
  ) => names.length == 1
      ? '$action porque el stock actual de ${names.first} es menor a $reason.'
      : '$action porque el stock actual de estos materiales es menor a '
            '$reason: ${_joinNames(names)}.';

  static String cancelBlockedMessage(List<String> names) => _blockedMessage(
    'No se puede cancelar la compra',
    'la cantidad comprada',
    names,
  );

  static String editBlockedMessage(List<String> names) => _blockedMessage(
    'No se puede guardar la edición',
    'la cantidad que se quitaría de la compra',
    names,
  );

  Future<({Map<int, double> stocks, List<String> blocked})> _stocksAfterCancel(
    Purchase purchase,
  ) async {
    final items = purchase.isMaterial
        ? await (database.select(
            database.purchaseItems,
          )..where((pi) => pi.purchaseId.equals(purchase.id))).get()
        : const <PurchaseItem>[];

    final byMaterial = <int, double>{};
    for (final item in items) {
      byMaterial[item.materialId] =
          (byMaterial[item.materialId] ?? 0) + item.quantity;
    }

    final stocks = <int, double>{};
    final blocked = <String>[];
    for (final entry in byMaterial.entries) {
      final material = await (database.select(
        database.materials,
      )..where((m) => m.id.equals(entry.key))).getSingleOrNull();
      if (material == null) continue;
      final remaining = await roundForUnit(
        database,
        material.unitId,
        material.stock - entry.value,
      );
      if (remaining < 0) {
        blocked.add(material.name);
      } else {
        stocks[entry.key] = remaining;
      }
    }
    return (stocks: stocks, blocked: blocked);
  }

  Future<Map<int, double>> _pricesAfterCancel(Purchase purchase) async {
    if (!purchase.isMaterial) return const {};
    final items = await (database.select(database.purchaseItems)
          ..where((pi) => pi.purchaseId.equals(purchase.id))
          ..orderBy([(pi) => OrderingTerm.asc(pi.id)]))
        .get();
    final setPrices = <int, double>{
      for (final item in items) item.materialId: item.unitPrice,
    };
    final prices = <int, double>{};
    for (final entry in setPrices.entries) {
      final material = await (database.select(
        database.materials,
      )..where((m) => m.id.equals(entry.key))).getSingleOrNull();
      if (material == null || material.pricePerUnit != entry.value) continue;
      final query = database.select(database.purchaseItems).join([
        innerJoin(
          database.purchases,
          database.purchases.id.equalsExp(database.purchaseItems.purchaseId),
        ),
      ])
        ..where(
          database.purchaseItems.materialId.equals(entry.key) &
              database.purchaseItems.purchaseId.equals(purchase.id).not() &
              database.purchases.isMaterial.equals(true) &
              database.purchases.isCanceled.equals(false),
        )
        ..orderBy([
          OrderingTerm.desc(database.purchases.date),
          OrderingTerm.desc(database.purchases.createdAt),
          OrderingTerm.desc(database.purchaseItems.id),
        ])
        ..limit(1);
      final latest = await query.getSingleOrNull();
      if (latest == null) continue;
      final price = latest.readTable(database.purchaseItems).unitPrice;
      if (price != material.pricePerUnit) prices[entry.key] = price;
    }
    return prices;
  }

  Future<String?> cancelBlockedReason(int purchaseId) async {
    final purchase = await (database.select(
      database.purchases,
    )..where((p) => p.id.equals(purchaseId))).getSingleOrNull();
    if (purchase == null || purchase.isCanceled) return null;
    final check = await _stocksAfterCancel(purchase);
    return check.blocked.isEmpty ? null : cancelBlockedMessage(check.blocked);
  }

  Future<String?> cancelPurchase(int purchaseId) async {
    return database.transaction(() async {
      final purchase = await (database.select(
        database.purchases,
      )..where((p) => p.id.equals(purchaseId))).getSingleOrNull();
      if (purchase == null) return 'Compra no encontrada';
      if (purchase.isCanceled) return 'La compra ya está cancelada';
      final before = await database.auditRowWithItems('purchases', purchaseId, 'purchase_items', 'purchase_id');

      final check = await _stocksAfterCancel(purchase);
      if (check.blocked.isNotEmpty) return cancelBlockedMessage(check.blocked);
      final stocks = check.stocks;
      final prices = await _pricesAfterCancel(purchase);

      final now = appNow();
      for (final materialId in {...stocks.keys, ...prices.keys}) {
        final stock = stocks[materialId];
        final price = prices[materialId];
        await database.auditedStockUpdate('materials', materialId, () async {
          await (database.update(
            database.materials,
          )..where((m) => m.id.equals(materialId))).write(
            MaterialsCompanion(
              stock: stock != null ? Value(stock) : const Value.absent(),
              pricePerUnit: price != null ? Value(price) : const Value.absent(),
              updatedAt: Value(now),
            ),
          );
        });
      }

      await (database.update(
        database.purchases,
      )..where((p) => p.id.equals(purchaseId))).write(
        PurchasesCompanion(
          isCanceled: const Value(true),
          canceledAt: Value(now),
          updatedAt: Value(now),
        ),
      );
      await database.recordChange(
        module: AuditModule.compras,
        entity: 'purchases',
        id: purchaseId,
        before: before,
        after: () async =>
            await database.auditRowWithItems('purchases', purchaseId, 'purchase_items', 'purchase_id'),
      );
      return null;
    });
  }

  Future<String?> editPurchase({
    required int purchaseId,
    required int? supplierId,
    required bool isMaterial,
    required String? description,
    required double totalAmount,
    required DateTime date,
    required int? locationId,
    required int? eventId,
    String? notes,
    required List<Map<String, dynamic>> newItems,
  }) async {
    return database.transaction(() async {
      final current = await (database.select(
        database.purchases,
      )..where((p) => p.id.equals(purchaseId))).getSingleOrNull();
      if (current == null) return 'Compra no encontrada';
      if (current.isCanceled) {
        return 'La compra está cancelada y no se puede editar';
      }
      final before = await database.auditRowWithItems('purchases', purchaseId, 'purchase_items', 'purchase_id');

      final resolvedSupplierId = supplierId ?? await _defaultSupplierId();

      final oldItems = await (database.select(
        database.purchaseItems,
      )..where((pi) => pi.purchaseId.equals(purchaseId))).get();

      final stockChange = <int, double>{};
      for (final oldItem in oldItems) {
        stockChange[oldItem.materialId] =
            (stockChange[oldItem.materialId] ?? 0) - oldItem.quantity;
      }
      if (isMaterial) {
        for (final item in newItems) {
          final materialId = item['materialId'] as int;
          final quantity = await roundForMaterial(
            database,
            materialId,
            item['quantity'] as double,
          );
          stockChange[materialId] = (stockChange[materialId] ?? 0) + quantity;
        }
      }
      final blocked = <String>[];
      for (final entry in stockChange.entries) {
        if (entry.value >= 0) continue;
        final material = await (database.select(
          database.materials,
        )..where((m) => m.id.equals(entry.key))).getSingleOrNull();
        if (material == null) continue;
        final remaining = await roundForUnit(
          database,
          material.unitId,
          material.stock + entry.value,
        );
        if (remaining < 0) blocked.add(material.name);
      }
      if (blocked.isNotEmpty) return editBlockedMessage(blocked);

      final kept = <int>{};
      final added = <PurchaseItemsCompanion>[];
      final newPrice = <int, double>{};
      if (isMaterial) {
        for (final item in newItems) {
          final materialId = item['materialId'] as int;
          final quantity = await roundForMaterial(
            database,
            materialId,
            item['quantity'] as double,
          );
          final unitPrice = round2(item['unitPrice'] as double);
          final subtotal = round2(quantity * unitPrice);
          final later = await _hasLaterPurchaseOf(
            materialId,
            excludingPurchaseId: purchaseId,
            date: date,
          );
          if (!later && !_isFutureDated(date)) newPrice[materialId] = unitPrice;
          final same = oldItems.where(
            (o) =>
                !kept.contains(o.id) &&
                o.materialId == materialId &&
                o.quantity == quantity &&
                o.unitPrice == unitPrice &&
                o.subtotal == subtotal,
          ).firstOrNull;
          if (same != null) {
            kept.add(same.id);
            continue;
          }
          added.add(
            PurchaseItemsCompanion.insert(
              purchaseId: purchaseId,
              materialId: materialId,
              quantity: quantity,
              unitPrice: unitPrice,
              subtotal: subtotal,
            ),
          );
        }
      }

      for (final oldItem in oldItems) {
        if (kept.contains(oldItem.id)) continue;
        await (database.delete(
          database.purchaseItems,
        )..where((pi) => pi.id.equals(oldItem.id))).go();
      }

      await (database.update(
        database.purchases,
      )..where((p) => p.id.equals(purchaseId))).write(
        PurchasesCompanion(
          supplierId: Value(resolvedSupplierId),
          isMaterial: Value(isMaterial),
          description: Value(description),
          totalAmount: Value(round2(totalAmount)),
          date: Value(date),
          locationId: Value(locationId),
          eventId: Value(eventId),
          notes: Value(notes),
          updatedAt: Value(appNow()),
        ),
      );

      for (final item in added) {
        await database.into(database.purchaseItems).insert(item);
      }

      for (final materialId in {...stockChange.keys, ...newPrice.keys}) {
        final material = await (database.select(
          database.materials,
        )..where((m) => m.id.equals(materialId))).getSingleOrNull();
        if (material == null) continue;
        final change = stockChange[materialId] ?? 0;
        final stock = change == 0
            ? material.stock
            : await roundForUnit(
                database,
                material.unitId,
                material.stock + change,
              );
        final price = newPrice[materialId];
        final stockChanged = stock != material.stock;
        final priceChanged = price != null && price != material.pricePerUnit;
        if (!stockChanged && !priceChanged) continue;
        await database.auditedStockUpdate('materials', materialId, () async {
          await (database.update(
            database.materials,
          )..where((m) => m.id.equals(materialId))).write(
            MaterialsCompanion(
              stock: stockChanged ? Value(stock) : const Value.absent(),
              pricePerUnit: priceChanged
                  ? Value(price)
                  : const Value.absent(),
              updatedAt: Value(appNow()),
            ),
          );
        });
      }
      await database.recordChange(
        module: AuditModule.compras,
        entity: 'purchases',
        id: purchaseId,
        before: before,
        action: AuditAction.update,
        after: () async =>
            await database.auditRowWithItems('purchases', purchaseId, 'purchase_items', 'purchase_id'),
      );
      return null;
    });
  }
}
