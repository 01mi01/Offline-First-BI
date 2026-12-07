import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/auth_provider.dart';
import '../../application/audit_provider.dart';
import '../../application/user_provider.dart';
import '../../models/user_model.dart';
import 'audit_page.dart';
import '../../theme/app_theme.dart';
import '../dialogs/permissions_dialog.dart';
import '../dialogs/two_factor_setup_sheet.dart';
import '../dialogs/user_dialog.dart';
import '../../models/app_role.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_group.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_style.dart';
import '../widgets/confirm_cancel_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/sync_refresh.dart';
import '../widgets/flat_list.dart';
import '../widgets/form_style.dart';
import '../widgets/record_detail.dart';
import '../widgets/record_list.dart';
import '../widgets/screen_header.dart';
import '../widgets/status_badge.dart';

class UsersPage extends ConsumerWidget {
  const UsersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(isAdminProvider);
    return ScreenScaffold(
      title: 'Usuarios',
      body: isAdmin
          ? const UsersListBody()
          : const AppEmptyState.hint(
              icon: Icons.lock_rounded,
              text: adminOnlyMessage,
            ),
    );
  }
}

StatusBadge userStatusBadge(UserModel user) => StatusBadge.forState(
  isActive: user.isActive,
  inactiveLabel: 'Bloqueado',
);

class UsersListBody extends ConsumerWidget {
  const UsersListBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(userManagementProvider);
    final currentId = ref.watch(authProvider).user?.id;

    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: FlatFab(
        heroTag: 'users_list_body_fab',
        onPressed: () => showUserForm(context),
      ),
      body: SyncRefresh(
        child: state.isLoading && state.users.isEmpty
            ? const RefreshFill(child: CircularProgressIndicator())
            : state.error != null && state.users.isEmpty
            ? RefreshFill(
                child: AppEmptyState.hint(
                  icon: Icons.error_outline_rounded,
                  text: state.error!,
                ),
              )
            : AppGroupListView(
                itemCount: state.users.length,
                itemBuilder: (context, index) {
                  final user = state.users[index];
                  final self = user.id == currentId;
                  return RecordRow(
                    key: ValueKey('user_row_${user.id}'),
                    leading: RecordLeading(name: user.username),
                    title: user.username,
                    titleSuffix: self ? '(sesión actual)' : null,
                    subtitle: user.email,
                    badge: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        StatusBadge.neutral(user.appRole.label),
                        if (!user.isActive) ...[
                          const SizedBox(height: AppSpacing.s4),
                          userStatusBadge(user),
                        ],
                      ],
                    ),
                    onTap: () => showUserDetail(context, user.id),
                  );
                },
              ),
      ),
    );
  }
}

void showUserForm(BuildContext context, [UserModel? user]) {
  showFormSheet<void>(context, builder: (_) => UserDialog(user: user));
}

void showUserDetail(BuildContext context, int userId) {
  showAppSheet<void>(context, builder: (_) => UserDetailSheet(userId: userId));
}

class UserDetailSheet extends ConsumerStatefulWidget {
  final int userId;

  const UserDetailSheet({super.key, required this.userId});

  @override
  ConsumerState<UserDetailSheet> createState() => _UserDetailSheetState();
}

class _UserDetailSheetState extends ConsumerState<UserDetailSheet> {
  String? _error;
  bool _busy = false;

  Future<void> _toggleBlocked(UserModel user) async {
    final block = user.isActive;
    final confirmed = await confirmCancellation(
      context,
      title: block ? '¿Bloquear el usuario?' : '¿Desbloquear el usuario?',
      message: block
          ? '${user.username} no podrá iniciar sesión hasta que un administrador '
                'desbloquee la cuenta.'
          : '${user.username} podrá volver a iniciar sesión.',
      confirmLabel: block ? 'Bloquear' : 'Desbloquear',
      confirmKind: block ? AppButtonKind.destructive : AppButtonKind.primary,
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await ref
        .read(userManagementProvider.notifier)
        .setBlocked(user.id, block);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  Future<void> _toggleTwoFactor(UserModel user) async {
    final enable = !user.mfaEnabled;
    final confirmed = await confirmCancellation(
      context,
      title: enable
          ? '¿Activar la verificación en dos pasos?'
          : '¿Desactivar la verificación en dos pasos?',
      message: enable
          ? '${user.username} deberá ingresar un código de Google '
                'Authenticator además de su contraseña para iniciar sesión.'
          : '${user.username} iniciará sesión solo con su usuario y '
                'contraseña. La clave actual dejará de funcionar.',
      confirmLabel: enable ? 'Activar' : 'Desactivar',
      confirmKind: enable ? AppButtonKind.primary : AppButtonKind.destructive,
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final notifier = ref.read(userManagementProvider.notifier);
    if (!enable) {
      final error = await notifier.disableTwoFactor(user.id);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error;
      });
      return;
    }
    final result = await notifier.enableTwoFactor(user.id);
    if (!mounted) return;
    final secret = result.secret;
    if (secret == null) {
      setState(() {
        _busy = false;
        _error = result.error;
      });
      return;
    }
    _openThen(
      (navigator) => showAppSheet<void>(
        navigator.context,
        builder: (_) =>
            TwoFactorSetupSheet(username: user.username, secret: secret),
      ),
    );
  }

  void _openThen(void Function(NavigatorState navigator) open) {
    final navigator = Navigator.of(context);
    navigator.pop();
    open(navigator);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref
        .watch(userManagementProvider)
        .users
        .where((u) => u.id == widget.userId)
        .firstOrNull;
    if (user == null) return const SizedBox.shrink();
    final self = ref.watch(authProvider).user?.id == user.id;

    final busy = _busy;
    final actions = <Widget>[
      if (user.appRole == AppRole.empleado)
        _UserActionRow(
          icon: Icons.tune_rounded,
          title: 'Permisos',
          onTap: () => _openThen(
            (navigator) => showFormSheet<void>(
              navigator.context,
              heightFactor: 0.94,
              builder: (_) => PermissionsDialog(user: user),
            ),
          ),
        ),
      _UserActionRow(
        icon: Icons.key_rounded,
        title: 'Restablecer contraseña',
        onTap: () => _openThen(
          (navigator) => showFormSheet<void>(
            navigator.context,
            builder: (_) => ResetPasswordDialog(user: user),
          ),
        ),
      ),
      _UserActionRow(
        key: userActionKey(twoFactorActionTitle),
        icon: Icons.verified_user_rounded,
        title: twoFactorActionTitle,
        value: user.mfaEnabled ? 'Activada' : 'Desactivada',
        onTap: busy ? null : () => _toggleTwoFactor(user),
      ),
    ];

    return AppSheetScaffold(
      title: 'Usuario',
      subtitle: user.appRole.label,
      expand: false,
      actions: ElevatedButton(
        onPressed: () => _openThen(
          (navigator) => showUserForm(navigator.context, user),
        ),
        child: const Text('Editar'),
      ),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(
          top: AppSpacing.s8,
          bottom: AppSpacing.s16,
        ),
        children: [
          RecordHeadline(
            title: user.username,
            pill: userStatusBadge(user),
            note: self ? 'Usuario con la sesión actual' : null,
          ),
          AppSection(
            header: 'Información',
            children: [
              AppValueRow(label: 'Correo', value: user.email),
              AppValueRow(label: 'Rol', value: user.appRole.label),
            ],
          ),
          AppSection(
            header: 'Acciones',
            dividerIndent: AppMetrics.dividerIndentWithTile,
            children: actions,
          ),
          if (!self)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
              child: TextButton(
                key: userActionKey(user.isActive ? 'Bloquear' : 'Desbloquear'),
                onPressed: busy ? null : () => _toggleBlocked(user),
                style: TextButton.styleFrom(
                  foregroundColor: user.isActive
                      ? AppColors.error
                      : AppColors.cyanDark,
                  minimumSize: const Size.fromHeight(AppMetrics.minTap),
                  textStyle: AppText.rowTitle(
                    context,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
                child: Text(user.isActive ? 'Bloquear usuario' : 'Desbloquear usuario'),
              ),
            ),
          if (_error != null) FormErrorText(_error!),
        ],
      ),
    );
  }
}

Key userActionKey(String title) => ValueKey('user_action_$title');

const String twoFactorActionTitle = 'Verificación en dos pasos';

class _UserActionRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? value;
  final VoidCallback? onTap;

  _UserActionRow({
    Key? key,
    required this.icon,
    required this.title,
    this.value,
    required this.onTap,
  }) : super(key: key ?? userActionKey(title));

  @override
  Widget build(BuildContext context) {
    return AppRow(
      leading: AppTile(
        icon: icon,
        color: AppColors.cyanDark,
        iconColor: AppColors.onDark,
      ),
      title: title,
      subtitle: value == null
          ? null
          : Text(value!, style: AppText.rowSubtitle(context)),
      trailing: const AppChevron(),
      onTap: onTap,
    );
  }
}

class UsersSettingsEntry extends ConsumerWidget {
  const UsersSettingsEntry({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(isAdminProvider);
    final canAudit = ref.watch(canViewAuditProvider);
    if (!isAdmin && !canAudit) return const SizedBox.shrink();
    return AppSection(
      header: 'Administración',
      dividerIndent: AppMetrics.dividerIndentWithTile,
      children: [
        if (isAdmin)
          AppRow(
            leading: AppTile(
              icon: Icons.manage_accounts_rounded,
              color: AppColors.cyanDark,
              iconColor: AppColors.onDark,
            ),
            title: 'Usuarios',
            subtitle: Text(
              'Crear, editar y bloquear usuarios',
              style: AppText.rowSubtitle(context),
            ),
            trailing: const AppChevron(),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const UsersPage()),
            ),
          ),
        if (canAudit)
          AppRow(
            leading: AppTile(
              icon: Icons.history_rounded,
              color: AppColors.cyanDark,
              iconColor: AppColors.onDark,
            ),
            title: auditTitle,
            subtitle: Text(
              'Registro de las acciones realizadas',
              style: AppText.rowSubtitle(context),
            ),
            trailing: const AppChevron(),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AuditPage()),
            ),
          ),
      ],
    );
  }
}
