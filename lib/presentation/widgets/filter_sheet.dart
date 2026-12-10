import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../application/date_range_filter.dart';
import '../../application/status_filter.dart';
import '../../config/date_formatters.dart';
import '../../theme/app_theme.dart';
import 'app_controls.dart';
import 'app_menu.dart';
import 'app_style.dart';
import 'date_pickers.dart' show pickFilterDate;
import 'app_buttons.dart';
import 'app_sheet.dart';
import 'form_style.dart';
import 'focus_utils.dart';
import 'searchable_picker.dart';

class SheetFilterOption<T> {
  final T value;
  final String label;
  final IconData? icon;
  final Color? iconColor;

  const SheetFilterOption(this.value, this.label, {this.icon, this.iconColor});
}

List<SheetFilterOption<StatusFilter>> sheetStatusFilterOptions({bool feminine = false}) =>
    [
      for (final f in StatusFilter.values)
        SheetFilterOption(f, sheetStatusFilterLabel(f, feminine: feminine)),
    ];

String sheetStatusFilterLabel(StatusFilter f, {bool feminine = false}) => switch (f) {
  StatusFilter.all => feminine ? 'Todas' : 'Todos',
  StatusFilter.active => feminine ? 'Activas' : 'Activos',
  StatusFilter.inactive => feminine ? 'Inactivas' : 'Inactivos',
};

abstract class SheetFilterField {
  Object? get current;
  Object? get defaultValue;
  bool get fullWidth => false;

  String? get summary;

  double? neededWidth(BuildContext context) => null;

  Widget build(BuildContext context);

  void apply(Object? value);
}

bool _sheetIsActive(SheetFilterField field) => field.current != field.defaultValue;

class SheetFilterDropdown<T> extends SheetFilterField {
  final String label;
  final List<SheetFilterOption<T>> options;
  @override
  final T current;
  @override
  final T defaultValue;
  final ValueChanged<T> onApply;
  final String? placeholder;

  SheetFilterDropdown({
    required this.label,
    required this.options,
    required this.current,
    required this.defaultValue,
    required this.onApply,
    this.placeholder,
  });

  String _labelOf(T value) {
    for (final o in options) {
      if (o.value == value) return o.label;
    }
    return placeholder ?? options.first.label;
  }

  @override
  String? get summary => _labelOf(current);

  @override
  void apply(Object? value) => onApply(value as T);

  @override
  double neededWidth(BuildContext context) {
    final style = sheetFilterInputStyle(context);
    final scaler = MediaQuery.textScalerOf(context);
    var widest = 0.0;
    for (final text in [
      for (final o in options) o.label,
      ?placeholder,
    ]) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    return widest + AppSpacing.s16 + AppMetrics.minTap;
  }

  @override
  Widget build(BuildContext context) {
    final active = current != defaultValue;
    return _SheetLabeled(
      label: label,
      child: AppMenuButton<int>(
        tooltip: label,
        textInset: AppSpacing.s12,
        options: [
          for (var i = 0; i < options.length; i++)
            AppMenuOption<int>(
              i,
              options[i].label,
              icon: options[i].icon,
              iconColor: options[i].iconColor,
            ),
        ],
        selected: options.indexWhere((o) => o.value == current),
        onSelected: (i) => onApply(options[i].value),
        child: InputDecorator(
          decoration: InputDecoration(
            suffixIcon: Icon(
              Icons.unfold_more_rounded,
              size: AppIconSize.s20,
              color: active ? AppColors.cyanDark : AppColors.textSecondary,
            ),
          ),
          child: Text(
            _labelOf(current),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: sheetFilterInputStyle(context),
          ),
        ),
      ),
    );
  }
}

class SheetFilterPicker extends SheetFilterField {
  final String label;
  final String searchHint;
  final String allLabel;
  final List<PickerOption<int>> options;
  @override
  final int? current;
  final ValueChanged<int?> onApply;

  SheetFilterPicker({
    required this.label,
    required this.searchHint,
    required this.allLabel,
    required this.options,
    required this.current,
    required this.onApply,
  });

  @override
  Object? get defaultValue => null;

  @override
  bool get fullWidth => true;

  @override
  String? get summary {
    for (final o in options) {
      if (o.value == current) return o.selectedLabel ?? o.label;
    }
    return null;
  }

  @override
  void apply(Object? value) => onApply(value as int?);

  @override
  Widget build(BuildContext context) {
    return _SheetLabeled(
      label: label,
      child: SearchablePickerField<int>(
        key: ValueKey('filter-search-$label'),
        label: label,
        showLabel: false,
        searchHint: searchHint,
        value: current,
        options: [PickerOption<int>(null, allLabel), ...options],
        onChanged: onApply,
      ),
    );
  }
}

class SheetFilterDates extends SheetFilterField {
  @override
  final DateRangeFilter current;
  final ValueChanged<DateRangeFilter> onApply;

  SheetFilterDates({required this.current, required this.onApply});

  @override
  bool get fullWidth => true;

  @override
  Object? get defaultValue => const DateRangeFilter();

  @override
  String? get summary {
    final preset = current.preset;
    if (preset != null) return preset.label;
    final from = current.from;
    final to = current.to;
    if (from != null && to != null) {
      return '${formatDate(from)} - ${formatDate(to)}';
    }
    if (from != null) return 'Desde ${formatDate(from)}';
    if (to != null) return 'Hasta ${formatDate(to)}';
    return null;
  }

  @override
  void apply(Object? value) => onApply(value as DateRangeFilter);

  @override
  Widget build(BuildContext context) =>
      _SheetFilterDatesBody(current: current, onApply: onApply);
}

class _SheetFilterDatesBody extends StatefulWidget {
  final DateRangeFilter current;
  final ValueChanged<DateRangeFilter> onApply;

  const _SheetFilterDatesBody({required this.current, required this.onApply});

  @override
  State<_SheetFilterDatesBody> createState() => _SheetFilterDatesBodyState();
}

class _SheetFilterDatesBodyState extends State<_SheetFilterDatesBody> {
  String? _error;

  DateRangeFilter get current => widget.current;

  void _apply(DateRangeFilter value) {
    setState(() => _error = null);
    widget.onApply(value);
  }

  void _set({DateTime? from, DateTime? to}) {
    final next = from != null ? current.withFrom(from) : current.withTo(to);
    final error = validateDateRange(from: next.from, to: next.to);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    _apply(next);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SheetLabeled(
          label: 'Período',
          child: Wrap(
            spacing: AppSpacing.s6,
            runSpacing: 0,
            children: [
              for (final preset in DatePreset.values)
                SheetPresetPill(
                  label: preset.label,
                  selected: current.preset == preset,
                  onTap: () => _apply(
                    current.preset == preset
                        ? const DateRangeFilter()
                        : DateRangeFilter.forPreset(preset),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.s12),
        Row(
          children: [
            Expanded(
              child: _SheetDateBox(
                label: 'Desde',
                date: current.from,
                onPicked: (d) => _set(from: d),
                onClear: () => _apply(current.withFrom(null)),
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: _SheetDateBox(
                label: 'Hasta',
                date: current.to,
                onPicked: (d) => _set(to: d),
                onClear: () => _apply(current.withTo(null)),
              ),
            ),
          ],
        ),
        if (_error != null) FormErrorText(_error!),
      ],
    );
  }
}

class _SheetLabeled extends StatelessWidget {
  final String label;
  final Widget child;

  const _SheetLabeled({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            left: AppSpacing.s4,
            bottom: AppSpacing.s6,
          ),
          child: Text(label, style: AppText.formLabel(context)),
        ),
        child,
      ],
    );
  }
}

TextStyle sheetFilterInputStyle(BuildContext context, {bool muted = false}) =>
    AppText.rowTitle(
      context,
      color: muted ? AppColors.textMuted : AppColors.textPrimary,
    ).copyWith(fontSize: AppMetrics.formTextSize);

class SheetPresetPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const SheetPresetPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppMetrics.minTap),
        child: Center(
          widthFactor: 1,
          child: Container(
            height: AppMetrics.presetHeight,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
            decoration: BoxDecoration(
              color: AppColors.track,
              borderRadius: BorderRadius.circular(AppMetrics.controlRadius),
            ),
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                style: filterValueStyle(context, active: selected),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetDateBox extends StatelessWidget {
  final String label;
  final DateTime? date;
  final ValueChanged<DateTime> onPicked;
  final VoidCallback onClear;

  const _SheetDateBox({
    required this.label,
    required this.date,
    required this.onPicked,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final active = date != null;
    return _SheetLabeled(
      label: label,
      child: InkWell(
        onTap: () async {
          final picked = await pickFilterDate(context, initial: date);
          if (picked != null && context.mounted) onPicked(picked);
        },
        borderRadius: BorderRadius.circular(AppMetrics.groupRadius),
        child: InputDecorator(
          decoration: InputDecoration(
            suffixIcon: active
                ? IconButton(
                    tooltip: 'Quitar $label',
                    icon: Icon(
                      Icons.close_rounded,
                      size: AppIconSize.s18,
                      color: AppColors.textSecondary,
                    ),
                    onPressed: onClear,
                  )
                : Icon(
                    Icons.calendar_today_rounded,
                    size: AppIconSize.s18,
                    color: AppColors.textSecondary,
                  ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              active ? formatDate(date!) : 'Seleccionar',
              maxLines: 1,
              softWrap: false,
              style: sheetFilterInputStyle(context, muted: !active),
            ),
          ),
        ),
      ),
    );
  }
}

class SheetFilterButton extends StatelessWidget {
  final int count;
  final bool open;
  final VoidCallback onTap;
  final bool wide;

  const SheetFilterButton({
    super.key,
    required this.count,
    required this.open,
    required this.onTap,
    this.wide = false,
  });

  @override
  Widget build(BuildContext context) {
    final highlighted = open || count > 0;
    return Semantics(
      button: true,
      label: 'Filtros',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppMetrics.controlRadius),
        child: Container(
          width: wide ? double.infinity : AppMetrics.controlHeight,
          height: AppMetrics.controlHeight,
          decoration: BoxDecoration(
            color: AppColors.track,
            borderRadius: BorderRadius.circular(AppMetrics.controlRadius),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (wide)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: AppIconSize.s22,
                      color: highlighted
                          ? AppColors.cyanDark
                          : AppColors.textSecondary,
                    ),
                    const SizedBox(width: AppSpacing.s8),
                    Text(
                      'Filtros',
                      style: filterValueStyle(context, active: highlighted),
                    ),
                  ],
                )
              else
                Icon(
                  Icons.tune_rounded,
                  size: AppIconSize.s22,
                  color: highlighted
                      ? AppColors.cyanDark
                      : AppColors.textSecondary,
                ),
              if (count > 0)
                Positioned(
                  top: AppSpacing.s4,
                  right: AppSpacing.s4,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: AppSpacing.s18),
                    height: AppSpacing.s18,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.s4,
                    ),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.cyanDark,
                      borderRadius: BorderRadius.circular(AppSmallRadius.r9),
                    ),
                    child: Text(
                      '$count',
                      style: filterValueStyle(context).copyWith(
                        color: AppColors.onDark,
                        fontSize: AppMetrics.filterLabelSize,
                        height: AppLineHeight.tight,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class SheetFilterSummary extends StatelessWidget {
  final String text;
  final VoidCallback onClear;

  const SheetFilterSummary({super.key, required this.text, required this.onClear});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: filterLabelStyle(context),
          ),
        ),
        InkWell(
          onTap: onClear,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AppMetrics.minTap,
              minWidth: AppMetrics.minTap,
            ),
            child: Center(
              child: Text(
                'Limpiar',
                style: filterValueStyle(
                  context,
                  active: true,
                ).copyWith(fontSize: AppMetrics.filterLabelSize),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class SheetFilterPanel extends StatelessWidget {
  final List<SheetFilterField> fields;
  final bool open;

  const SheetFilterPanel({super.key, required this.fields, required this.open});

  List<List<SheetFilterField>> _rows(BuildContext context, double width) {
    final half = (width - AppSpacing.s12) / 2;
    bool fullRow(SheetFilterField f) {
      if (f.fullWidth) return true;
      final needed = f.neededWidth(context);
      return needed != null && needed > half;
    }

    final rows = <List<SheetFilterField>>[];
    var pending = <SheetFilterField>[];
    void flush() {
      if (pending.isNotEmpty) rows.add(pending);
      pending = <SheetFilterField>[];
    }

    for (final f in fields) {
      if (fullRow(f)) {
        flush();
        rows.add([f]);
      } else {
        pending.add(f);
        if (pending.length == 2) flush();
      }
    }
    flush();
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) =>
          _build(context, _rows(context, constraints.maxWidth)),
    );
  }

  Widget _build(BuildContext context, List<List<SheetFilterField>> rows) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: open
          ? SizedBox(
              width: double.infinity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < rows.length; i++) ...[
                    if (i > 0) const SizedBox(height: AppSpacing.s16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var j = 0; j < rows[i].length; j++) ...[
                          if (j > 0) const SizedBox(width: AppSpacing.s12),
                          Expanded(child: rows[i][j].build(context)),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            )
          : const SizedBox(width: double.infinity),
    );
  }
}

class SheetFilterArea extends StatefulWidget {
  final Widget? search;
  final List<SheetFilterField> fields;
  final VoidCallback? onClear;
  final Widget? extra;

  const SheetFilterArea({
    super.key,
    required this.fields,
    this.search,
    this.onClear,
    this.extra,
  });

  @override
  State<SheetFilterArea> createState() => _SheetFilterAreaState();
}

class _SheetFilterAreaState extends State<SheetFilterArea> {
  late final ValueNotifier<List<SheetFilterField>> _fields = ValueNotifier(
    widget.fields,
  );
  bool _open = false;

  @override
  void didUpdateWidget(SheetFilterArea oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fields.value = widget.fields;
    });
  }

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  void _clear() {
    if (widget.onClear != null) {
      widget.onClear!();
      return;
    }
    for (final f in widget.fields) {
      f.apply(f.defaultValue);
    }
  }

  Future<void> _openSheet() async {
    dismissKeyboard();
    setState(() => _open = true);
    await showAppSheet<void>(
      context,
      builder: (_) => SheetFilterSheet(fields: _fields, onClear: _clear),
    );
    if (mounted) setState(() => _open = false);
  }

  @override
  Widget build(BuildContext context) {
    final fields = widget.fields;
    final count = fields.where(_sheetIsActive).length;
    final summary = [
      for (final f in fields)
        if (_sheetIsActive(f) && f.summary != null) f.summary!,
    ].join(' · ');
    const margin = EdgeInsets.symmetric(horizontal: AppSpacing.s16);
    final search = widget.search;
    final button = SheetFilterButton(
      key: const ValueKey('filter-button'),
      count: count,
      open: _open,
      onTap: _openSheet,
      wide: search == null,
    );

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: margin,
            child: search == null && widget.extra == null
                ? button
                : Row(
                    children: [
                      if (search != null) Expanded(child: search),
                      if (widget.extra case final extra?) ...[
                        const SizedBox(width: AppSpacing.s8),
                        extra,
                      ],
                      const SizedBox(width: AppSpacing.s8),
                      button,
                    ],
                  ),
          ),
          if (count > 0)
            Padding(
              padding: margin,
              child: SheetFilterSummary(text: summary, onClear: _clear),
            ),
          const SizedBox(height: AppSpacing.s8),
        ],
      ),
    );
  }
}

class SheetFilterSheet extends StatelessWidget {
  final ValueListenable<List<SheetFilterField>> fields;
  final VoidCallback onClear;

  const SheetFilterSheet({super.key, required this.fields, required this.onClear});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<SheetFilterField>>(
      valueListenable: fields,
      builder: (context, current, _) {
        final active = current.where(_sheetIsActive).length;
        return AppSheetScaffold(
          title: 'Filtros',
          expand: false,
          leading: TextButton(
            key: const ValueKey('filter-sheet-clear'),
            onPressed: active > 0 ? onClear : null,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.cyanDark,
              minimumSize: const Size(AppMetrics.minTap, AppMetrics.minTap),
            ),
            child: const Text('Limpiar'),
          ),
          actions: AppActionButton(
            key: const ValueKey('filter-sheet-done'),
            label: 'Listo',
            kind: AppButtonKind.primary,
            onPressed: () => Navigator.maybePop(context),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s16,
              AppSpacing.s8,
              AppSpacing.s16,
              AppSpacing.s16,
            ),
            child: SheetFilterPanel(fields: current, open: true),
          ),
        );
      },
    );
  }
}
