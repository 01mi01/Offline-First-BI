import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase/supabase.dart';

import 'cloud_gateway.dart';

class SyncCloudConfig {
  final String url;
  final String publishableKey;
  final String accountEmail;
  final String accountPassword;

  const SyncCloudConfig({
    required this.url,
    required this.publishableKey,
    required this.accountEmail,
    required this.accountPassword,
  });

  bool get isComplete =>
      url.startsWith('https://') &&
      publishableKey.isNotEmpty &&
      accountEmail.isNotEmpty &&
      accountPassword.isNotEmpty;
}

class SupabaseGateway implements CloudGateway {
  static const String bucket = 'images';
  static const Duration requestTimeout = Duration(seconds: 30);

  final SyncCloudConfig config;
  final SupabaseClient _client;

  SupabaseGateway(this.config)
    : _client = SupabaseClient(
        config.url,
        config.publishableKey,
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );

  Future<T> _call<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(requestTimeout);
    } on SocketException catch (e) {
      throw CloudUnavailableException(e);
    } on TimeoutException catch (e) {
      throw CloudUnavailableException(e);
    } on HandshakeException catch (e) {
      throw CloudUnavailableException(e);
    } on http.ClientException catch (e) {
      throw CloudUnavailableException(e);
    } on AuthRetryableFetchException catch (e) {
      throw CloudUnavailableException(e);
    } on AuthException catch (e) {
      throw CloudRejectedException(
        e.message,
        code: e.code ?? e.statusCode,
        auth: true,
      );
    } on PostgrestException catch (e) {
      throw CloudRejectedException(e.message, code: e.code);
    } on StorageException catch (e) {
      throw CloudRejectedException(e.message, code: e.statusCode);
    }
  }

  @override
  Future<void> connect() async {
    final session = _client.auth.currentSession;
    if (session != null && !session.isExpired) return;
    await _call(
      () => _client.auth.signInWithPassword(
        email: config.accountEmail,
        password: config.accountPassword,
      ),
    );
  }

  @override
  Future<void> upsert(
    String table,
    List<Map<String, Object?>> rows, {
    bool insertOnly = false,
  }) async {
    if (rows.isEmpty) return;
    await _call(
      () => _client
          .from(table)
          .upsert(rows, onConflict: 'id', ignoreDuplicates: insertOnly),
    );
  }

  @override
  Future<bool> pushAggregate(
    String function,
    String parentArgument,
    Map<String, Object?> parent,
    List<Map<String, Object?>> items,
  ) async {
    final result = await _call(
      () => _client.rpc(
        function,
        params: {parentArgument: parent, 'p_items': items},
      ),
    );
    return result == true;
  }

  @override
  Future<List<Map<String, Object?>>> pull(
    String table, {
    CloudCursor? after,
    String? itemsTable,
    required int limit,
  }) async {
    var query = _client
        .from(table)
        .select(itemsTable == null ? '*' : '*, $itemsTable(*)');
    if (itemsTable != null) {
      query = query.eq('$itemsTable.is_removed', false);
    }
    if (after != null) {
      query = query.or(
        'synced_at.gt."${after.syncedAt}",'
        'and(synced_at.eq."${after.syncedAt}",id.gt.${after.recordId})',
      );
    }
    final rows = await _call(
      () => query
          .order('synced_at', ascending: true)
          .order('id', ascending: true)
          .limit(limit),
    );
    return [for (final row in rows) Map<String, Object?>.from(row)];
  }

  @override
  Future<void> uploadImage(String key, Uint8List bytes) async {
    try {
      await _call(
        () => _client.storage
            .from(bucket)
            .uploadBinary(
              key,
              bytes,
              fileOptions: FileOptions(contentType: _contentType(key)),
            ),
      );
    } on CloudRejectedException catch (e) {
      if (e.code == '409' || e.message.toLowerCase().contains('exists')) {
        return;
      }
      rethrow;
    }
  }

  @override
  Future<Uint8List?> downloadImage(String key) async {
    try {
      return await _call(() => _client.storage.from(bucket).download(key));
    } on CloudRejectedException catch (e) {
      if (e.code == '404' || e.code == '400') return null;
      rethrow;
    }
  }

  static String _contentType(String key) {
    final lower = key.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.heic')) return 'image/heic';
    return 'image/jpeg';
  }
}
