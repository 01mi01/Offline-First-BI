import 'dart:async';

import 'package:flutter/material.dart';
import '../../application/record_search.dart';
import '../../theme/app_theme.dart';
import 'form_widgets.dart';
import 'focus_utils.dart';
import 'app_controls.dart';
import 'app_style.dart';
import 'empty_state.dart';

class PickerOption<T> {
  final T? value;
  final String label;
  final String? subtitle;
  final String? selectedLabel;
  final String? searchText;

  const PickerOption(
    this.value,
    this.label, {
    this.subtitle,
    this.selectedLabel,
    this.searchText,
  });
}

class SearchablePickerField<T> extends StatefulWidget {
  final String label;
  final T? value;
  final List<PickerOption<T>> options;
  final ValueChanged<T?> onChanged;
  final String searchHint;

  final Widget? labelAction;

  final bool searchStyle;

  final bool filterStyle;

  final bool showLabel;

  final ValueChanged<bool>? onFocusChanged;

  const SearchablePickerField({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.searchHint = 'Buscar',
    this.labelAction,
    this.searchStyle = false,
    this.filterStyle = false,
    this.showLabel = true,
    this.onFocusChanged,
  });

  @override
  State<SearchablePickerField<T>> createState() =>
      _SearchablePickerFieldState<T>();
}

class _SearchablePickerFieldState<T> extends State<SearchablePickerField<T>>
    with WidgetsBindingObserver {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Timer? _revealTimer;
  SearchIndex<PickerOption<T>>? _index;
  List<PickerOption<T>>? _indexSource;

  SearchIndex<PickerOption<T>> get _optionIndex {
    if (_index == null || !identical(_indexSource, widget.options)) {
      _indexSource = widget.options;
      _index = SearchIndex(
        widget.options,
        (o) => '${o.label} ${o.subtitle ?? ''} ${o.searchText ?? ''}',
      );
    }
    return _index!;
  }

  String get _selectedLabel {
    for (final option in widget.options) {
      if (option.value == widget.value) return option.selectedLabel ?? option.label;
    }
    return '';
  }

  String _fitted(String label) {
    final render = _focus.context
        ?.findAncestorStateOfType<EditableTextState>()
        ?.renderEditable;
    if (label.isEmpty || render == null || !render.hasSize) return label;
    final width = render.size.width - render.cursorWidth;
    final style = render.text?.style;
    double measure(String text) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: render.textDirection,
        textScaler: render.textScaler,
        maxLines: 1,
      )..layout();
      final result = painter.width;
      painter.dispose();
      return result;
    }

    if (measure(label) <= width) return label;
    var low = 0;
    var high = label.length;
    while (low < high) {
      final mid = (low + high + 1) ~/ 2;
      if (measure('${label.substring(0, mid).trimRight()}…') <= width) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return '${label.substring(0, low).trimRight()}…';
  }

  void _syncDisplay() {
    if (!mounted || _focus.hasFocus) return;
    final text = _fitted(_selectedLabel);
    if (_controller.text != text) _controller.text = text;
  }

  void _syncDisplayAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncDisplay());
  }

  @override
  void initState() {
    super.initState();
    _controller.text = _selectedLabel;
    _focus.addListener(_onFocusChange);
    WidgetsBinding.instance.addObserver(this);
    _syncDisplayAfterLayout();
  }

  @override
  void didUpdateWidget(SearchablePickerField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncDisplayAfterLayout();
  }

  @override
  void dispose() {
    _revealTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _focus.removeListener(_onFocusChange);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeMetrics() => _reveal();

  void _onFocusChange() {
    widget.onFocusChanged?.call(_focus.hasFocus);
    if (_focus.hasFocus) {
      _controller.clear();
      setState(() {});
    } else {
      _controller.text = _selectedLabel;
      setState(() {});
      _syncDisplayAfterLayout();
    }
  }

  void _reveal() {
    _revealTimer?.cancel();
    _revealTimer = Timer(const Duration(milliseconds: 120), () {
      if (!mounted || !_focus.hasFocus) return;
      revealFieldAtTop(context);
    });
  }

  void _onQuery(String value) {
    final opening = value.trim().isNotEmpty;
    setState(() {});
    if (!opening) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _focus.hasFocus) revealFieldAtTop(context);
    });
  }

  PickerOption<T>? get _noneOption {
    for (final option in widget.options) {
      if (option.value == null) return option;
    }
    return null;
  }

  InputDecoration _decoration(
    BuildContext context,
    String? labelText,
    bool focused,
    String query,
  ) {
    final none = _noneOption;
    final clear = focused && query.isNotEmpty
        ? IconButton(
            tooltip: 'Borrar búsqueda',
            icon: Icon(
              Icons.close_rounded,
              color: AppColors.textSecondary,
              size: AppIconSize.s18,
            ),
            onPressed: () {
              _controller.clear();
              setState(() {});
            },
          )
        : !focused && widget.value != null && none != null
        ? IconButton(
            tooltip: 'Quitar selección',
            icon: Icon(
              Icons.close_rounded,
              color: AppColors.textSecondary,
              size: AppIconSize.s18,
            ),
            onPressed: () => _choose(none),
          )
        : null;
    if (widget.filterStyle) {
      return appFilterFieldDecoration(
        context,
        hintText: widget.searchHint,
        active: widget.value != null,
        suffixIcon: clear,
      );
    }
    if (widget.searchStyle) {
      return appSearchDecoration(
        context,
        hintText: widget.searchHint,
        labelText: labelText,
        suffixIcon: clear,
      );
    }
    return InputDecoration(
      labelText: labelText,
      hintText: widget.searchHint,
      prefixIcon: Icon(
        Icons.search_rounded,
        color: AppColors.textSecondary,
        size: AppIconSize.s20,
      ),
      suffixIcon: clear,
    );
  }

  Widget _sized(Widget field) => widget.searchStyle || widget.filterStyle
      ? SizedBox(height: AppMetrics.controlHeight, child: field)
      : field;

  void _choose(PickerOption<T> option) {
    _controller.text = option.selectedLabel ?? option.label;
    widget.onChanged(option.value);
    _focus.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final focused = _focus.hasFocus;
    final query = _controller.text;
    final hasQuery = focused && query.trim().isNotEmpty;
    final visible = hasQuery
        ? _optionIndex.search(query)
        : const <Never>[];

    return TextFieldTapRegion(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LabeledField(
            label: widget.label,
            inset: widget.searchStyle || widget.filterStyle ? 0 : AppSpacing.s4,
            hidden: !widget.showLabel,
            action: widget.labelAction,
            builder: (labelText) => _sized(TextField(
            controller: _controller,
            focusNode: _focus,
            onTapOutside: (_) => _focus.unfocus(),
            textInputAction: TextInputAction.search,
            scrollPadding: EdgeInsets.zero,
            style: widget.filterStyle
                ? filterFieldStyle(
                    context,
                    active: widget.value != null && !focused,
                  )
                : null,
            textAlignVertical:
                widget.filterStyle ? TextAlignVertical.center : null,
            onChanged: _onQuery,
            decoration: _decoration(context, labelText, focused, query),
          ))),
          if (hasQuery) ...[
            const SizedBox(height: AppSpacing.s8),
            Container(
              key: const ValueKey('picker-results'),
              constraints: const BoxConstraints(maxHeight: AppExtent.e240),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppMetrics.groupRadius),
                border: Border.all(color: AppColors.border),
              ),
              child: _results(context, visible),
            ),
          ],
        ],
      ),
    );
  }

  Widget _results(BuildContext context, List<PickerOption<T>> visible) {
    if (visible.isEmpty) return const AppEmptyState.noMatch(compact: true);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.all(AppSpacing.s8),
      children: [for (final option in visible) _buildTile(context, option)],
    );
  }

  Widget _buildTile(BuildContext context, PickerOption<T> option) {
    final isSelected = option.value == widget.value;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.s12),
      title: Text(
        option.label,
        style: AppText.rowSubtitle(context, color: AppColors.textPrimary)
            .copyWith(fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500),
      ),
      subtitle: option.subtitle == null
          ? null
          : Text(option.subtitle!, style: AppText.footnote(context)),
      trailing: isSelected
          ? Icon(Icons.check_rounded, color: AppColors.cyanDark)
          : null,
      onTap: () => _choose(option),
    );
  }
}
