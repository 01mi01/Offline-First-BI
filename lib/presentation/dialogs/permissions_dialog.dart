import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/module_permission_provider.dart';
import '../../models/access_control.dart';
import '../../models/user_model.dart';
import '../../theme/app_theme.dart';
import '../widgets/app_group.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_style.dart';
import '../widgets/discard_guard.dart';
import '../widgets/form_style.dart';
import '../widgets/form_widgets.dart';
import '../widgets/single_flight.dart';

const String permissionsNextLoginNotice =
    'Los cambios se aplican la próxima vez que el empleado inicie sesión.';

Key permissionSwitchKey(AppModule module, ModuleAction action) =>
    ValueKey('permission_${module.dbName}_${action.name}');

Key permissionModuleKey(AppModule module) =>
    ValueKey('permission_module_${module.dbName}');

const String permissionNoAccessLabel = 'Sin acceso';
const String permissionReadOnlyLabel = 'Solo lectura';
const String permissionFullAccessLabel = 'Acceso completo';

String permissionSummary(AppModule module, PermissionSet permission) {
  final granted = [
    for (final action in module.actions)
      if (permission.allows(action)) action,
  ];
  if (granted.isEmpty) return permissionNoAccessLabel;
  if (module.readOnly) return ModuleAction.read.label;
  if (granted.length == module.actions.length) return permissionFullAccessLabel;
  if (granted.length == 1 && granted.single == ModuleAction.read) {
    return permissionReadOnlyLabel;
  }
  return granted.map((action) => action.label).join(', ');
}

class PermissionsDialog extends ConsumerStatefulWidget {
  final UserModel user;

  const PermissionsDialog({super.key, required this.user});

  @override
  ConsumerState<PermissionsDialog> createState() => _PermissionsDialogState();
}

class _PermissionsDialogState extends ConsumerState<PermissionsDialog>
    with SingleFlight<PermissionsDialog> {
  Map<AppModule, PermissionSet>? _initial;
  Map<AppModule, PermissionSet>? _current;
  AppModule? _expanded;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final permissions = await ref
        .read(employeePermissionsProvider)
        .load(widget.user.id);
    if (!mounted) return;
    setState(() {
      _initial = Map.of(permissions);
      _current = Map.of(permissions);
    });
  }

  bool _hasChanges() {
    final initial = _initial;
    final current = _current;
    if (initial == null || current == null) return false;
    return AppModule.configurable.any((m) => initial[m] != current[m]);
  }

  void _toggle(AppModule module, ModuleAction action, bool value) {
    setState(() {
      _error = null;
      _current![module] = _current![module]!.withAction(action, value);
    });
  }

  Future<void> _save() async {
    final current = _current;
    if (current == null) return;
    setState(() => _error = null);
    final error = await ref
        .read(employeePermissionsProvider)
        .save(
          userId: widget.user.id,
          role: widget.user.role,
          permissions: current,
        );
    if (!mounted) return;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    _initial = Map.of(current);
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.pop(context);
    messenger?.showSnackBar(
      SnackBar(
        content: Text('Permisos de ${widget.user.username} guardados'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = _current;
    return DiscardChangesGuard(
      hasChanges: _hasChanges,
      child: FormSheet(
        title: 'Permisos de ${widget.user.username}',
        actions: FormActions(
          onSecondary: () => Navigator.maybePop(context),
          primaryLabel: 'Guardar',
          onPrimary: current == null ? null : () => runOnce(_save),
          busy: inFlight,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s16,
              0,
              AppSpacing.s16,
              AppSpacing.s16,
            ),
            child: Text(
              permissionsNextLoginNotice,
              style: AppText.footnote(context),
            ),
          ),
          if (current == null)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.s24),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            AppSection(
              header: 'Módulos',
              padding: const EdgeInsets.only(bottom: AppSpacing.s8),
              children: [
                for (final module in AppModule.configurable)
                  _ModulePermissionTile(
                    key: permissionModuleKey(module),
                    module: module,
                    permission: current[module]!,
                    expanded: _expanded == module,
                    onTap: () => setState(
                      () => _expanded = _expanded == module ? null : module,
                    ),
                    onChanged: (action, value) =>
                        _toggle(module, action, value),
                  ),
              ],
            ),
          if (_error != null) FormErrorText(_error!),
        ],
      ),
    );
  }
}

class _ModulePermissionTile extends StatelessWidget {
  final AppModule module;
  final PermissionSet permission;
  final bool expanded;
  final VoidCallback onTap;
  final void Function(ModuleAction action, bool value) onChanged;

  const _ModulePermissionTile({
    super.key,
    required this.module,
    required this.permission,
    required this.expanded,
    required this.onTap,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppMetrics.rowMinHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.s16,
                vertical: AppSpacing.s10,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(module.label, style: AppText.rowTitle(context)),
                        const SizedBox(height: AppSpacing.s2),
                        Text(
                          permissionSummary(module, permission),
                          style: AppText.rowSubtitle(context),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s8),
                  AnimatedRotation(
                    turns: expanded ? AppMotion.quarterTurn : 0,
                    duration: AppMotion.expand,
                    child: const AppChevron(),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: AppMotion.expand,
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: expanded
              ? Column(
                  children: [
                    for (final action in module.actions) ...[
                      Divider(
                        height: AppStroke.hairline,
                        thickness: AppStroke.hairline,
                        indent: AppSpacing.s32,
                        color: AppColors.separator,
                      ),
                      _PermissionSwitchRow(
                        key: permissionSwitchKey(module, action),
                        label: action.label,
                        value: permission.allows(action),
                        onChanged: (value) => onChanged(action, value),
                      ),
                    ],
                  ],
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class _PermissionSwitchRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _PermissionSwitchRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s32,
          AppSpacing.s4,
          AppSpacing.s12,
          AppSpacing.s4,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(label, style: AppText.rowTitle(context)),
            ),
            Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: AppColors.cyanDark,
              activeTrackColor: AppColors.switchTrackOn,
              inactiveTrackColor: AppColors.border,
              inactiveThumbColor: AppColors.switchThumbOff,
              trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
            ),
          ],
        ),
      ),
    );
  }
}
