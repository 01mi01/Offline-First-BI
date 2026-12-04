import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/data/sync/sync_engine.dart';
import 'package:offline_first_bi/data/sync/sync_tables.dart';

import 'fake_cloud.dart';

class SyncDevice {
  final AppDatabase db;
  final SyncEngine engine;
  final Directory images;

  SyncDevice(this.db, this.engine, this.images);

  static Future<SyncDevice> create(FakeCloud cloud, Directory root) async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final db = AppDatabase.guarded(NativeDatabase.memory());
    final images = await Directory(
      '${root.path}${Platform.pathSeparator}images',
    ).create(recursive: true);
    final engine = SyncEngine(
      db: db,
      cloud: cloud,
      imagesDirectory: () async => images,
    );
    await db.customSelect('SELECT 1').get();
    return SyncDevice(db, engine, images);
  }

  Future<T> system<T>(Future<T> Function() action) =>
      db.sensitiveData.runAsSystem(action);

  Future<List<Map<String, Object?>>> rows(String sql, [List<Object?> args = const []]) =>
      system(() async {
        final result = await db
            .customSelect(
              sql,
              variables: [
                for (final arg in args)
                  arg is int
                      ? Variable.withInt(arg)
                      : Variable.withString(arg.toString()),
              ],
            )
            .get();
        return [for (final row in result) row.data];
      });

  Future<int> pending() => system(() async {
    var total = 0;
    for (final table in syncedTableNames) {
      final row = await db
          .customSelect(
            'SELECT COUNT(*) AS c FROM "$table" WHERE sincronizado = 0',
          )
          .getSingle();
      total += row.read<int>('c');
    }
    return total;
  });

  Future<void> setUpdatedAt(String table, int id, DateTime at) =>
      db.customStatement(
        'UPDATE "$table" SET updated_at = ? WHERE id = ?',
        [at.millisecondsSinceEpoch ~/ 1000, id],
      );

  Future<void> close() => db.close();
}
