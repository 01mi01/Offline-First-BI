import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'app_buttons.dart';
import 'confirm_cancel_dialog.dart';
import 'form_style.dart';
import 'app_sheet.dart';
import 'app_style.dart';

class DetailAction {
  final String label;
  final bool destructive;
  final Future<String?> Function()? precheck;
  final Future<bool> Function(BuildContext context) confirm;
  final Future<String?> Function() run;

  const DetailAction({
    required this.label,
    required this.confirm,
    required this.run,
    this.destructive = true,
    this.precheck,
  });
}

DetailAction activeToggleAction({
  required bool isActive,
  required String noun,
  required String article,
  required String activateMessage,
  required String deactivateMessage,
  required Future<String?> Function(bool value) setActive,
  Future<String?> Function()? deactivatePrecheck,
}) {
  final deactivate = isActive;
  return DetailAction(
    label: deactivate ? 'Desactivar $noun' : 'Activar $noun',
    destructive: deactivate,
    precheck: deactivate ? deactivatePrecheck : null,
    confirm: (context) => confirmCancellation(
      context,
      title: deactivate
          ? '¿Desactivar $article $noun?'
          : '¿Activar $article $noun?',
      message: deactivate ? deactivateMessage : activateMessage,
      confirmLabel: deactivate ? 'Desactivar' : 'Activar',
      confirmKind: deactivate
          ? AppButtonKind.destructive
          : AppButtonKind.primary,
    ),
    run: () => setActive(!isActive),
  );
}

class DetailActions extends StatefulWidget {
  final List<DetailAction> actions;

  const DetailActions({super.key, required this.actions});

  @override
  State<DetailActions> createState() => _DetailActionsState();
}

class _DetailActionsState extends State<DetailActions> {
  bool _busy = false;
  String? _error;

  Future<void> _run(DetailAction action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    var closed = false;
    try {
      final blocked = await action.precheck?.call();
      if (!mounted) return;
      if (blocked != null) {
        setState(() => _error = blocked);
        return;
      }
      final confirmed = await action.confirm(context);
      if (!confirmed || !mounted) return;
      final error = await action.run();
      if (!mounted) return;
      if (error != null) {
        setState(() => _error = error);
        return;
      }
      closed = true;
      Navigator.pop(context);
    } finally {
      if (mounted && !closed) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Padding(
      key: const ValueKey('detail-actions'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s16,
        AppSpacing.s8,
        AppSpacing.s16,
        AppSpacing.s8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final action in widget.actions)
            TextButton(
              key: ValueKey('detail-action-${action.label}'),
              onPressed: _busy ? null : () => _run(action),
              style: TextButton.styleFrom(
                foregroundColor: action.destructive
                    ? AppColors.error
                    : AppColors.cyanDark,
                minimumSize: const Size.fromHeight(AppMetrics.minTap),
                textStyle: AppText.rowTitle(
                  context,
                ).copyWith(fontWeight: FontWeight.w600),
              ),
              child: Text(action.label),
            ),
          if (error != null) FormErrorText(error),
        ],
      ),
    );
  }
}

class RecordDetailSheet extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> children;
  final VoidCallback? onEdit;

  const RecordDetailSheet({
    super.key,
    required this.title,
    this.subtitle,
    required this.children,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final edit = onEdit;
    return AppSheetScaffold(
      title: title,
      subtitle: subtitle,
      expand: false,
      actions: DetailFooter(
        onEdit: edit == null
            ? null
            : () {
                Navigator.pop(context);
                edit();
              },
      ),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(
          top: AppSpacing.s8,
          bottom: AppSpacing.s16,
        ),
        children: children,
      ),
    );
  }
}

class DetailFooter extends StatelessWidget {
  final VoidCallback? onEdit;

  const DetailFooter({super.key, this.onEdit});

  @override
  Widget build(BuildContext context) {
    final edit = onEdit;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (edit != null) ...[
          ElevatedButton(onPressed: edit, child: const Text('Editar')),
          const SizedBox(height: AppButtons.stackGap),
        ],
        AppActionButton(
          key: const ValueKey('detail-close'),
          label: 'Cerrar',
          kind: AppButtonKind.neutral,
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }
}

class RecordHeadline extends StatelessWidget {
  final String title;
  final Widget? thumb;
  final Widget? pill;
  final String? note;

  const RecordHeadline({
    super.key,
    required this.title,
    this.thumb,
    this.pill,
    this.note,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s16,
        AppSpacing.s8,
        AppSpacing.s16,
        AppSpacing.s24,
      ),
      child: Column(
        children: [
          if (thumb != null) ...[thumb!, const SizedBox(height: AppSpacing.s12)],
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppText.largeTitle(context).copyWith(fontSize: AppMetrics.titleMediumSize),
          ),
          if (pill != null) ...[
            const SizedBox(height: AppSpacing.s8),
            pill!,
          ],
          if (note != null) ...[
            const SizedBox(height: AppSpacing.s8),
            Text(
              note!,
              textAlign: TextAlign.center,
              style: AppText.rowSubtitle(context),
            ),
          ],
        ],
      ),
    );
  }
}
