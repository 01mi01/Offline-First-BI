import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/sync_provider.dart';
import '../../theme/app_theme.dart';

const String offlineLabel = 'Sin conexión';
const String syncProblemPillLabel = 'No se pudo sincronizar';
const Key offlinePillKey = ValueKey('offline-pill');
const Key syncProblemPillKey = ValueKey('sync-problem-pill');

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
    final Widget pill = !_online
        ? const Center(child: OfflinePill(key: offlinePillKey))
        : _showProblem
        ? const Center(child: SyncProblemPill(key: syncProblemPillKey))
        : const SizedBox.shrink();
    return Stack(
      children: [
        widget.child,
        Positioned(
          top: MediaQuery.paddingOf(context).top + AppSpacing.s4,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: AnimatedSwitcher(duration: AppMotion.expand, child: pill),
          ),
        ),
      ],
    );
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
