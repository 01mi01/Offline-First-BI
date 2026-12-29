import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/sync_provider.dart';
import '../../theme/app_theme.dart';

const String offlineLabel = 'Sin conexión';
const String syncProblemPillLabel = 'No se pudo sincronizar';
const Key offlinePillKey = ValueKey('offline-pill');
const Key syncProblemPillKey = ValueKey('sync-problem-pill');

class ConnectionPillObserver extends NavigatorObserver {
  final List<Route<dynamic>> _stack = [];
  NavigatorState? _owner;
  final ValueNotifier<List<PopupRoute<dynamic>>> popups =
      ValueNotifier<List<PopupRoute<dynamic>>>(const []);

  void _update() {
    final top = <PopupRoute<dynamic>>[];
    for (final route in _stack.reversed) {
      if (route is! PopupRoute) break;
      top.insert(0, route);
    }
    void apply() => popups.value = List.unmodifiable(top);
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (navigator != _owner) {
      _owner = navigator;
      _stack.clear();
    }
    _stack.add(route);
    _update();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    _update();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.remove(route);
    _update();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _stack.indexOf(oldRoute);
    if (newRoute != null) {
      if (index >= 0) {
        _stack[index] = newRoute;
      } else {
        _stack.add(newRoute);
      }
    } else if (index >= 0) {
      _stack.removeAt(index);
    }
    _update();
  }
}

final ConnectionPillObserver connectionPillObserver = ConnectionPillObserver();

class ConnectionPillOverlay extends ConsumerStatefulWidget {
  final Widget child;

  const ConnectionPillOverlay({super.key, required this.child});

  @override
  ConsumerState<ConnectionPillOverlay> createState() =>
      _ConnectionPillOverlayState();
}

class _ConnectionPillOverlayState extends ConsumerState<ConnectionPillOverlay> {
  Timer? _showTimer;
  Timer? _problemTimer;
  late bool _online;
  bool _showProblem = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    final status = ref.read(syncControllerProvider);
    _online = status.online;
    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onProblem(ref.read(syncControllerProvider).problemSince);
    });
  }

  @override
  void dispose() {
    _showTimer?.cancel();
    _problemTimer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _onLifecycle(AppLifecycleState lifecycle) {
    final sync = ref.read(syncControllerProvider.notifier);
    if (lifecycle == AppLifecycleState.resumed) {
      sync.setForeground(true);
    } else if (lifecycle == AppLifecycleState.hidden ||
        lifecycle == AppLifecycleState.paused) {
      sync.setForeground(false);
    }
  }

  void _onStatus(bool online) {
    _showTimer?.cancel();
    if (online) {
      if (!_online) setState(() => _online = true);
      return;
    }
    _showTimer = Timer(AppMotion.offlineNotice, () {
      if (mounted) setState(() => _online = false);
    });
  }

  void _onProblem(DateTime? since) {
    _problemTimer?.cancel();
    if (since == null) {
      if (_showProblem) setState(() => _showProblem = false);
      return;
    }
    final wait =
        AppMotion.syncProblemNotice - DateTime.now().difference(since);
    if (wait <= Duration.zero) {
      if (!_showProblem) setState(() => _showProblem = true);
      return;
    }
    _problemTimer = Timer(wait, () {
      if (mounted) setState(() => _showProblem = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(
      syncControllerProvider.select((s) => s.online),
      (_, online) => _onStatus(online),
    );
    ref.listen<DateTime?>(
      syncControllerProvider.select((s) => s.problemSince),
      (_, since) => _onProblem(since),
    );
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Stack(
      children: [
        widget.child,
        Positioned(
          top: MediaQuery.paddingOf(context).top + AppSpacing.s4,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: ValueListenableBuilder<List<PopupRoute<dynamic>>>(
              valueListenable: connectionPillObserver.popups,
              builder: (context, popups, _) {
                final sheetOverlap =
                    keyboardOpen &&
                    popups.any((route) => route is ModalBottomSheetRoute);
                final Widget? status = sheetOverlap
                    ? null
                    : !_online
                    ? const OfflinePill(key: offlinePillKey)
                    : _showProblem
                    ? const SyncProblemPill(key: syncProblemPillKey)
                    : null;
                final Widget pill = status == null
                    ? const SizedBox.shrink()
                    : Center(
                        child: _BarrierShade(routes: popups, child: status),
                      );
                return AnimatedSwitcher(
                  duration: AppMotion.expand,
                  child: pill,
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _BarrierShade extends StatelessWidget {
  final List<PopupRoute<dynamic>> routes;
  final Widget child;

  const _BarrierShade({required this.routes, required this.child});

  @override
  Widget build(BuildContext context) {
    Widget result = child;
    for (final route in routes) {
      final color = route.barrierColor;
      final animation = route.animation;
      if (color == null || animation == null) continue;
      final shaded = result;
      result = AnimatedBuilder(
        animation: animation,
        builder: (context, _) => DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: Color.lerp(
              color.withValues(alpha: 0),
              color,
              route.barrierCurve.transform(animation.value),
            ),
          ),
          child: shaded,
        ),
      );
    }
    return result;
  }
}

class OfflinePill extends StatelessWidget {
  const OfflinePill({super.key});

  @override
  Widget build(BuildContext context) =>
      const _StatusPill(icon: Icons.cloud_off_rounded, label: offlineLabel);
}

class SyncProblemPill extends StatelessWidget {
  const SyncProblemPill({super.key});

  @override
  Widget build(BuildContext context) => const _StatusPill(
    icon: Icons.sync_problem_rounded,
    label: syncProblemPillLabel,
  );
}

class _StatusPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _StatusPill({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.labelMedium ?? const TextStyle();
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          color: AppColors.offlinePill,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s10,
            vertical: AppSpacing.s4,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: AppIconSize.s16, color: AppColors.onOfflinePill),
              const SizedBox(width: AppSpacing.s6),
              Text(
                label,
                style: base.copyWith(
                  fontSize: AppMetrics.filterLabelSize,
                  fontWeight: FontWeight.w600,
                  color: AppColors.onOfflinePill,
                  height: AppLineHeight.tight,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
