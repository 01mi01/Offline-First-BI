import 'dart:typed_data';

class CloudUnavailableException implements Exception {
  final Object? cause;

  const CloudUnavailableException([this.cause]);

  @override
  String toString() => 'CloudUnavailableException: $cause';
}

class CloudRejectedException implements Exception {
  final String? code;
  final String message;
  final bool auth;

  const CloudRejectedException(this.message, {this.code, this.auth = false});

  bool get isDataConflict =>
      code != null && (code!.startsWith('23') || code!.startsWith('22'));

  bool get isAccessDenied =>
      auth || code == 'PGRST301' || code == 'PGRST302' || code == '401';

  bool get isPermissionDenied => code == '42501' || code == '403';

  @override
  String toString() => 'CloudRejectedException($code): $message';
}

class CloudCursor {
  final String syncedAt;
  final String recordId;

  const CloudCursor(this.syncedAt, this.recordId);
}

abstract class CloudGateway {
  Future<void> connect();

  Future<void> upsert(
    String table,
    List<Map<String, Object?>> rows, {
    bool insertOnly = false,
  });

  Future<bool> pushAggregate(
    String function,
    String parentArgument,
    Map<String, Object?> parent,
    List<Map<String, Object?>> items,
  );

  Future<List<Map<String, Object?>>> pull(
    String table, {
    CloudCursor? after,
    String? itemsTable,
    required int limit,
  });

  Future<void> uploadImage(String key, Uint8List bytes);

  Future<Uint8List?> downloadImage(String key);
}
