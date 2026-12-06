import 'dart:convert';
import 'dart:typed_data';

import 'package:offline_first_bi/data/sync/cloud_gateway.dart';
import 'package:offline_first_bi/data/sync/sync_tables.dart';

class FakeCloud implements CloudGateway {
  final Map<String, Map<String, Map<String, Object?>>> tables = {};
  final Map<String, Uint8List> images = {};
  DateTime clock = DateTime.utc(2026, 1, 1);
  int calls = 0;
  int pulledRows = 0;
  int? failAfterCalls;
  bool offline = false;
  CloudRejectedException? rejectWith;
  Future<void> Function()? beforePull;
  final List<String> downloadRequests = [];

  Map<String, Map<String, Object?>> table(String name) =>
      tables.putIfAbsent(name, () => {});

  List<Map<String, Object?>> rows(String name) => table(name).values.toList();

  void _request() {
    if (offline) throw const CloudUnavailableException('offline');
    final reject = rejectWith;
    if (reject != null) throw reject;
    calls++;
    final limit = failAfterCalls;
    if (limit != null && calls > limit) {
      offline = true;
      throw const CloudUnavailableException('connection lost');
    }
  }

  String _tick() {
    clock = clock.add(const Duration(microseconds: 1));
    return clock.toIso8601String();
  }

  static DateTime _time(Object? value) =>
      DateTime.parse(value as String).toUtc();

  static String _seconds(DateTime value) => DateTime.fromMillisecondsSinceEpoch(
    value.millisecondsSinceEpoch ~/ 1000 * 1000,
    isUtc: true,
  ).toIso8601String();

  SyncTable? _spec(String name) {
    for (final spec in syncTables) {
      if (spec.name == name) return spec;
    }
    return null;
  }

  void _checkUnique(String name, Map<String, Object?> row) {
    final spec = _spec(name);
    if (spec == null) return;
    final keys = [
      for (final column in spec.uniqueText) [column],
      if (spec.pairKey.isNotEmpty)
        name == 'user_roles' ? ['user_id', 'role_id'] : spec.pairKey,
    ];
    for (final key in keys) {
      for (final other in table(name).values) {
        if (other['id'] == row['id']) continue;
        if (key.every((c) => other[c] == row[c])) {
          throw const CloudRejectedException('duplicate key', code: '23505');
        }
      }
    }
  }

  bool _write(String name, Map<String, Object?> incoming, {bool appendOnly = false}) {
    final row = jsonDecode(jsonEncode(incoming)) as Map<String, Object?>;
    final existing = table(name)[row['id']];
    row['updated_at'] = _seconds(
      row['updated_at'] == null ? DateTime.now().toUtc() : _time(row['updated_at']),
    );
    if (existing != null) {
      if (appendOnly) return false;
      final merged = {...existing, ...row};
      final oldTime = _time(existing['updated_at']);
      final newTime = _time(merged['updated_at']);
      if (newTime.isBefore(oldTime)) return false;
      if (newTime == oldTime) {
        final a = {...existing}..remove('synced_at');
        final b = {...merged}..remove('synced_at');
        if (jsonEncode(a) != jsonEncode(b)) {
          final now = DateTime.now().toUtc();
          final bumped = oldTime.add(const Duration(seconds: 1));
          merged['updated_at'] = _seconds(now.isAfter(bumped) ? now : bumped);
        }
      }
      _checkUnique(name, merged);
      merged['synced_at'] = _tick();
      table(name)[row['id'] as String] = merged;
      return true;
    }
    _checkUnique(name, row);
    row['synced_at'] = _tick();
    table(name)[row['id'] as String] = row;
    return true;
  }

  @override
  Future<void> connect() async => _request();

  @override
  Future<void> upsert(
    String table,
    List<Map<String, Object?>> rows, {
    bool insertOnly = false,
  }) async {
    _request();
    final backup = jsonDecode(jsonEncode(this.table(table))) as Map;
    try {
      for (final row in rows) {
        _write(table, row, appendOnly: insertOnly);
      }
    } on CloudRejectedException {
      tables[table] = {
        for (final e in backup.entries)
          e.key as String: Map<String, Object?>.from(e.value as Map),
      };
      rethrow;
    }
  }

  @override
  Future<bool> pushAggregate(
    String function,
    String parentArgument,
    Map<String, Object?> parent,
    List<Map<String, Object?>> items,
  ) async {
    _request();
    final spec = syncTables.firstWhere((t) => t.pushFunction == function);
    final itemSpec = spec.items!;
    if (!_write(spec.name, parent)) return false;
    final ids = {for (final item in items) item['id']};
    for (final row in table(itemSpec.table).values) {
      if (row[itemSpec.parentKey] == parent['id'] &&
          row['is_removed'] != true &&
          !ids.contains(row['id'])) {
        row['is_removed'] = true;
        row['synced_at'] = _tick();
      }
    }
    for (final item in items) {
      _write(itemSpec.table, {
        ...item,
        itemSpec.parentKey: parent['id'],
        'is_removed': false,
      });
    }
    return true;
  }

  @override
  Future<List<Map<String, Object?>>> pull(
    String table, {
    CloudCursor? after,
    String? itemsTable,
    required int limit,
  }) async {
    await beforePull?.call();
    _request();
    final spec = _spec(table);
    final sorted = this.table(table).values.toList()
      ..sort((a, b) {
        final byTime = _time(a['synced_at']).compareTo(_time(b['synced_at']));
        return byTime != 0
            ? byTime
            : (a['id'] as String).compareTo(b['id'] as String);
      });
    final result = <Map<String, Object?>>[];
    for (final row in sorted) {
      if (after != null) {
        final time = _time(row['synced_at']);
        final cursor = _time(after.syncedAt);
        final later =
            time.isAfter(cursor) ||
            (time == cursor &&
                (row['id'] as String).compareTo(after.recordId) > 0);
        if (!later) continue;
      }
      final copy = jsonDecode(jsonEncode(row)) as Map<String, Object?>;
      if (itemsTable != null) {
        copy[itemsTable] = [
          for (final item in this.table(itemsTable).values)
            if (item[spec!.items!.parentKey] == row['id'] &&
                item['is_removed'] != true)
              jsonDecode(jsonEncode(item)),
        ];
      }
      result.add(copy);
      if (result.length == limit) break;
    }
    pulledRows += result.length;
    return result;
  }

  @override
  Future<void> uploadImage(String key, Uint8List bytes) async {
    _request();
    images.putIfAbsent(key, () => bytes);
  }

  @override
  Future<Uint8List?> downloadImage(String key) async {
    _request();
    downloadRequests.add(key);
    return images[key];
  }
}
