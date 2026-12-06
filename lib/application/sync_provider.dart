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

enum SyncProblem { access, permission, rejected, conflict, unexpected }

enum SyncOutcome { synced, offline, failed, unavailable }

SyncProblem syncProblemOf(Object error) {
  if (error is CloudRejectedException) {
    if (error.isAccessDenied) return SyncProblem.access;
    if (error.isPermissionDenied) return SyncProblem.permission;
    if (error.isDataConflict) return SyncProblem.conflict;
    return SyncProblem.rejected;
  }
  return SyncProblem.unexpected;
}

class SyncStatus {
  final bool network;
  final bool reachable;
  final bool syncing;
  final DateTime? lastSyncAt;
  final int pending;
  final SyncProblem? problem;
  final DateTime? problemSince;
  final DateTime? problemAt;

  const SyncStatus({
    this.network = true,
    this.reachable = true,
    this.syncing = false,
    this.lastSyncAt,
    this.pending = 0,
    this.problem,
    this.problemSince,
    this.problemAt,
  });

  bool get online => network && reachable;

  bool get failed => problem != null;

  SyncStatus copyWith({
    bool? network,
    bool? reachable,
    bool? syncing,
    DateTime? lastSyncAt,
    int? pending,
    SyncProblem? problem,
    DateTime? problemSince,
    DateTime? problemAt,
    bool clearProblem = false,
  }) => SyncStatus(
    network: network ?? this.network,
    reachable: reachable ?? this.reachable,
    syncing: syncing ?? this.syncing,
    lastSyncAt: lastSyncAt ?? this.lastSyncAt,
    pending: pending ?? this.pending,
    problem: clearProblem ? null : problem ?? this.problem,
    problemSince: clearProblem ? null : problemSince ?? this.problemSince,
    problemAt: clearProblem ? null : problemAt ?? this.problemAt,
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

const String _pendingChangesSql = '''
SELECT
  (SELECT COUNT(*) FROM (
    SELECT id FROM users WHERE sincronizado = 0
    UNION SELECT user_id FROM user_roles WHERE sincronizado = 0
    UNION SELECT user_id FROM module_permissions WHERE sincronizado = 0
  ))
  + (SELECT COUNT(*) FROM roles WHERE sincronizado = 0)
  + (SELECT COUNT(*) FROM modules WHERE sincronizado = 0)
  + (SELECT COUNT(*) FROM categories WHERE sincronizado = 0)
  + (SELECT COUNT(*) FROM units WHERE sincronizado = 0)
  + (SELECT COUNT(*) FROM products WHERE sincronizado = 0 AND id NOT IN (
      SELECT si.product_id FROM sale_items si JOIN sales s ON s.id = si.sale_id
      WHERE si.sincronizado = 0 OR s.sincronizado = 0))
  + (SELECT COUNT(*) FROM materials WHERE sincronizado = 0 AND id NOT IN (
      SELECT pi.material_id FROM purchase_items pi
      JOIN purchases p ON p.id = pi.purchase_id
      WHERE pi.sincronizado = 0 OR p.sincronizado = 0
      UNION SELECT material_id FROM product_materials WHERE sincronizado = 0))
  + (SELECT COUNT(*) FROM product_materials WHERE sincronizado = 0)
  + (SELECT COUNT(*) FROM locations WHERE sincronizado = 0)
  + (SELECT COUNT(*) FROM suppliers WHERE sincronizado = 0)
  + (SELECT COUNT(*) FROM clients WHERE sincronizado = 0)
  + (SELECT COUNT(*) FROM events WHERE sincronizado = 0)
  + (SELECT COUNT(*) FROM (
      SELECT id FROM sales WHERE sincronizado = 0
      UNION SELECT sale_id FROM sale_items WHERE sincronizado = 0))
  + (SELECT COUNT(*) FROM (
      SELECT id FROM purchases WHERE sincronizado = 0
      UNION SELECT purchase_id FROM purchase_items WHERE sincronizado = 0))
  AS total
''';

class LocalSyncStatus {
  final int changes;
  final int rows;
  final DateTime? lastSyncAt;

  const LocalSyncStatus({
    required this.changes,
    required this.rows,
    this.lastSyncAt,
  });
}

Future<LocalSyncStatus> readLocalSyncCounts(AppDatabase db) =>
    db.sensitiveData.runAsSystem(() async {
      final counts = syncedTableNames
          .map((t) => 'SELECT COUNT(*) AS c FROM "$t" WHERE sincronizado = 0')
          .join(' UNION ALL ');
      final rows = await db
          .customSelect('SELECT COALESCE(SUM(c), 0) AS total FROM ($counts)')
          .getSingle();
      final changes = await db.customSelect(_pendingChangesSql).getSingle();
      final meta = await (db.select(
        db.syncMeta,
      )..where((m) => m.id.equals(1))).getSingleOrNull();
      return LocalSyncStatus(
        changes: changes.read<int>('total'),
        rows: rows.read<int>('total'),
        lastSyncAt: meta?.lastSyncAt,
      );
    });

Future<SyncStatus> readLocalSyncStatus(AppDatabase db) async {
  final local = await readLocalSyncCounts(db);
  return SyncStatus(pending: local.changes, lastSyncAt: local.lastSyncAt);
}

class SyncController extends StateNotifier<SyncStatus> {
  static const Duration defaultChangeDelay = Duration(seconds: 3);
  static const Duration defaultRetryDelay = Duration(seconds: 20);
  static const Duration defaultMaxRetryDelay = Duration(minutes: 5);
  static const Duration defaultInterval = Duration(minutes: 2);

  final AppDatabase db;
  final SyncEngine? engine;
  final NetworkMonitor? network;
  final void Function()? onPulled;
  final bool Function()? canReload;
  final Duration changeDelay;
  final Duration retryDelay;
  final Duration maxRetryDelay;
  final Duration interval;
  final DateTime Function() clock;

  SyncController({
    required this.db,
    this.engine,
    this.network,
    this.onPulled,
    this.canReload,
    this.changeDelay = defaultChangeDelay,
    this.retryDelay = defaultRetryDelay,
    this.maxRetryDelay = defaultMaxRetryDelay,
    this.interval = defaultInterval,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now,
       super(const SyncStatus());

  StreamSubscription<bool>? _networkChanges;
  StreamSubscription<Set<TableUpdate>>? _localChanges;
  Timer? _changeTimer;
  Timer? _nextTimer;
  bool _running = false;
  bool _again = false;
  bool _changedDuringRun = false;
  bool _reloadPending = false;
  bool _foreground = true;
  int _networkEpoch = 0;
  int _failures = 0;
  int _pendingRows = 0;
  bool _started = false;
  final List<Completer<SyncOutcome>> _waiting = [];

  bool get foreground => _foreground;

  bool get hasScheduledSync => _nextTimer?.isActive ?? false;

  int get pendingRows => _pendingRows;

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
      final local = await readLocalSyncCounts(db);
      if (!mounted) return;
      _pendingRows = local.rows;
      state = state.copyWith(
        pending: local.changes,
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
    _nextTimer?.cancel();
    if (connected) unawaited(syncNow());
  }

  void _onLocalChange() {
    if (_running) {
      _changedDuringRun = true;
      return;
    }
    _changeTimer?.cancel();
    _changeTimer = Timer(changeDelay, () async {
      await refreshLocal();
      if (mounted && _pendingRows > 0) unawaited(syncNow());
    });
  }

  void setForeground(bool foreground) {
    if (!mounted || _foreground == foreground) return;
    _foreground = foreground;
    if (!foreground) {
      _nextTimer?.cancel();
      return;
    }
    unawaited(syncNow());
  }

  Duration _backoff() {
    var delay = retryDelay;
    for (var i = 1; i < _failures && delay < maxRetryDelay; i++) {
      delay *= 2;
    }
    return delay > maxRetryDelay ? maxRetryDelay : delay;
  }

  void _schedule(SyncOutcome outcome) {
    _nextTimer?.cancel();
    if (!mounted || engine == null || !_foreground || !state.network) return;
    final delay = outcome == SyncOutcome.synced ? interval : _backoff();
    _nextTimer = Timer(delay, () => unawaited(syncNow()));
  }

  void _fail(SyncProblem problem) {
    _failures++;
    if (!mounted) return;
    final now = clock();
    state = state.copyWith(
      reachable: true,
      problem: problem,
      problemAt: now,
      problemSince: state.problemSince ?? now,
    );
  }

  Future<SyncOutcome> requestSync() async {
    final outcome = await syncNow();
    if (mounted && outcome != SyncOutcome.unavailable) {
      _reloadPending = true;
      reloadIfPending();
    }
    return outcome;
  }

  Future<SyncOutcome> syncNow() async {
    final engine = this.engine;
    if (engine == null || !mounted) return SyncOutcome.unavailable;
    if (_running) {
      _again = true;
      final waiter = Completer<SyncOutcome>();
      _waiting.add(waiter);
      return waiter.future;
    }
    if (!state.network) return SyncOutcome.offline;
    _running = true;
    _again = false;
    _changedDuringRun = false;
    _nextTimer?.cancel();
    final networkEpochAtStart = _networkEpoch;
    state = state.copyWith(syncing: true);
    var outcome = SyncOutcome.failed;
    try {
      var report = await engine.run();
      if (report.pulled > 0) _reloadPending = true;
      if (report.skipped > 0) {
        report = await engine.run();
        if (report.pulled > 0) _reloadPending = true;
      }
      if (report.skipped > 0) {
        _fail(SyncProblem.conflict);
      } else {
        outcome = SyncOutcome.synced;
        _failures = 0;
        if (mounted) {
          state = state.copyWith(reachable: true, clearProblem: true);
        }
      }
    } on CloudUnavailableException {
      _reloadPending = true;
      outcome = SyncOutcome.offline;
      _failures++;
      if (mounted) {
        if (networkEpochAtStart == _networkEpoch) {
          state = state.copyWith(reachable: false);
        } else {
          _again = true;
        }
      }
    } catch (error) {
      _reloadPending = true;
      _fail(syncProblemOf(error));
    } finally {
      _running = false;
      reloadIfPending();
      if (mounted) state = state.copyWith(syncing: false);
    }
    await refreshLocal();
    final waiting = List.of(_waiting);
    _waiting.clear();
    final rerun =
        mounted &&
        state.network &&
        (_again || (_changedDuringRun && _pendingRows > 0));
    _again = false;
    _changedDuringRun = false;
    if (rerun) {
      final next = syncNow();
      unawaited(
        next.then((result) {
          for (final waiter in waiting) {
            waiter.complete(result);
          }
        }),
      );
      return outcome;
    }
    for (final waiter in waiting) {
      waiter.complete(outcome);
    }
    _schedule(outcome);
    return outcome;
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
    _nextTimer?.cancel();
    _networkChanges?.cancel();
    _localChanges?.cancel();
    for (final waiter in _waiting) {
      waiter.complete(SyncOutcome.unavailable);
    }
    _waiting.clear();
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
    reload(() => ref.read(categoryProvider.notifier).load(silent: true));
  }
  if (ref.exists(productProvider)) {
    reload(() => ref.read(productProvider.notifier).load(silent: true));
  }
  if (ref.exists(materialProvider)) {
    reload(() => ref.read(materialProvider.notifier).load(silent: true));
  }
  if (ref.exists(unitProvider)) {
    reload(() => ref.read(unitProvider.notifier).load(silent: true));
  }
  if (ref.exists(clientProvider)) {
    reload(() => ref.read(clientProvider.notifier).load(silent: true));
  }
  if (ref.exists(supplierProvider)) {
    reload(() => ref.read(supplierProvider.notifier).load(silent: true));
  }
  if (ref.exists(locationProvider)) {
    reload(() => ref.read(locationProvider.notifier).load(silent: true));
  }
  if (ref.exists(eventProvider)) {
    reload(() => ref.read(eventProvider.notifier).load(silent: true));
  }
  if (ref.exists(saleProvider)) {
    reload(() => ref.read(saleProvider.notifier).load(silent: true));
  }
  if (ref.exists(purchaseProvider)) {
    reload(() => ref.read(purchaseProvider.notifier).load(silent: true));
  }
  if (ref.exists(userManagementProvider)) {
    reload(() => ref.read(userManagementProvider.notifier).load(silent: true));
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
