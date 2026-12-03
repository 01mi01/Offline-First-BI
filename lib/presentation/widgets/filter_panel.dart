import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../application/date_range_filter.dart';
import '../../application/status_filter.dart';
import '../../config/date_formatters.dart';
import '../../theme/app_theme.dart';
import 'app_controls.dart';
import 'app_menu.dart';
import 'date_pickers.dart' show pickFilterDate;
import 'app_buttons.dart';
import 'app_sheet.dart';
import 'form_style.dart';
import 'focus_utils.dart';
import 'searchable_picker.dart';

class FilterOption<T> {
  final T value;
  final String label;
  final IconData? icon;
  final Color? iconColor;

  const FilterOption(this.value, this.label, {this.icon, this.iconColor});
}

List<FilterOption<StatusFilter>> statusFilterOptions({bool feminine = false}) =>
    [
      for (final f in StatusFilter.values)
        FilterOption(f, statusFilterLabel(f, feminine: feminine)),
    ];

String statusFilterLabel(StatusFilter f, {bool feminine = false}) => switch (f) {
  StatusFilter.all => feminine ? 'Todas' : 'Todos',
  StatusFilter.active => feminine ? 'Activas' : 'Activos',
  StatusFilter.inactive => feminine ? 'Inactivas' : 'Inactivos',
};

abstract class FilterField {
  Object? get current;
  Object? get defaultValue;
  bool get fullWidth => false;

  String? get summary;

  double? neededWidth(BuildContext context) => null;

  Widget build(BuildContext context);

  void apply(Object? value);
}

bool _isActive(FilterField field) => field.current != field.defaultValue;

class FilterDropdown<T> extends FilterField {
  final String label;
  final List<FilterOption<T>> options;
  @override
  final T current;
  @override
  final T defaultValue;
  final ValueChanged<T> onApply;
  final String? placeholder;

  FilterDropdown({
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
    final style = filterFieldStyle(context);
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
    return widest +
        AppSpacing.s12 * 2 +
        AppSpacing.s8 +
        scaler.scale(AppIconSize.s18);
  }

  @override
  Widget build(BuildContext context) {
    final active = current != defaultValue;
    return _Labeled(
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
        child: Container(
          height: AppMetrics.controlHeight,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
          decoration: BoxDecoration(
            color: AppColors.track,
            borderRadius: BorderRadius.circular(AppMetrics.controlRadius),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _labelOf(current),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: filterFieldStyle(context, active: active),
                ),
              ),
              const SizedBox(width: AppSpacing.s8),
              Icon(
                Icons.unfold_more_rounded,
                size: AppIconSize.s18,
                color: active ? AppColors.cyanDark : AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FilterPicker extends FilterField {
  final String label;
  final String searchHint;
  final String allLabel;
  final List<PickerOption<int>> options;
  @override
  final int? current;
  final ValueChanged<int?> onApply;

  FilterPicker({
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
    return _Labeled(
      label: label,
      child: SearchablePickerField<int>(
        key: ValueKey('filter-search-$label'),
        label: label,
        showLabel: false,
        filterStyle: true,
        searchHint: searchHint,
        value: current,
        options: [PickerOption<int>(null, allLabel), ...options],
        onChanged: onApply,
      ),
    );
  }
}

class FilterDates extends FilterField {
  @override
  final DateRangeFilter current;
  final ValueChanged<DateRangeFilter> onApply;

  FilterDates({required this.current, required this.onApply});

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
      _FilterDatesBody(current: current, onApply: onApply);
}

class _FilterDatesBody extends StatefulWidget {
  final DateRangeFilter current;
  final ValueChanged<DateRangeFilter> onApply;

  const _FilterDatesBody({required this.current, required this.onApply});

  @override
  State<_FilterDatesBody> createState() => _FilterDatesBodyState();
}

class _FilterDatesBodyState extends State<_FilterDatesBody> {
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
        _Labeled(
          label: 'Período',
          child: Wrap(
            spacing: AppSpacing.s6,
            runSpacing: 0,
            children: [
              for (final preset in DatePreset.values)
                PresetPill(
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
              child: _DateBox(
                label: 'Desde',
                date: current.from,
                onPicked: (d) => _set(from: d),
                onClear: () => _apply(current.withFrom(null)),
              ),
            ),
            const SizedBox(width: AppSpacing.s8),
            Expanded(
              child: _DateBox(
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

class _Labeled extends StatelessWidget {
  final String label;
  final Widget child;

  const _Labeled({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.s6),
          child: Text(label, style: filterLabelStyle(context)),
        ),
        child,
      ],
    );
  }
}

class PresetPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const PresetPill({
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

class _DateBox extends StatelessWidget {
  final String label;
  final DateTime? date;
  final ValueChanged<DateTime> onPicked;
  final VoidCallback onClear;

  const _DateBox({
    required this.label,
    required this.date,
    required this.onPicked,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final active = date != null;
    return _Labeled(
      label: label,
      child: InkWell(
        onTap: () async {
          final picked = await pickFilterDate(context, initial: date);
          if (picked != null && context.mounted) onPicked(picked);
        },
        borderRadius: BorderRadius.circular(AppMetrics.controlRadius),
        child: Container(
          height: AppMetrics.controlHeight,
          padding: const EdgeInsets.only(left: AppSpacing.s12),
          decoration: BoxDecoration(
            color: AppColors.track,
            borderRadius: BorderRadius.circular(AppMetrics.controlRadius),
          ),
          child: Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    active ? formatDate(date!) : 'Seleccionar',
                    maxLines: 1,
                    softWrap: false,
                    style: active
                        ? filterFieldStyle(context, active: true)
                        : appControlTextStyle(context, AppColors.textSecondary),
                  ),
                ),
              ),
              if (active)
                IconButton(
                  tooltip: 'Quitar $label',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.cancel_rounded,
                    size: AppIconSize.s18,
                    color: AppColors.chevron,
                  ),
                  onPressed: onClear,
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s12,
                  ),
                  child: Icon(
                    Icons.calendar_today_rounded,
                    size: AppIconSize.s16,
                    color: AppColors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class FilterButton extends StatelessWidget {
  final int count;
  final bool open;
  final VoidCallback onTap;
  final bool wide;

  const FilterButton({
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

class FilterSummary extends StatelessWidget {
  final String text;
  final VoidCallback onClear;

  const FilterSummary({super.key, required this.text, required this.onClear});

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

class FilterPanel extends StatelessWidget {
  final List<FilterField> fields;
  final bool open;

  const FilterPanel({super.key, required this.fields, required this.open});

  List<List<FilterField>> _rows(BuildContext context, double width) {
    final half = (width - AppSpacing.s12 * 2 - AppSpacing.s8) / 2;
    bool fullRow(FilterField f) {
      if (f.fullWidth) return true;
      final needed = f.neededWidth(context);
      return needed != null && needed > half;
    }

    final rows = <List<FilterField>>[];
    var pending = <FilterField>[];
    void flush() {
      if (pending.isNotEmpty) rows.add(pending);
      pending = <FilterField>[];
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

  Widget _build(BuildContext context, List<List<FilterField>> rows) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: open
          ? Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.s12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppMetrics.controlRadius),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < rows.length; i++) ...[
                    if (i > 0) const SizedBox(height: AppSpacing.s12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var j = 0; j < rows[i].length; j++) ...[
                          if (j > 0) const SizedBox(width: AppSpacing.s8),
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

class FilterArea extends StatefulWidget {
  final Widget? search;
  final List<FilterField> fields;
  final VoidCallback? onClear;

  const FilterArea({
    super.key,
    required this.fields,
    this.search,
    this.onClear,
  });

  @override
  State<FilterArea> createState() => _FilterAreaState();
}

class _FilterAreaState extends State<FilterArea> {
  late final ValueNotifier<List<FilterField>> _fields = ValueNotifier(
    widget.fields,
  );
  bool _open = false;

  @override
  void didUpdateWidget(FilterArea oldWidget) {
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
      builder: (_) => FilterSheet(fields: _fields, onClear: _clear),
    );
    if (mounted) setState(() => _open = false);
  }

  @override
  Widget build(BuildContext context) {
    final fields = widget.fields;
    final count = fields.where(_isActive).length;
    final summary = [
      for (final f in fields)
        if (_isActive(f) && f.summary != null) f.summary!,
    ].join(' · ');
    const margin = EdgeInsets.symmetric(horizontal: AppSpacing.s16);
    final search = widget.search;
    final button = FilterButton(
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
            child: search == null
                ? button
                : Row(
                    children: [
                      Expanded(child: search),
                      const SizedBox(width: AppSpacing.s8),
                      button,
                    ],
                  ),
          ),
          if (count > 0)
            Padding(
              padding: margin,
              child: FilterSummary(text: summary, onClear: _clear),
            ),
          const SizedBox(height: AppSpacing.s8),
        ],
      ),
    );
  }
}

class FilterSheet extends StatelessWidget {
  final ValueListenable<List<FilterField>> fields;
  final VoidCallback onClear;

  const FilterSheet({super.key, required this.fields, required this.onClear});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<FilterField>>(
      valueListenable: fields,
      builder: (context, current, _) {
        final active = current.where(_isActive).length;
        return AppSheetScaffold(
          title: 'Filtros',
          expand: false,
          actions: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppActionButton(
                key: const ValueKey('filter-sheet-done'),
                label: 'Listo',
                kind: AppButtonKind.primary,
                onPressed: () => Navigator.maybePop(context),
              ),
              const SizedBox(height: AppButtons.stackGap),
              AppActionButton(
                key: const ValueKey('filter-sheet-clear'),
                label: 'Limpiar filtros',
                kind: AppButtonKind.neutral,
                onPressed: active > 0 ? onClear : null,
              ),
            ],
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s16,
              AppSpacing.s8,
              AppSpacing.s16,
              AppSpacing.s16,
            ),
            child: FilterPanel(fields: current, open: true),
          ),
        );
      },
    );
  }
}
