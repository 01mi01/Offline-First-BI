import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/db/app_database.dart';
import '../data/sync/cloud_gateway.dart';
import '../data/sync/supabase_gateway.dart';
import '../data/sync/sync_engine.dart';
import '../data/sync/sync_tables.dart';
import 'audit_provider.dart';
import 'auth_provider.dart';
import 'category_provider.dart';
import 'client_provider.dart';
import 'database_provider.dart';
import 'event_provider.dart';
import 'location_provider.dart';
import 'material_provider.dart';
import 'product_provider.dart';
import 'purchase_provider.dart';
import 'sale_provider.dart';
import 'supplier_provider.dart';
import 'unit_provider.dart';
import 'user_provider.dart';
import 'image_storage_provider.dart';

class SyncStatus {
  final bool network;
  final bool reachable;
  final bool syncing;
  final DateTime? lastSyncAt;
  final int pending;

  const SyncStatus({
    this.network = true,
    this.reachable = true,
    this.syncing = false,
    this.lastSyncAt,
    this.pending = 0,
  });

  bool get online => network && reachable;

  SyncStatus copyWith({
    bool? network,
    bool? reachable,
    bool? syncing,
    DateTime? lastSyncAt,
    int? pending,
  }) => SyncStatus(
    network: network ?? this.network,
    reachable: reachable ?? this.reachable,
    syncing: syncing ?? this.syncing,
    lastSyncAt: lastSyncAt ?? this.lastSyncAt,
    pending: pending ?? this.pending,
  );
}

abstract class NetworkMonitor {
  Future<bool> hasNetwork();

  Stream<bool> get changes;
}

class DeviceNetworkMonitor implements NetworkMonitor {
  final Connectivity _connectivity = Connectivity();

  static bool _connected(List<ConnectivityResult> results) =>
      results.any((r) => r != ConnectivityResult.none);

  @override
  Future<bool> hasNetwork() async =>
      _connected(await _connectivity.checkConnectivity());

  @override
  Stream<bool> get changes =>
      _connectivity.onConnectivityChanged.map(_connected).distinct();
}

Future<SyncStatus> readLocalSyncStatus(AppDatabase db) =>
    db.sensitiveData.runAsSystem(() async {
      final counts = syncedTableNames
          .map((t) => 'SELECT COUNT(*) AS c FROM "$t" WHERE sincronizado = 0')
          .join(' UNION ALL ');
      final pending = await db
          .customSelect('SELECT COALESCE(SUM(c), 0) AS total FROM ($counts)')
          .getSingle();
      final meta = await (db.select(
        db.syncMeta,
      )..where((m) => m.id.equals(1))).getSingleOrNull();
      return SyncStatus(
        pending: pending.read<int>('total'),
        lastSyncAt: meta?.lastSyncAt,
      );
    });

class SyncController extends StateNotifier<SyncStatus> {
  static const Duration defaultChangeDelay = Duration(seconds: 3);
  static const Duration defaultRetryDelay = Duration(seconds: 45);

  final AppDatabase db;
  final SyncEngine? engine;
  final NetworkMonitor? network;
  final void Function()? onPulled;
  final bool Function()? canReload;
  final Duration changeDelay;
  final Duration retryDelay;

  SyncController({
    required this.db,
    this.engine,
    this.network,
    this.onPulled,
    this.canReload,
    this.changeDelay = defaultChangeDelay,
    this.retryDelay = defaultRetryDelay,
  }) : super(const SyncStatus());

  StreamSubscription<bool>? _networkChanges;
  StreamSubscription<Set<TableUpdate>>? _localChanges;
  Timer? _changeTimer;
  Timer? _retryTimer;
  bool _running = false;
  bool _again = false;
  bool _reloadPending = false;
  int _networkEpoch = 0;
  bool _started = false;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    await refreshLocal();
    final monitor = network;
    if (monitor != null) {
      try {
        final connected = await monitor.hasNetwork();
        if (mounted) state = state.copyWith(network: connected);
        _networkChanges = monitor.changes.listen(_onNetwork);
      } catch (_) {}
    }
    _localChanges = db
        .tableUpdates(const TableUpdateQuery.any())
        .listen((_) => _onLocalChange());
    unawaited(syncNow());
  }

  Future<void> refreshLocal() async {
    try {
      final local = await readLocalSyncStatus(db);
      if (!mounted) return;
      state = state.copyWith(
        pending: local.pending,
        lastSyncAt: local.lastSyncAt,
      );
    } catch (_) {}
  }

  void _onNetwork(bool connected) {
    if (!mounted) return;
    _networkEpoch++;
    state = connected
        ? state.copyWith(network: true, reachable: true)
        : state.copyWith(network: false);
    if (connected) {
      _retryTimer?.cancel();
      unawaited(syncNow());
    }
  }

  void _onLocalChange() {
    if (_running) return;
    _changeTimer?.cancel();
    _changeTimer = Timer(changeDelay, () async {
      await refreshLocal();
      if (mounted && state.pending > 0) unawaited(syncNow());
    });
  }

  Future<void> syncNow() async {
    final engine = this.engine;
    if (engine == null || !mounted) return;
    if (_running) {
      _again = true;
      return;
    }
    if (!state.network) return;
    _running = true;
    _retryTimer?.cancel();
    final networkEpochAtStart = _networkEpoch;
    state = state.copyWith(syncing: true);
    try {
      final report = await engine.run();
      if (mounted) state = state.copyWith(reachable: true);
      if (report.pulled > 0) _reloadPending = true;
    } on CloudUnavailableException {
      _reloadPending = true;
      if (mounted) {
        if (networkEpochAtStart == _networkEpoch) {
          state = state.copyWith(reachable: false);
        } else {
          _again = true;
        }
        _retryTimer = Timer(retryDelay, () => unawaited(syncNow()));
      }
    } catch (_) {
      _reloadPending = true;
      if (mounted) state = state.copyWith(reachable: true);
    } finally {
      _running = false;
      reloadIfPending();
      if (mounted) state = state.copyWith(syncing: false);
      await refreshLocal();
      if (_again && mounted) {
        _again = false;
        unawaited(syncNow());
      }
    }
  }

  void reloadIfPending() {
    if (!_reloadPending || !mounted) return;
    if (!(canReload?.call() ?? true)) return;
    _reloadPending = false;
    onPulled?.call();
  }

  void sessionOpened() {
    if (!mounted) return;
    _reloadPending = true;
    if (!_running) reloadIfPending();
  }

  @override
  void dispose() {
    _changeTimer?.cancel();
    _retryTimer?.cancel();
    _networkChanges?.cancel();
    _localChanges?.cancel();
    super.dispose();
  }
}

const SyncCloudConfig syncCloudConfig = SyncCloudConfig(
  url: String.fromEnvironment('SUPABASE_URL'),
  publishableKey: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
  accountEmail: String.fromEnvironment('SYNC_ACCOUNT_EMAIL'),
  accountPassword: String.fromEnvironment('SYNC_ACCOUNT_PASSWORD'),
);

final cloudGatewayProvider = Provider<CloudGateway?>(
  (ref) =>
      syncCloudConfig.isComplete ? SupabaseGateway(syncCloudConfig) : null,
);

final networkMonitorProvider = Provider<NetworkMonitor?>(
  (ref) => DeviceNetworkMonitor(),
);

void reloadSyncedData(Ref ref) {
  void reload(void Function() action) {
    try {
      action();
    } catch (_) {}
  }

  if (ref.exists(categoryProvider)) {
    reload(() => ref.read(categoryProvider.notifier).load());
  }
  if (ref.exists(productProvider)) {
    reload(() => ref.read(productProvider.notifier).load());
  }
  if (ref.exists(materialProvider)) {
    reload(() => ref.read(materialProvider.notifier).load());
  }
  if (ref.exists(unitProvider)) {
    reload(() => ref.read(unitProvider.notifier).load());
  }
  if (ref.exists(clientProvider)) {
    reload(() => ref.read(clientProvider.notifier).load());
  }
  if (ref.exists(supplierProvider)) {
    reload(() => ref.read(supplierProvider.notifier).load());
  }
  if (ref.exists(locationProvider)) {
    reload(() => ref.read(locationProvider.notifier).load());
  }
  if (ref.exists(eventProvider)) {
    reload(() => ref.read(eventProvider.notifier).load());
  }
  if (ref.exists(saleProvider)) {
    reload(() => ref.read(saleProvider.notifier).load());
  }
  if (ref.exists(purchaseProvider)) {
    reload(() => ref.read(purchaseProvider.notifier).load());
  }
  if (ref.exists(userManagementProvider)) {
    reload(() => ref.read(userManagementProvider.notifier).load());
  }
  if (ref.exists(auditEntriesProvider)) ref.invalidate(auditEntriesProvider);
}

final syncControllerProvider =
    StateNotifierProvider<SyncController, SyncStatus>((ref) {
      final db = ref.watch(databaseProvider);
      final cloud = ref.watch(cloudGatewayProvider);
      final images = ref.watch(imageStorageProvider);
      final controller = SyncController(
        db: db,
        engine: cloud == null
            ? null
            : SyncEngine(
                db: db,
                cloud: cloud,
                imagesDirectory: images.imagesDirectory,
              ),
        network: ref.watch(networkMonitorProvider),
        onPulled: () => reloadSyncedData(ref),
        canReload: () => db.sensitiveData.sessionActive,
      );
      ref.listen<int?>(authProvider.select((s) => s.user?.id), (
        previous,
        next,
      ) {
        if (next != null && next != previous) controller.sessionOpened();
      });
      return controller;
    });
