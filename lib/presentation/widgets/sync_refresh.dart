import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/sync_provider.dart';
import '../../theme/app_theme.dart';

const String syncOfflineMessage =
    'Sin conexión. Los cambios se enviarán al volver la conexión.';
const String syncFailedMessage =
    'No se pudo sincronizar. Se reintentará automáticamente.';

String? syncOutcomeMessage(SyncOutcome outcome) => switch (outcome) {
  SyncOutcome.offline => syncOfflineMessage,
  SyncOutcome.failed => syncFailedMessage,
  SyncOutcome.synced || SyncOutcome.unavailable => null,
};

Future<SyncOutcome> runManualSync(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final outcome = await ref.read(syncControllerProvider.notifier).requestSync();
  final message = syncOutcomeMessage(outcome);
  if (message != null && messenger != null && messenger.mounted) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
  return outcome;
}

class SyncRefresh extends ConsumerWidget {
  final Widget child;
  final double edgeOffset;

  const SyncRefresh({super.key, required this.child, this.edgeOffset = 0});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RefreshIndicator(
      key: const ValueKey('sync-refresh'),
      color: AppColors.cyanDark,
      backgroundColor: AppColors.surface,
      edgeOffset: edgeOffset,
      onRefresh: () => runManualSync(context, ref),
      child: child,
    );
  }
}

class RefreshFill extends StatelessWidget {
  final Widget child;
  final bool center;

  const RefreshFill({super.key, required this.child, this.center = true});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: center
              ? Center(child: child)
              : Align(alignment: Alignment.topCenter, child: child),
        ),
      ),
    );
  }
}
