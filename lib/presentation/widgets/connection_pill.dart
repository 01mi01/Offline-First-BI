import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/sync_provider.dart';
import '../../theme/app_theme.dart';

const String offlineLabel = 'Sin conexión';
const Key offlinePillKey = ValueKey('offline-pill');

class ConnectionPillOverlay extends ConsumerStatefulWidget {
  final Widget child;

  const ConnectionPillOverlay({super.key, required this.child});

  @override
  ConsumerState<ConnectionPillOverlay> createState() =>
      _ConnectionPillOverlayState();
}

class _ConnectionPillOverlayState extends ConsumerState<ConnectionPillOverlay> {
  Timer? _showTimer;
  late bool _online;

  @override
  void initState() {
    super.initState();
    _online = ref.read(syncControllerProvider).online;
  }

  @override
  void dispose() {
    _showTimer?.cancel();
    super.dispose();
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

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(
      syncControllerProvider.select((s) => s.online),
      (_, online) => _onStatus(online),
    );
    final online = _online;
    final child = widget.child;
    return Stack(
      children: [
        child,
        Positioned(
          top: MediaQuery.paddingOf(context).top + AppSpacing.s4,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: AnimatedSwitcher(
              duration: AppMotion.expand,
              child: online
                  ? const SizedBox.shrink()
                  : const Center(child: OfflinePill(key: offlinePillKey)),
            ),
          ),
        ),
      ],
    );
  }
}

class OfflinePill extends StatelessWidget {
  const OfflinePill({super.key});

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.labelMedium ?? const TextStyle();
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          color: AppColors.textPrimary.withValues(alpha: AppOpacity.a92),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s10,
            vertical: AppSpacing.s4,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.cloud_off_rounded,
                size: AppIconSize.s16,
                color: AppColors.background,
              ),
              const SizedBox(width: AppSpacing.s6),
              Text(
                offlineLabel,
                style: base.copyWith(
                  fontSize: AppMetrics.filterLabelSize,
                  fontWeight: FontWeight.w600,
                  color: AppColors.background,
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
