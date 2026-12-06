import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../db/app_database.dart';
import 'cloud_gateway.dart';
import 'global_ids.dart';
import 'sync_tables.dart';

class SyncReport {
  final int pushed;
  final int pulled;
  final int skipped;

  const SyncReport({this.pushed = 0, this.pulled = 0, this.skipped = 0});
}

enum _Outcome { applied, unchanged, unresolved, skipped }

class _Unresolved implements Exception {
  const _Unresolved();
}

class SyncEngine {
  static const int pageSize = 200;
  static const int batchSize = 100;
  static const Duration frameBudget = Duration(milliseconds: 8);
  static const String missingImagesFile = '.missing_images';

  final AppDatabase db;
  final CloudGateway cloud;
  final Future<Directory> Function() imagesDirectory;

  SyncEngine({
    required this.db,
    required this.cloud,
    required this.imagesDirectory,
  });

  int _pushed = 0;
  int _pulled = 0;
  int _skipped = 0;

  Future<SyncReport> run() => db.sensitiveData.runAsSystem(() async {
    _pushed = 0;
    _pulled = 0;
    _skipped = 0;
    await assignGlobalIds(db);
    await cloud.connect();
    if (await _hasPendingSeed()) await _pull();
    await _push();
    await _pull();
    await _downloadMissingImages();
    await _setMeta(lastSyncAt: _nowSeconds());
    return SyncReport(pushed: _pushed, pulled: _pulled, skipped: _skipped);
  });

  static int _nowSeconds() =>
      DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;

  Future<bool> _hasPendingSeed() async {
    for (final table in syncedTableNames) {
      if (table == 'audit_logs') continue;
      final rows = await _rows(
        'SELECT 1 FROM "$table" WHERE sincronizado = 0 AND updated_at <= ? '
        'LIMIT 1',
        [seedUpdatedAt],
      );
      if (rows.isNotEmpty) return true;
    }
    return false;
  }

  Map<String, Object> _columns(String table) => {
    for (final column
        in db.allTables.firstWhere((t) => t.actualTableName == table).$columns)
      column.name: column.type,
  };

  Future<void> _setMeta({bool? applying, int? lastSyncAt}) async {
    await db.customStatement(
      'INSERT INTO sync_meta (id, applying_remote, last_sync_at) '
      'VALUES (1, ?, ?) ON CONFLICT(id) DO UPDATE SET '
      'applying_remote = COALESCE(?, applying_remote), '
      'last_sync_at = COALESCE(?, last_sync_at)',
      [
        applying == true ? 1 : 0,
        lastSyncAt,
        applying == null ? null : (applying ? 1 : 0),
        lastSyncAt,
      ],
    );
  }

  Future<List<Map<String, Object?>>> _rows(
    String sql, [
    List<Object?> args = const [],
  ]) async {
    final rows = await db
        .customSelect(
          sql,
          variables: [for (final arg in args) _variable(arg)],
        )
        .get();
    return [for (final row in rows) Map<String, Object?>.from(row.data)];
  }

  static Variable<Object> _variable(Object? value) {
    if (value == null) return const Variable(null);
    if (value is int) return Variable.withInt(value);
    if (value is double) return Variable.withReal(value);
    if (value is bool) return Variable.withBool(value);
    return Variable.withString(value.toString());
  }

  Object? _toCloud(Object? type, Object? value) {
    if (value == null) return null;
    if (type == DriftSqlType.bool) return value == 1 || value == true;
    if (type == DriftSqlType.dateTime) {
      return DateTime.fromMillisecondsSinceEpoch(
        (value as int) * 1000,
        isUtc: true,
      ).toIso8601String();
    }
    return value;
  }

  Object? _toLocal(Object? type, Object? value) {
    if (value == null) return null;
    if (type == DriftSqlType.bool) return value == true ? 1 : 0;
    if (type == DriftSqlType.dateTime) {
      return DateTime.parse(value as String).millisecondsSinceEpoch ~/ 1000;
    }
    if (type == DriftSqlType.double) {
      return value is String ? double.parse(value) : (value as num).toDouble();
    }
    if (type == DriftSqlType.int) {
      return value is String ? num.parse(value).toInt() : (value as num).toInt();
    }
    return value;
  }

  Future<Map<String, Map<int, String>>> _globalIds() async => {
    for (final table in syncedTableNames) table: await globalIdsOf(db, table),
  };

  Map<String, Object?> _payload(
    String table,
    Map<String, Object?> row,
    Map<String, String> refs,
    Map<String, Map<int, String>> ids,
  ) {
    final types = _columns(table);
    final out = <String, Object?>{'id': row['supabase_id']};
    for (final entry in row.entries) {
      final column = entry.key;
      if (localOnlyColumns.contains(column)) continue;
      final value = entry.value;
      final ref = refs[column];
      if (ref != null) {
        final target = value == null ? null : ids[ref]![value];
        if (value != null && target == null) throw const _Unresolved();
        out[column] = target;
      } else if (table == 'audit_logs' && column == 'record_id') {
        final entity = row['entity_type'];
        out[column] = value is int && entity is String && ids[entity] != null
            ? ids[entity]![value]
            : null;
      } else if (table == 'audit_logs' &&
          (column == 'old_value' || column == 'new_value')) {
        out[column] = value == null ? null : jsonDecode(value as String);
      } else {
        out[column] = _toCloud(types[column], value);
      }
    }
    out['updated_at'] ??= out['created_at'];
    return out;
  }

  Future<void> _push() async {
    for (final spec in syncTables) {
      final items = spec.items;
      final pending = await _rows(
        'SELECT * FROM "${spec.name}" WHERE supabase_id IS NOT NULL AND '
        '(sincronizado = 0${items == null ? '' : ' OR id IN (SELECT ${items.parentKey} FROM "${items.table}" WHERE sincronizado = 0)'}) '
        'ORDER BY id',
      );
      if (pending.isEmpty) continue;
      if (spec.hasImage) await _uploadImages(spec.name, pending);
      final ids = await _globalIds();
      if (items != null) {
        for (final row in pending) {
          await _pushAggregate(spec, items, row, ids);
        }
      } else {
        for (var i = 0; i < pending.length; i += batchSize) {
          final batch = pending.sublist(
            i,
            i + batchSize > pending.length ? pending.length : i + batchSize,
          );
          await _pushBatch(spec, batch, ids);
        }
      }
    }
  }

  Future<void> _pushBatch(
    SyncTable spec,
    List<Map<String, Object?>> rows,
    Map<String, Map<int, String>> ids,
  ) async {
    final sent = <int, Map<String, Object?>>{};
    for (final row in rows) {
      try {
        sent[row['id'] as int] = _payload(spec.name, row, spec.refs, ids);
      } on _Unresolved {
        _skipped++;
      }
    }
    if (sent.isEmpty) return;
    try {
      await cloud.upsert(
        spec.name,
        sent.values.toList(),
        insertOnly: spec.appendOnly,
      );
    } on CloudRejectedException catch (e) {
      if (!e.isDataConflict) rethrow;
      final accepted = <int, Map<String, Object?>>{};
      var remaining = {...sent};
      var progress = true;
      while (remaining.isNotEmpty && progress) {
        progress = false;
        final failed = <int, Map<String, Object?>>{};
        for (final entry in remaining.entries) {
          try {
            await cloud.upsert(
              spec.name,
              [entry.value],
              insertOnly: spec.appendOnly,
            );
            accepted[entry.key] = entry.value;
            progress = true;
          } on CloudRejectedException catch (e) {
            if (!e.isDataConflict) rethrow;
            failed[entry.key] = entry.value;
          }
        }
        remaining = failed;
      }
      _skipped += remaining.length;
      await _markSynced(spec, accepted, ids);
      return;
    }
    await _markSynced(spec, sent, ids);
  }

  Future<void> _markSynced(
    SyncTable spec,
    Map<int, Map<String, Object?>> sent,
    Map<String, Map<int, String>> ids,
  ) async {
    if (sent.isEmpty) return;
    await db.transaction(() async {
      final budget = Stopwatch()..start();
      for (final entry in sent.entries) {
        if (budget.elapsed > frameBudget) {
          await Future<void>.delayed(Duration.zero);
          budget.reset();
        }
        final current = await _rows(
          'SELECT * FROM "${spec.name}" WHERE id = ?',
          [entry.key],
        );
        if (current.isEmpty) continue;
        final Map<String, Object?> now;
        try {
          now = _payload(spec.name, current.first, spec.refs, ids);
        } on _Unresolved {
          continue;
        }
        if (jsonEncode(now) != jsonEncode(entry.value)) continue;
        await db.customStatement(
          'UPDATE "${spec.name}" SET sincronizado = 1 WHERE id = ?',
          [entry.key],
        );
        _pushed++;
      }
    });
  }

  Future<List<Map<String, Object?>>> _itemsOf(
    SyncItems items,
    int parentId,
  ) => _rows(
    'SELECT * FROM "${items.table}" WHERE ${items.parentKey} = ? ORDER BY id',
    [parentId],
  );

  Future<String> _aggregatePayload(
    SyncTable spec,
    SyncItems items,
    Map<String, Object?> row,
    Map<String, Map<int, String>> ids,
  ) async {
    final parent = _payload(spec.name, row, spec.refs, ids);
    final lines = [
      for (final item in await _itemsOf(items, row['id'] as int))
        _payload(items.table, item, {
          ...items.refs,
          items.parentKey: spec.name,
        }, ids),
    ];
    return jsonEncode({'parent': parent, 'items': lines});
  }

  Future<void> _pushAggregate(
    SyncTable spec,
    SyncItems items,
    Map<String, Object?> row,
    Map<String, Map<int, String>> ids,
  ) async {
    final id = row['id'] as int;
    final String sent;
    try {
      sent = await _aggregatePayload(spec, items, row, ids);
    } on _Unresolved {
      _skipped++;
      return;
    }
    final decoded = jsonDecode(sent) as Map<String, Object?>;
    try {
      await cloud.pushAggregate(
        spec.pushFunction!,
        spec.pushArgument!,
        decoded['parent'] as Map<String, Object?>,
        [
          for (final item in decoded['items'] as List)
            item as Map<String, Object?>,
        ],
      );
    } on CloudRejectedException catch (e) {
      if (!e.isDataConflict) rethrow;
      _skipped++;
      return;
    }
    await db.transaction(() async {
      final current = await _rows(
        'SELECT * FROM "${spec.name}" WHERE id = ?',
        [id],
      );
      if (current.isEmpty) return;
      final String now;
      try {
        now = await _aggregatePayload(spec, items, current.first, ids);
      } on _Unresolved {
        return;
      }
      if (now != sent) return;
      await db.customStatement(
        'UPDATE "${spec.name}" SET sincronizado = 1 WHERE id = ?',
        [id],
      );
      await db.customStatement(
        'UPDATE "${items.table}" SET sincronizado = 1 '
        'WHERE ${items.parentKey} = ?',
        [id],
      );
      _pushed++;
    });
  }

  String _imageKey(String table, String path) =>
      '$table/${p.basename(path)}';

  Future<void> _uploadImages(
    String table,
    List<Map<String, Object?>> rows,
  ) async {
    for (final row in rows) {
      final image = row['image'] as String?;
      final current = row['image_key'] as String?;
      final id = row['id'] as int;
      if (image == null || image.isEmpty) {
        if (current != null) {
          await db.customStatement(
            'UPDATE "$table" SET image_key = NULL WHERE id = ?',
            [id],
          );
          row['image_key'] = null;
        }
        continue;
      }
      final key = _imageKey(table, image);
      if (current == key) continue;
      final file = File(image);
      if (!await file.exists()) continue;
      await cloud.uploadImage(key, await file.readAsBytes());
      await db.customStatement(
        'UPDATE "$table" SET image_key = ? WHERE id = ?',
        [key, id],
      );
      row['image_key'] = key;
    }
  }

  Future<CloudCursor?> _cursor(String table) async {
    final rows = await _rows(
      'SELECT synced_at, record_id FROM sync_cursors WHERE entity = ?',
      [table],
    );
    if (rows.isEmpty) return null;
    return CloudCursor(
      _normalized(rows.first['synced_at']),
      rows.first['record_id'] as String,
    );
  }

  static String _normalized(Object? syncedAt) =>
      DateTime.parse(syncedAt as String).toUtc().toIso8601String();

  Future<void> _pull() async {
    for (final spec in syncTables) {
      var after = await _cursor(spec.name);
      while (true) {
        final page = await cloud.pull(
          spec.name,
          after: after,
          itemsTable: spec.items?.table,
          limit: pageSize,
        );
        if (page.isEmpty) break;
        final processed = await _applyPage(spec, page);
        if (processed < page.length) break;
        final last = page.last;
        after = CloudCursor(_normalized(last['synced_at']), last['id'] as String);
        if (page.length < pageSize) break;
      }
    }
  }

  Future<Map<String, int>> _localIds(String table) async {
    final rows = await _rows(
      'SELECT id, supabase_id FROM "$table" WHERE supabase_id IS NOT NULL',
    );
    return {
      for (final row in rows)
        row['supabase_id'] as String: row['id'] as int,
    };
  }

  Future<int> _applyPage(
    SyncTable spec,
    List<Map<String, Object?>> page,
  ) async {
    final directory = spec.hasImage ? (await imagesDirectory()).path : null;
    return db.transaction(() async {
      await _setMeta(applying: true);
      final refTables = {
        ...spec.refs.values,
        ...?spec.items?.refs.values,
        if (spec.appendOnly) ...syncedTableNames,
      };
      final reverse = {
        for (final table in refTables) table: await _localIds(table),
      };
      var processed = 0;
      final budget = Stopwatch()..start();
      for (final remote in page) {
        if (budget.elapsed > frameBudget) {
          await Future<void>.delayed(Duration.zero);
          budget.reset();
        }
        final outcome = await _applyRow(spec, remote, reverse, directory);
        if (outcome == _Outcome.unresolved) break;
        if (outcome == _Outcome.applied) _pulled++;
        if (outcome == _Outcome.skipped) _skipped++;
        processed++;
      }
      if (processed > 0) {
        final last = page[processed - 1];
        await db.customStatement(
          'INSERT INTO sync_cursors (entity, synced_at, record_id) '
          'VALUES (?, ?, ?) ON CONFLICT(entity) DO UPDATE SET '
          'synced_at = excluded.synced_at, record_id = excluded.record_id',
          [spec.name, _normalized(last['synced_at']), last['id']],
        );
      }
      await _setMeta(applying: false);
      return processed;
    });
  }

  Map<String, Object?> _localValues(
    String table,
    Map<String, Object?> remote,
    Map<String, String> refs,
    Map<String, Map<String, int>> reverse,
    String? imagesPath,
  ) {
    final types = _columns(table);
    final values = <String, Object?>{};
    for (final entry in types.entries) {
      final column = entry.key;
      if (localOnlyColumns.contains(column)) continue;
      if (!remote.containsKey(column)) continue;
      final value = remote[column];
      final ref = refs[column];
      if (ref != null) {
        final target = value == null ? null : reverse[ref]![value];
        if (value != null && target == null) throw const _Unresolved();
        values[column] = target;
      } else if (table == 'audit_logs' && column == 'record_id') {
        final entity = remote['entity_type'];
        values[column] = value is String && reverse[entity] != null
            ? reverse[entity]![value]
            : null;
      } else if (table == 'audit_logs' &&
          (column == 'old_value' || column == 'new_value')) {
        values[column] = value == null
            ? null
            : value is String
            ? value
            : jsonEncode(value);
      } else {
        values[column] = _toLocal(entry.value, value);
      }
    }
    if (imagesPath != null) {
      final key = remote['image_key'] as String?;
      values['image'] = key == null
          ? null
          : p.join(imagesPath, p.basename(key));
    }
    return values;
  }

  static bool _same(Map<String, Object?> local, Map<String, Object?> values) {
    for (final entry in values.entries) {
      final a = local[entry.key];
      final b = entry.value;
      if (a is num && b is num) {
        if (a.toDouble() != b.toDouble()) return false;
      } else if (a != b) {
        return false;
      }
    }
    return true;
  }

  Future<_Outcome> _applyRow(
    SyncTable spec,
    Map<String, Object?> remote,
    Map<String, Map<String, int>> reverse,
    String? imagesPath,
  ) async {
    final table = spec.name;
    final globalId = remote['id'] as String;
    final items = spec.items;
    final Map<String, Object?> values;
    final List<(String, Map<String, Object?>)> lines;
    try {
      values = _localValues(table, remote, spec.refs, reverse, imagesPath);
      lines = [
        if (items != null)
          for (final item in (remote[items.table] as List? ?? const []))
            (
              (item as Map)['id'] as String,
              _localValues(
                items.table,
                Map<String, Object?>.from(item)..remove(items.parentKey),
                items.refs,
                reverse,
                null,
              ),
            ),
      ];
    } on _Unresolved {
      return _Outcome.unresolved;
    }

    var local = (await _rows(
      'SELECT * FROM "$table" WHERE supabase_id = ?',
      [globalId],
    )).firstOrNull;
    if (local == null && spec.pairKey.isNotEmpty) {
      local = (await _rows(
        'SELECT * FROM "$table" WHERE '
        '${spec.pairKey.map((c) => '$c = ?').join(' AND ')}',
        [for (final c in spec.pairKey) values[c]],
      )).firstOrNull;
      if (local != null) {
        await db.customStatement(
          'UPDATE "$table" SET supabase_id = ? WHERE id = ?',
          [globalId, local['id']],
        );
      }
    }

    final remoteUpdated = values['updated_at'] as int? ?? 0;
    if (local != null) {
      if (spec.appendOnly) return _Outcome.unchanged;
      final pending = local['sincronizado'] == 0;
      final localUpdated = local['updated_at'] as int? ?? 0;
      final wins = pending
          ? remoteUpdated > localUpdated || isSeedVersion(localUpdated)
          : remoteUpdated >= localUpdated;
      if (!wins) return _Outcome.unchanged;
      final localId = local['id'] as int;
      if (!pending &&
          _same(local, values) &&
          await _sameItems(items, localId, lines)) {
        return _Outcome.unchanged;
      }
      final written = await _write(
        spec,
        values,
        globalId: globalId,
        localId: localId,
        remoteUpdated: remoteUpdated,
      );
      if (written == null) return _Outcome.skipped;
      await _replaceItems(items, localId, lines);
      return _Outcome.applied;
    }

    final localId = await _write(
      spec,
      values,
      globalId: globalId,
      remoteUpdated: remoteUpdated,
    );
    if (localId == null) return _Outcome.skipped;
    await _replaceItems(items, localId, lines);
    return _Outcome.applied;
  }

  Future<bool> _sameItems(
    SyncItems? items,
    int parentId,
    List<(String, Map<String, Object?>)> lines,
  ) async {
    if (items == null) return true;
    final current = {
      for (final row in await _itemsOf(items, parentId))
        row['supabase_id']: row,
    };
    if (current.length != lines.length) return false;
    for (final (id, values) in lines) {
      final row = current[id];
      if (row == null) return false;
      if (!_same(row, {...values, items.parentKey: parentId})) return false;
    }
    return true;
  }

  Future<void> _replaceItems(
    SyncItems? items,
    int parentId,
    List<(String, Map<String, Object?>)> lines,
  ) async {
    if (items == null) return;
    await db.customStatement(
      'DELETE FROM "${items.table}" WHERE ${items.parentKey} = ?',
      [parentId],
    );
    for (final (id, values) in lines) {
      final row = {
        ...values,
        items.parentKey: parentId,
        'supabase_id': id,
        'sincronizado': 1,
      };
      await db.customStatement(
        'INSERT INTO "${items.table}" (${row.keys.join(', ')}) '
        'VALUES (${List.filled(row.length, '?').join(', ')})',
        row.values.toList(),
      );
    }
  }

  static bool _isUniqueViolation(Object error) =>
      error.toString().contains('UNIQUE constraint failed');

  Future<int?> _write(
    SyncTable spec,
    Map<String, Object?> values, {
    required String globalId,
    int? localId,
    required int remoteUpdated,
  }) async {
    final table = spec.name;
    Future<void> run(Map<String, Object?> row) async {
      if (localId == null) {
        final full = {...row, 'supabase_id': globalId};
        await db.customStatement(
          'INSERT INTO "$table" (${full.keys.join(', ')}) '
          'VALUES (${List.filled(full.length, '?').join(', ')})',
          full.values.toList(),
        );
      } else {
        await db.customStatement(
          'UPDATE "$table" SET ${row.keys.map((c) => '$c = ?').join(', ')} '
          'WHERE id = ?',
          [...row.values, localId],
        );
      }
    }

    try {
      await run({...values, 'sincronizado': 1});
    } catch (error) {
      if (!_isUniqueViolation(error) || spec.uniqueText.isEmpty) {
        if (_isUniqueViolation(error)) return null;
        rethrow;
      }
      final renamed = {...values};
      for (final column in spec.uniqueText) {
        final value = values[column];
        if (value is! String) continue;
        renamed[column] = await _freeValue(table, column, value, localId);
      }
      renamed['sincronizado'] = 0;
      renamed['updated_at'] = remoteUpdated + 1 > _nowSeconds()
          ? remoteUpdated + 1
          : _nowSeconds();
      try {
        await run(renamed);
      } catch (error) {
        if (_isUniqueViolation(error)) return null;
        rethrow;
      }
    }
    if (localId != null) return localId;
    final row = await _rows(
      'SELECT id FROM "$table" WHERE supabase_id = ?',
      [globalId],
    );
    return row.first['id'] as int;
  }

  Future<String> _freeValue(
    String table,
    String column,
    String value,
    int? localId,
  ) async {
    Future<bool> taken(String candidate) async => (await _rows(
      'SELECT id FROM "$table" WHERE $column = ? AND id IS NOT ?',
      [candidate, localId],
    )).isNotEmpty;

    if (!await taken(value)) return value;
    var suffix = 2;
    while (await taken('$value ($suffix)')) {
      suffix++;
    }
    return '$value ($suffix)';
  }

  Future<File> _missingImagesFile() async =>
      File(p.join((await imagesDirectory()).path, missingImagesFile));

  Future<Set<String>> missingImageKeys() async {
    try {
      final file = await _missingImagesFile();
      if (!await file.exists()) return {};
      final decoded = jsonDecode(await file.readAsString());
      return {for (final key in decoded as List) key as String};
    } catch (_) {
      return {};
    }
  }

  Future<void> _downloadMissingImages() async {
    final missing = await missingImageKeys();
    var changed = false;
    for (final spec in syncTables.where((t) => t.hasImage)) {
      final rows = await _rows(
        'SELECT image, image_key FROM "${spec.name}" '
        'WHERE image IS NOT NULL AND image_key IS NOT NULL',
      );
      for (final row in rows) {
        final key = row['image_key'] as String;
        if (missing.contains(key)) continue;
        final file = File(row['image'] as String);
        if (await file.exists()) continue;
        final bytes = await cloud.downloadImage(key);
        if (bytes == null) {
          missing.add(key);
          changed = true;
          continue;
        }
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes, flush: true);
      }
    }
    if (!changed) return;
    final file = await _missingImagesFile();
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(missing.toList()..sort()), flush: true);
  }
}
