import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/audit_labels.dart';
import '../../application/audit_provider.dart';
import '../../config/date_formatters.dart';
import '../../data/db/audit_log.dart';
import '../../data/repositories/audit_repository.dart';
import '../../theme/app_theme.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_group.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_style.dart';
import '../widgets/empty_state.dart';
import '../widgets/filter_sheet.dart';
import '../widgets/profile_button.dart';
import '../widgets/record_list.dart';
import '../widgets/screen_header.dart';
import '../widgets/form_widgets.dart' show CollapsibleFormSection;
import '../widgets/sync_refresh.dart';
import '../../config/app_clock.dart';

const String auditTitle = 'Auditoría';
const String auditUnknownUser = 'Usuario desconocido';

class AuditPage extends ConsumerWidget {
  const AuditPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(canViewAuditProvider)) {
      return const ScreenScaffold(
        title: auditTitle,
        body: AppEmptyState.hint(
          icon: Icons.lock_rounded,
          text: auditRoleOnlyMessage,
        ),
      );
    }
    return const _AuditListBody();
  }
}

String auditEntryTitle(AuditEntry entry) => auditTitleText(
  action: entry.action,
  entity: entry.entity,
  recordLabel: entry.recordLabel,
);

class _AuditListBody extends ConsumerWidget {
  const _AuditListBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final page = ref.watch(auditEntriesProvider);
    final users = ref.watch(auditUsersProvider).valueOrNull ?? const [];
    final fields = <SheetFilterField>[
      SheetFilterDropdown<int?>(
        label: 'Usuario',
        options: [
          const SheetFilterOption<int?>(null, 'Todos los usuarios'),
          for (final user in users) SheetFilterOption<int?>(user.id, user.username),
        ],
        current: ref.watch(auditUserFilterProvider),
        defaultValue: null,
        onApply: (value) =>
            ref.read(auditUserFilterProvider.notifier).state = value,
      ),
      SheetFilterDropdown<String?>(
        label: 'Módulo',
        options: [
          const SheetFilterOption<String?>(null, 'Todos los módulos'),
          for (final module in AuditModule.all)
            SheetFilterOption<String?>(module, auditModuleLabel(module)),
        ],
        current: ref.watch(auditModuleFilterProvider),
        defaultValue: null,
        onApply: (value) =>
            ref.read(auditModuleFilterProvider.notifier).state = value,
      ),
      SheetFilterDropdown<String?>(
        label: 'Acción',
        options: [
          const SheetFilterOption<String?>(null, 'Todas las acciones'),
          for (final action in AuditAction.all)
            SheetFilterOption<String?>(action, auditActionLabel(action)),
        ],
        current: ref.watch(auditActionFilterProvider),
        defaultValue: null,
        onApply: (value) =>
            ref.read(auditActionFilterProvider.notifier).state = value,
      ),
      SheetFilterDates(
        current: ref.watch(auditDateFilterProvider),
        onApply: (value) =>
            ref.read(auditDateFilterProvider.notifier).state = value,
      ),
    ];

    return ScreenScaffold(
      title: auditTitle,
      actions: const [ProfileButton()],
      body: AppListBody(
        filter: SheetFilterArea(fields: fields),
        child: page.when(
          loading: () => const RefreshFill(child: CircularProgressIndicator()),
          error: (error, _) => RefreshFill(
            child: AppEmptyState.hint(
              icon: Icons.error_outline_rounded,
              text: error.toString(),
            ),
          ),
          data: (data) => data.entries.isEmpty
              ? const RefreshFill(
                  center: false,
                  child: AppEmptyState.hint(
                    icon: Icons.history_rounded,
                    text: 'No hay registros de auditoría para mostrar.',
                  ),
                )
              : CustomScrollView(
                  slivers: [
                    for (final day in auditDays(data.entries))
                      StickySection(
                        label: auditDayLabel(day.day),
                        itemCount: day.entries.length,
                        itemBuilder: (context, index) {
                          final entry = day.entries[index];
                          return CompactRecordRow(
                            key: ValueKey('audit_row_${entry.id}'),
                            leading: RecordLeading.icon(
                              auditActionIcon(entry.action),
                              iconColor: auditActionColor(entry.action),
                            ),
                            title: auditRowTitle(entry),
                            subtitle: auditRowDetail(entry),
                            subtitleSuffix: auditRowTime(entry),
                            onTap: () => showAuditDetail(context, entry),
                          );
                        },
                      ),
                    if (data.hasMore)
                      SliverToBoxAdapter(
                        child: AppActionButton(
                          label: 'Mostrar más',
                          kind: AppButtonKind.neutral,
                          padding: const EdgeInsets.all(AppSpacing.s16),
                          onPressed: () =>
                              ref.read(auditLimitProvider.notifier).state +=
                                  auditPageSize,
                        ),
                      ),
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height:
                            AppSpacing.s24 + MediaQuery.paddingOf(context).bottom,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

typedef AuditDay = ({DateTime day, List<AuditEntry> entries});

List<AuditDay> auditDays(List<AuditEntry> entries) {
  final days = <AuditDay>[];
  for (final entry in entries) {
    final d = entry.createdAt;
    final day = DateTime(d.year, d.month, d.day);
    if (days.isNotEmpty && days.last.day == day) {
      days.last.entries.add(entry);
    } else {
      days.add((day: day, entries: [entry]));
    }
  }
  return days;
}

const List<String> _weekdayNames = [
  'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo',
];

String auditDayLabel(DateTime day, {DateTime? now}) {
  final current = now ?? appNow();
  final today = DateTime(current.year, current.month, current.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Hoy';
  if (diff == 1) return 'Ayer';
  return '${_weekdayNames[day.weekday - 1]} ${formatDate(day)}';
}

String auditRowTitle(AuditEntry entry) =>
    auditRecordText(entry.entity, entry.recordLabel) ??
    (entry.entity == null
        ? auditActionLabel(entry.action)
        : auditEntityLabel(entry.entity));

String _two(int n) => n.toString().padLeft(2, '0');

String auditRowModuleLabel(AuditEntry entry) =>
    entry.module == AuditModule.inventario
    ? (entry.entity == 'categories' ? 'Categorías' : 'Productos')
    : entry.entity == 'module_permissions' &&
          !auditActionLabel(entry.action).toLowerCase().contains('permisos')
    ? auditEntityLabel(entry.entity)
    : auditModuleLabel(entry.module);

String auditRowDetail(AuditEntry entry) =>
    '${auditActionLabel(entry.action)} · ${auditRowModuleLabel(entry)}';

String auditRowTime(AuditEntry entry) =>
    ' · ${_two(entry.createdAt.hour)}:${_two(entry.createdAt.minute)}';

String auditRowSubtitle(AuditEntry entry) =>
    '${auditRowDetail(entry)}${auditRowTime(entry)}';

IconData auditActionIcon(String action) => switch (action) {
  AuditAction.create => Icons.add_rounded,
  AuditAction.update ||
  AuditAction.stockUpdate ||
  AuditAction.priceUpdate ||
  AuditAction.biSettingsUpdate => Icons.edit_rounded,
  AuditAction.deactivate => Icons.remove_circle_outline_rounded,
  AuditAction.activate || AuditAction.reactivate => Icons.check_circle_outline_rounded,
  AuditAction.cancel => Icons.cancel_outlined,
  AuditAction.login => Icons.login_rounded,
  AuditAction.logout => Icons.logout_rounded,
  AuditAction.loginFailed => Icons.error_outline_rounded,
  AuditAction.lockout || AuditAction.block => Icons.lock_rounded,
  AuditAction.unblock => Icons.lock_open_rounded,
  AuditAction.passwordReset => Icons.key_rounded,
  AuditAction.permissionsUpdate => Icons.admin_panel_settings_rounded,
  AuditAction.twoFactorEnable ||
  AuditAction.twoFactorDisable => Icons.verified_user_rounded,
  AuditAction.themeUpdate => Icons.palette_rounded,
  AuditAction.export => Icons.file_download_rounded,
  AuditAction.generate => Icons.insights_rounded,
  _ => Icons.history_rounded,
};

Color auditActionColor(String action) => switch (action) {
  AuditAction.deactivate ||
  AuditAction.cancel ||
  AuditAction.loginFailed ||
  AuditAction.lockout ||
  AuditAction.block => AppColors.error,
  AuditAction.update ||
  AuditAction.stockUpdate ||
  AuditAction.priceUpdate ||
  AuditAction.biSettingsUpdate ||
  AuditAction.permissionsUpdate ||
  AuditAction.passwordReset ||
  AuditAction.twoFactorEnable ||
  AuditAction.twoFactorDisable ||
  AuditAction.themeUpdate => AppColors.blue,
  _ => AppColors.cyanDark,
};

void showAuditDetail(BuildContext context, AuditEntry entry) {
  showAppSheet<void>(
    context,
    heightFactor: 0.9,
    builder: (_) => AuditDetailSheet(entry: entry),
  );
}

List<Widget> _valueRows(Map<String, Object?> values) => [
  for (final entry in values.entries)
    if (entry.value is! List && !isHiddenAuditField(entry.key))
      _WrappedValueRow(
        label: auditFieldLabel(entry.key),
        value: entry.value is Map
            ? (entry.value as Map).entries
                  .map(
                    (e) =>
                        '${auditNestedFieldLabel(entry.key, '${e.key}')}: '
                        '${auditValueText('${e.key}', e.value)}',
                  )
                  .join('\n')
            : auditValueText(entry.key, entry.value),
      ),
];

const EdgeInsets _valuePadding = EdgeInsets.only(bottom: AppSpacing.s16);

List<Widget> _valueSections(String header, Map<String, Object?> values) {
  final items = values['items'];
  return [
    AppSection(
      header: header,
      padding: _valuePadding,
      children: _valueRows(values),
    ),
    if (items is List)
      for (var i = 0; i < items.length; i++)
        if (items[i] is Map)
          AppSection(
            header: '$header · ${auditFieldLabel('items')} ${i + 1}',
            padding: _valuePadding,
            children: _valueRows(Map<String, Object?>.from(items[i] as Map)),
          ),
  ];
}

String _plain(Object? value) =>
    value is Map || value is List ? jsonEncode(value) : '$value';

String _changeText(String key, Object? before, Object? after) {
  if (before is List || after is List) return 'Modificado';
  if (before is Map || after is Map) {
    final from = before is Map ? before : const {};
    final to = after is Map ? after : const {};
    final parts = [
      for (final field in {...from.keys, ...to.keys})
        if (_plain(from[field]) != _plain(to[field]))
          '${auditNestedFieldLabel(key, '$field')}: '
              '${auditValueText('$field', from[field])} → '
              '${auditValueText('$field', to[field])}',
    ];
    return parts.isEmpty ? 'Modificado' : parts.join('\n');
  }
  final from = auditValueText(key, before);
  final to = auditValueText(key, after);
  return from == to ? 'Modificado' : '$from → $to';
}

class AuditDetailSheet extends StatefulWidget {
  final AuditEntry entry;

  const AuditDetailSheet({super.key, required this.entry});

  @override
  State<AuditDetailSheet> createState() => _AuditDetailSheetState();
}

class _AuditDetailSheetState extends State<AuditDetailSheet> {
  bool _showValues = false;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final before = entry.before;
    final after = entry.after;
    final changed = <String>[
      if (before != null && after != null)
        for (final key in {...before.keys, ...after.keys})
          if (!isHiddenAuditField(key) &&
              _plain(before[key]) != _plain(after[key]))
            key,
    ];
    final hasValues = before != null || after != null;

    return AppSheetScaffold(
      title: 'Registro de auditoría',
      subtitle: formatDateTime(entry.createdAt),
      child: ListView(
        padding: EdgeInsets.only(
          top: AppSpacing.s8,
          bottom: AppSpacing.s16 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (changed.isNotEmpty)
            AppSection(
              header: 'Cambios',
              children: [
                for (final key in changed)
                  _WrappedValueRow(
                    label: auditFieldLabel(key),
                    value: _changeText(key, before![key], after![key]),
                  ),
              ],
            ),
          AppSection(
            header: 'Registro',
            children: [
              AppValueRow(
                label: 'Usuario',
                value: entry.username ?? auditUnknownUser,
              ),
              AppValueRow(
                label: 'Módulo',
                value: auditModuleLabel(entry.module),
              ),
              AppValueRow(
                label: 'Acción',
                value: auditActionLabel(entry.action),
              ),
              AppValueRow(
                label: 'Entidad',
                value: auditEntityLabel(entry.entity),
              ),
              if (auditRecordText(entry.entity, entry.recordLabel)
                  case final record?)
                AppValueRow(label: 'Registro', value: record),
              AppValueRow(
                label: 'Fecha y hora',
                value: formatDateTime(entry.createdAt),
              ),
            ],
          ),
          if (hasValues)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.s16,
                0,
                AppSpacing.s16,
                AppSpacing.s16,
              ),
              child: CollapsibleFormSection(
                title: 'Ver valores completos',
                expanded: _showValues,
                onChanged: (value) => setState(() => _showValues = value),
                children: [
                  if (before != null)
                    ..._valueSections('Valores anteriores', before),
                  if (after != null)
                    ..._valueSections('Valores posteriores', after),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _WrappedValueRow extends StatelessWidget {
  final String label;
  final String value;

  const _WrappedValueRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s16,
        AppSpacing.s12,
        AppSpacing.s16,
        AppSpacing.s12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: AppText.rowTitle(context)),
          const SizedBox(height: AppSpacing.s4),
          Text(
            value,
            softWrap: true,
            style: AppText.rowTitle(context, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
