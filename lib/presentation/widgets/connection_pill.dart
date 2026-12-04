import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/sync_provider.dart';
import '../../theme/app_theme.dart';

const String offlineLabel = 'Sin conexión';
const Key offlinePillKey = ValueKey('offline-pill');

class ConnectionPillOverlay extends ConsumerWidget {
  final Widget child;

  const ConnectionPillOverlay({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final online = ref.watch(syncControllerProvider.select((s) => s.online));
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
