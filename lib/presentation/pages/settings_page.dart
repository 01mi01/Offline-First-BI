import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/auth_provider.dart';
import '../../application/sync_provider.dart';
import '../../application/theme_provider.dart';
import '../../config/date_formatters.dart';
import '../../theme/app_theme.dart';
import '../widgets/app_group.dart';
import '../widgets/screen_header.dart';
import '../widgets/app_style.dart';
import 'login_page.dart';
import '../widgets/confirm_cancel_dialog.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_avatar.dart';
import '../widgets/sync_refresh.dart';
import 'users_page.dart';

const String themeLightLabel = 'Claro';
const String themeDarkLabel = 'Oscuro';
const String themeSystemLabel = 'Seguir el tema del teléfono';
const String syncSectionLabel = 'Sincronización';
const String syncStateLabel = 'Estado';
const String syncOnlineLabel = 'En línea';
const String syncSyncingLabel = 'Sincronizando…';
const String syncOfflineLabel = 'Sin conexión';
const String syncFailedLabel = 'No se pudo sincronizar';
const String syncLastLabel = 'Última sincronización';
const String syncNeverLabel = 'Sin sincronizar';
const String syncPendingLabel = 'Cambios por enviar';
const String syncNowLabel = 'Sincronizar ahora';
const String syncRetryLabel = 'Reintentar';

String syncProblemReason(SyncProblem problem) => switch (problem) {
  SyncProblem.access => 'La nube no aceptó la cuenta de sincronización.',
  SyncProblem.permission => 'La nube no permitió guardar o leer los datos.',
  SyncProblem.rejected => 'La nube rechazó algunos datos enviados.',
  SyncProblem.conflict =>
    'Algunos cambios chocan con datos de otro dispositivo.',
  SyncProblem.unexpected => 'Ocurrió un error inesperado al sincronizar.',
};

Key themeOptionKey(ThemeMode mode) => Key('settings-theme-${mode.name}');

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  void _setThemeMode(WidgetRef ref, ThemeMode mode) {
    ref.read(themeModeProvider.notifier).setMode(mode);
  }

  Widget _themeRow(
    WidgetRef ref, {
    required ThemeMode mode,
    required ThemeMode current,
    required IconData icon,
    required String label,
  }) {
    final selected = mode == current;
    return AppRow(
      key: themeOptionKey(mode),
      leading: switch (mode) {
        ThemeMode.light => AppTile(
          icon: icon,
          color: AppColors.themeLightTile,
          iconColor: AppColors.onThemeLightTile,
        ),
        ThemeMode.dark => AppTile(
          icon: icon,
          color: AppColors.themeDarkTile,
          iconColor: AppColors.onThemeDarkTile,
        ),
        ThemeMode.system => _SplitThemeTile(icon: icon),
      },
      title: label,
      onTap: () => _setThemeMode(ref, mode),
      trailing: selected
          ? Icon(
              Icons.check_rounded,
              size: AppIconSize.s22,
              color: AppColors.cyanDark,
            )
          : null,
    );
  }

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final confirmed = await confirmCancellation(
      context,
      title: '¿Cerrar sesión?',
      confirmLabel: 'Cerrar sesión',
    );
    if (!confirmed || !context.mounted) return;

    final navigator = Navigator.of(context);
    final auth = ref.read(authProvider.notifier);
    await auth.logout();
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final username = user?.username ?? '';
    final email = user?.email ?? '';
    final role = user?.appRole.label ?? '';
    final themeMode = ref.watch(themeModeProvider);

    return ScreenScaffold.slivers(
      title: 'Ajustes',
      slivers: [
        SliverToBoxAdapter(
          child: Column(
              children: [
                AppSection(
                  children: [
                    AppRow(
                      leading: AppAvatar(name: username),
                      title: username,
                      subtitle: role.isEmpty
                          ? null
                          : Text(
                              role,
                              style: AppText.rowSubtitle(context),
                            ),
                    ),
                  ],
                ),
                AppSection(
                  header: 'Cuenta',
                  dividerIndent: AppMetrics.dividerIndentWithTile,
                  children: [
                    _valueRow(
                      context,
                      icon: Icons.person_rounded,
                      color: AppColors.cyan,
                      title: 'Usuario',
                      value: username,
                    ),
                    if (email.isNotEmpty)
                      _valueRow(
                        context,
                        icon: Icons.mail_rounded,
                        color: AppColors.blue,
                        title: 'Correo',
                        value: email,
                      ),
                  ],
                ),
                const UsersSettingsEntry(),
                const SyncSettingsSection(),
                AppSection(
                  header: 'Apariencia',
                  dividerIndent: AppMetrics.dividerIndentWithTile,
                  children: [
                    _themeRow(
                      ref,
                      mode: ThemeMode.light,
                      current: themeMode,
                      icon: Icons.light_mode_rounded,
                      label: themeLightLabel,
                    ),
                    _themeRow(
                      ref,
                      mode: ThemeMode.dark,
                      current: themeMode,
                      icon: Icons.dark_mode_rounded,
                      label: themeDarkLabel,
                    ),
                    _themeRow(
                      ref,
                      mode: ThemeMode.system,
                      current: themeMode,
                      icon: Icons.smartphone_rounded,
                      label: themeSystemLabel,
                    ),
                  ],
                ),
                AppActionButton(
                  key: const ValueKey('settings-logout'),
                  label: 'Cerrar sesión',
                  kind: AppButtonKind.destructive,
                  padding: AppButtons.formPadding,
                  onPressed: () => _logout(context, ref),
                ),
              ],
            ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: AppSpacing.s16 + MediaQuery.paddingOf(context).bottom,
          ),
        ),
      ],
    );
  }

  Widget _valueRow(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String value,
  }) {
    return AppRow(
      leading: AppTile(
        icon: icon,
        color: color,
        iconColor: AppColors.onDark,
      ),
      title: title,
      trailingFlex: 3,
      trailing: Padding(
        padding: const EdgeInsets.only(right: AppSpacing.s4),
        child: Text(
          value,
          maxLines: 1,
          textAlign: TextAlign.right,
          overflow: TextOverflow.ellipsis,
          style: AppText.rowSubtitle(context),
        ),
      ),
    );
  }
}

class SyncSettingsSection extends ConsumerWidget {
  const SyncSettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncControllerProvider);
    final last = status.lastSyncAt;
    final problem = status.problem;
    final problemAt = status.problemAt;
    final (IconData icon, String value) = !status.online
        ? (Icons.cloud_off_rounded, syncOfflineLabel)
        : status.syncing
        ? (Icons.sync_rounded, syncSyncingLabel)
        : problem != null
        ? (Icons.sync_problem_rounded, syncFailedLabel)
        : (Icons.cloud_done_rounded, syncOnlineLabel);
    return AppSection(
      header: syncSectionLabel,
      dividerIndent: AppMetrics.dividerIndentWithTile,
      children: [
        Column(
          children: [
            _SyncValueRow(
              key: const ValueKey('settings-sync-state'),
              icon: icon,
              color: AppColors.chartColor1,
              title: syncStateLabel,
              value: value,
              valueColor: value == syncFailedLabel ? AppColors.error : null,
            ),
            if (problem != null)
              _SyncProblemNote(
                key: const ValueKey('settings-sync-problem'),
                reason: syncProblemReason(problem),
                time: problemAt == null
                    ? null
                    : 'Último intento: ${formatDateTime(problemAt.toLocal())}',
              ),
          ],
        ),
        _SyncValueRow(
          key: const ValueKey('settings-sync-last'),
          icon: Icons.schedule_rounded,
          color: AppColors.chartColor2,
          title: syncLastLabel,
          value: last == null ? syncNeverLabel : formatDateTime(last.toLocal()),
        ),
        _SyncValueRow(
          key: const ValueKey('settings-sync-pending'),
          icon: Icons.cloud_upload_rounded,
          color: AppColors.chartColor3,
          title: syncPendingLabel,
          value: '${status.pending}',
        ),
        AppRow(
          key: const ValueKey('settings-sync-now'),
          leading: AppTile(
            icon: Icons.sync_rounded,
            color: AppColors.chartColor5,
            iconColor: AppColors.onChartTile,
          ),
          title: problem != null ? syncRetryLabel : syncNowLabel,
          onTap: status.syncing ? null : () => runManualSync(context, ref),
          trailing: SizedBox.square(
            dimension: AppIconSize.s18,
            child: status.syncing
                ? CircularProgressIndicator(
                    strokeWidth: AppStroke.medium,
                    color: AppColors.cyanDark,
                  )
                : null,
          ),
        ),
      ],
    );
  }
}

class _SyncValueRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String value;
  final Color? valueColor;

  const _SyncValueRow({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return AppRow(
      leading: AppTile(
        icon: icon,
        color: color,
        iconColor: AppColors.onChartTile,
      ),
      title: title,
      trailing: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width *
              AppMetrics.rowValueMaxWidthFactor,
        ),
        child: Padding(
          padding: const EdgeInsets.only(right: AppSpacing.s4),
          child: Text(
            value,
            maxLines: 2,
            textAlign: TextAlign.right,
            overflow: TextOverflow.ellipsis,
            style: AppText.rowSubtitle(context, color: valueColor),
          ),
        ),
      ),
    );
  }
}

class _SyncProblemNote extends StatelessWidget {
  final String reason;
  final String? time;

  const _SyncProblemNote({super.key, required this.reason, this.time});

  @override
  Widget build(BuildContext context) {
    final detail = time;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s16 + AppMetrics.tileSize + AppSpacing.s12,
        0,
        AppSpacing.s16,
        AppSpacing.s12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            reason,
            style: AppText.rowSubtitle(context, color: AppColors.textPrimary),
          ),
          if (detail != null) ...[
            const SizedBox(height: AppSpacing.s2),
            Text(detail, style: AppText.rowSubtitle(context)),
          ],
        ],
      ),
    );
  }
}

class _SplitThemeTile extends StatelessWidget {
  final IconData icon;

  const _SplitThemeTile({required this.icon});

  LinearGradient _split(Color first, Color second) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [first, first, second, second],
    stops: const [0, 0.5, 0.5, 1],
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      width: AppMetrics.tileSize,
      height: AppMetrics.tileSize,
      decoration: BoxDecoration(
        gradient: _split(AppColors.themeLightTile, AppColors.themeDarkTile),
        borderRadius: BorderRadius.circular(
          AppTile.radiusFor(AppMetrics.tileSize),
        ),
      ),
      child: ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => _split(
          AppColors.onThemeLightTile,
          AppColors.onThemeDarkTile,
        ).createShader(bounds),
        child: Icon(icon, size: AppIconSize.s18),
      ),
    );
  }
}
