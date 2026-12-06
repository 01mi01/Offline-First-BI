import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../db/app_database.dart';
import 'sync_tables.dart';

final Random _random = Random.secure();

const String _namespace = 'empiric.offline_first_bi';

String _format(List<int> bytes) {
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

String randomGlobalId() {
  final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  return _format(bytes);
}

String fixedGlobalId(String key) {
  final bytes = sha1
      .convert(utf8.encode('$_namespace/$key'))
      .bytes
      .sublist(0, 16);
  bytes[6] = (bytes[6] & 0x0f) | 0x50;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  return _format(bytes);
}

String seedGlobalId(String table, int id) => fixedGlobalId('seed/$table/$id');

const int seedUpdatedAt = 946684800;

bool isSeedVersion(Object? updatedAt) =>
    updatedAt is int && updatedAt <= seedUpdatedAt;

Future<void> markSeedVersion(AppDatabase db) async {
  for (final table in syncedTableNames) {
    if (table == 'audit_logs') continue;
    await db.customStatement(
      'UPDATE "$table" SET updated_at = ? WHERE sincronizado = 0',
      [seedUpdatedAt],
    );
  }
}

Future<Map<int, String>> globalIdsOf(AppDatabase db, String table) async {
  final rows = await db
      .customSelect(
        'SELECT id, supabase_id FROM "$table" WHERE supabase_id IS NOT NULL',
      )
      .get();
  return {
    for (final row in rows)
      row.read<int>('id'): row.read<String>('supabase_id'),
  };
}

Future<int> assignGlobalIds(AppDatabase db, {bool seed = false}) {
  return db.sensitiveData.runAsSystem(
    () => db.transaction(() async {
      var assigned = 0;
      final known = <String, Map<int, String>>{};
      Future<Map<int, String>> idsOf(String table) async =>
          known[table] ??= await globalIdsOf(db, table);

      Future<void> assign(
        String table, {
        GlobalIdSource source = GlobalIdSource.random,
        Map<String, String> refs = const {},
        List<String> pairKey = const [],
        String? defaultName,
      }) async {
        final rows = await db
            .customSelect(
              'SELECT * FROM "$table" WHERE supabase_id IS NULL ORDER BY id',
            )
            .get();
        if (rows.isEmpty) return;
        final ids = await idsOf(table);
        for (final row in rows) {
          final data = row.data;
          final id = data['id'] as int;
          String? globalId;
          switch (source) {
            case GlobalIdSource.name:
              globalId = fixedGlobalId('$table/${data['name']}');
            case GlobalIdSource.pair:
              final parts = <String>[];
              for (final column in pairKey) {
                final parent = (await idsOf(refs[column]!))[data[column]];
                if (parent == null) break;
                parts.add(parent);
              }
              if (parts.length == pairKey.length) {
                globalId = fixedGlobalId('$table/${parts.join('/')}');
              }
            case GlobalIdSource.random:
              if (defaultName != null && data['name'] == defaultName) {
                globalId = fixedGlobalId('$table/$defaultName');
              } else {
                globalId = seed ? seedGlobalId(table, id) : randomGlobalId();
              }
          }
          if (globalId == null) continue;
          await db.customStatement(
            'UPDATE "$table" SET supabase_id = ? WHERE id = ?',
            [globalId, id],
          );
          ids[id] = globalId;
          assigned++;
        }
      }

      for (final table in syncTables) {
        await assign(
          table.name,
          source: table.idSource,
          refs: table.refs,
          pairKey: table.pairKey,
          defaultName: table.defaultName,
        );
        final items = table.items;
        if (items != null) await assign(items.table);
      }
      if (seed) await markSeedVersion(db);
      return assigned;
    }),
  );
}
