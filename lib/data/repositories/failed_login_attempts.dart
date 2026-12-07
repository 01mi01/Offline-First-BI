import '../db/app_database.dart';

const int maxFailedLoginAttempts = 5;

enum AttemptKind { password, code }

abstract class AttemptStore {
  Future<Map<String, int>> readAll(AttemptKind kind);
  Future<void> write(AttemptKind kind, String username, int count);
}

class DatabaseAttemptStore implements AttemptStore {
  final AppDatabase database;

  const DatabaseAttemptStore(this.database);

  static String _column(AttemptKind kind) =>
      kind == AttemptKind.password ? 'password_failures' : 'code_failures';

  @override
  Future<Map<String, int>> readAll(AttemptKind kind) async {
    final column = _column(kind);
    final rows = await database
        .customSelect(
          'SELECT username, $column AS count FROM login_attempts '
          'WHERE $column > 0',
        )
        .get();
    return {
      for (final row in rows)
        row.read<String>('username'): row.read<int>('count'),
    };
  }

  @override
  Future<void> write(AttemptKind kind, String username, int count) async {
    final column = _column(kind);
    await database.customStatement(
      'INSERT INTO login_attempts (username, $column) VALUES (?, ?) '
      'ON CONFLICT(username) DO UPDATE SET $column = excluded.$column',
      [username, count],
    );
    await database.customStatement(
      'DELETE FROM login_attempts WHERE username = ? '
      'AND password_failures = 0 AND code_failures = 0',
      [username],
    );
  }
}

class FailedLoginAttempts {
  final AttemptStore? store;
  final AttemptKind kind;
  final Map<String, int> _counts = {};
  Future<void>? _loading;

  FailedLoginAttempts({this.store, this.kind = AttemptKind.password});

  Future<void> load() => _loading ??= _read();

  Future<void> _read() async {
    final source = store;
    if (source == null) return;
    try {
      final stored = await source.readAll(kind);
      for (final entry in stored.entries) {
        _counts[entry.key] = entry.value;
      }
    } catch (_) {}
  }

  Future<void> _save(String username) async {
    final target = store;
    if (target == null) return;
    try {
      await target.write(kind, username, countFor(username));
    } catch (_) {}
  }

  int countFor(String username) => _counts[username] ?? 0;

  Future<int> registerFailure(String username) async {
    await load();
    final count = countFor(username) + 1;
    _counts[username] = count;
    await _save(username);
    return count;
  }

  Future<void> reset(String username) async {
    await load();
    if (_counts.remove(username) == null) return;
    await _save(username);
  }
}
