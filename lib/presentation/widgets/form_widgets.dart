import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'form_sheet_route.dart';
import 'app_group.dart';
import 'app_sheet.dart';
import 'app_menu.dart';
import 'record_list.dart' show imagePlaceholderColor;
import 'app_style.dart';
import 'form_style.dart';

class LabeledField extends StatelessWidget {
  final String label;
  final Widget Function(String? labelText) builder;
  final double inset;
  final bool hidden;
  final Widget? action;

  const LabeledField({
    super.key,
    required this.label,
    required this.builder,
    this.inset = AppSpacing.s4,
    this.hidden = false,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    if (hidden) return builder(null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FormSectionLabel(
          label,
          action: action,
          inset: math.max(0.0, inset),
        ),
        SizedBox(height: action == null ? AppSpacing.s6 : 0),
        builder(null),
      ],
    );
  }
}

const double _actionRowHeight = AppMetrics.presetHeight;

class FormSectionLabel extends StatelessWidget {
  final String text;
  final Widget? action;
  final double inset;

  const FormSectionLabel(
    this.text, {
    super.key,
    this.action,
    this.inset = AppSpacing.s4,
  });

  @override
  Widget build(BuildContext context) {
    final label = Padding(
      padding: EdgeInsets.only(left: inset),
      child: Text(
        text,
        style: AppFormTheme.isActive(context)
            ? AppText.formLabel(context)
            : Theme.of(context).textTheme.labelMedium?.copyWith(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
      ),
    );
    if (action == null) return label;
    return SizedBox(
      height: _actionRowHeight,
      child: Row(
        children: [
          Expanded(child: label),
          action!,
        ],
      ),
    );
  }
}

class CollapsibleFormSection extends StatelessWidget {
  final String title;
  final String? summary;
  final bool expanded;
  final ValueChanged<bool> onChanged;
  final List<Widget> children;

  const CollapsibleFormSection({
    super.key,
    required this.title,
    required this.expanded,
    required this.onChanged,
    required this.children,
    this.summary,
  });

  @override
  Widget build(BuildContext context) {
    final detail = summary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppMetrics.groupRadius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('collapsible-$title'),
            onTap: () => onChanged(!expanded),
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
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            style: AppText.rowTitle(
                              context,
                            ).copyWith(fontWeight: FontWeight.w500),
                          ),
                          if (!expanded && detail != null && detail.isNotEmpty)
                            Text(
                              detail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.rowSubtitle(context),
                            ),
                        ],
                      ),
                    ),
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0,
                      duration: AppMotion.expand,
                      child: Icon(
                        Icons.expand_more_rounded,
                        color: AppColors.textSecondary,
                        size: AppIconSize.s24,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: AppMotion.expand,
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: Offstage(
            offstage: !expanded,
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.s16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class FormAddButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String label;

  const FormAddButton({
    super.key,
    required this.onPressed,
    this.label = 'Agregar',
  });

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.add_rounded, size: AppIconSize.s18),
      label: Text(label),
      style: TextButton.styleFrom(
        foregroundColor: AppColors.cyanDark,
        minimumSize: const Size(AppMetrics.minTap, _actionRowHeight),
        tapTargetSize: MaterialTapTargetSize.padded,
        textStyle: AppText.formLabel(context),
      ),
    );
  }
}

class LineRemoveButton extends StatelessWidget {
  final String tooltip;
  final VoidCallback? onPressed;

  const LineRemoveButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      icon: Icon(
        Icons.remove_circle_rounded,
        size: AppIconSize.s24,
        color: AppColors.error,
      ),
      onPressed: onPressed,
    );
  }
}

class AppDateField extends StatelessWidget {
  final String label;
  final String? valueText;
  final String hint;
  final VoidCallback onTap;
  final VoidCallback? onClear;
  final String? errorText;

  const AppDateField({
    super.key,
    required this.label,
    required this.valueText,
    required this.onTap,
    this.hint = 'Seleccionar',
    this.onClear,
    this.errorText,
  });

  @override
  Widget build(BuildContext context) {
    final text = valueText;
    return LabeledField(
      label: label,
      builder: (_) => InkWell(
        borderRadius: BorderRadius.circular(AppMetrics.groupRadius),
        onTap: onTap,
        child: InputDecorator(
          isEmpty: text == null,
          baseStyle: Theme.of(
            context,
          ).textTheme.bodyLarge?.copyWith(color: AppColors.textPrimary),
          decoration: InputDecoration(
            hintText: hint,
            errorText: errorText,
            prefixIcon: Icon(
              Icons.calendar_today_rounded,
              color: AppColors.textSecondary,
              size: AppIconSize.s20,
            ),
            suffixIcon: text != null && onClear != null
                ? IconButton(
                    tooltip: 'Quitar fecha',
                    icon: Icon(
                      Icons.close_rounded,
                      color: AppColors.textSecondary,
                      size: AppIconSize.s18,
                    ),
                    onPressed: onClear,
                  )
                : null,
          ),
          child: Text(
            text ?? '',
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(color: AppColors.textPrimary),
          ),
        ),
      ),
    );
  }
}

class DropdownOption<T> {
  final T? value;
  final String label;

  const DropdownOption(this.value, this.label);
}

class AppDropdownField<T> extends FormField<T> {
  AppDropdownField({
    super.key,
    required String label,
    required T? value,
    required List<DropdownOption<T>> options,
    required ValueChanged<T?>? onChanged,
    super.validator,
    String? helperText,
    String? hint,
  }) : super(
         initialValue: value,
         autovalidateMode: AutovalidateMode.onUserInteraction,
         builder: (state) {
           final selected = options
               .where((o) => o.value == state.value)
               .firstOrNull;
           return LabeledField(
             label: label,
             builder: (_) => AppMenuButton<int>(
                 enabled: onChanged != null,
                 tooltip: label,
                 options: [
                   for (var i = 0; i < options.length; i++)
                     AppMenuOption<int>(i, options[i].label),
                 ],
                 selected: options.indexWhere((o) => o.value == state.value),
                 onSelected: (i) {
                   state.didChange(options[i].value);
                   onChanged?.call(options[i].value);
                 },
                 child: InputDecorator(
                   isEmpty: selected == null,
                   baseStyle: Theme.of(
                     state.context,
                   ).textTheme.bodyLarge?.copyWith(color: AppColors.textPrimary),
                   decoration: InputDecoration(
                     hintText: hint,
                     helperText: helperText,
                     errorText: state.errorText,
                     suffixIcon: Icon(
                       Icons.unfold_more_rounded,
                       color: AppColors.textSecondary,
                     ),
                   ),
                   child: Text(
                     selected?.label ?? '',
                     maxLines: 1,
                     overflow: TextOverflow.ellipsis,
                     style: Theme.of(state.context).textTheme.bodyLarge?.copyWith(
                       color: AppColors.textPrimary,
                     ),
                   ),
                 ),
             ),
           );
         },
       );
}

class FormActions extends StatelessWidget {
  final String primaryLabel;
  final VoidCallback? onPrimary;
  final bool loading;
  final bool busy;
  final bool requireChanges;
  final Widget? destructive;

  const FormActions({
    super.key,
    required this.primaryLabel,
    required this.onPrimary,
    this.loading = false,
    this.busy = false,
    this.requireChanges = false,
    this.destructive,
  });

  Widget _button(bool enabled) => ElevatedButton(
    key: const ValueKey('form-primary'),
    onPressed: loading || busy || !enabled ? null : onPrimary,
    child: loading
        ? SizedBox(
            height: AppSpacing.s20,
            width: AppSpacing.s20,
            child: CircularProgressIndicator(
              color: AppColors.onDark,
              strokeWidth: AppStroke.medium,
            ),
          )
        : Text(primaryLabel, maxLines: 1),
  );

  Widget _withDestructive(Widget primary) {
    final extra = destructive;
    if (extra == null) return primary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        extra,
        const SizedBox(height: AppButtons.stackGap),
        primary,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final dirty = requireChanges ? FormSheetScope.maybeOf(context)?.dirty : null;
    if (dirty == null) return _withDestructive(_button(true));
    return _withDestructive(
      ValueListenableBuilder<bool>(
        valueListenable: dirty,
        builder: (context, changed, _) => _button(changed),
      ),
    );
  }
}

class AppToggleRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const AppToggleRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return AppSection(
      padding: EdgeInsets.zero,
      children: [
        AppRow(
          title: title,
          subtitle: Text(subtitle, style: AppText.footnote(context)),
          trailing: Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: AppColors.cyanDark,
            activeTrackColor: AppColors.switchTrackOn,
            inactiveTrackColor: AppColors.border,
            inactiveThumbColor: AppColors.switchThumbOff,
            trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
          ),
        ),
      ],
    );
  }
}

enum PhotoAction { change, remove }

Future<PhotoAction?> showPhotoActions(
  BuildContext context, {
  required bool hasPhoto,
}) {
  return showAppSheet<PhotoAction>(
    context,
    builder: (sheetContext) => AppSheetScaffold(
      title: 'Foto',
      expand: false,
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.fromLTRB(
          0,
          AppSpacing.s8,
          0,
          AppSpacing.s24 + MediaQuery.paddingOf(sheetContext).bottom,
        ),
        children: [
          AppSection(
            dividerIndent: AppMetrics.dividerIndentWithTile,
            children: [
              AppRow(
                key: const ValueKey('photo-action-change'),
                leading: AppTile(
                  icon: Icons.photo_library_rounded,
                  color: softFillOf(AppColors.cyanDark),
                  iconColor: onSoftFillOf(AppColors.cyanDark),
                ),
                title: hasPhoto ? 'Cambiar foto' : 'Elegir foto',
                onTap: () => Navigator.pop(sheetContext, PhotoAction.change),
              ),
              if (hasPhoto)
                AppRow(
                  key: const ValueKey('photo-action-remove'),
                  leading: AppTile(
                    icon: Icons.delete_outline_rounded,
                    color: softFillOf(AppColors.error),
                    iconColor: onSoftFillOf(AppColors.error),
                  ),
                  title: 'Quitar foto',
                  titleColor: AppColors.error,
                  onTap: () => Navigator.pop(sheetContext, PhotoAction.remove),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

class AppPhotoSlot extends StatelessWidget {
  final String? imagePath;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  const AppPhotoSlot({
    super.key,
    required this.imagePath,
    required this.onPick,
    required this.onRemove,
  });

  static const double size = AppExtent.e100;

  Widget _placeholder() => Container(
    width: size,
    height: size,
    color: imagePlaceholderColor,
    child: Icon(
      Icons.add_a_photo_rounded,
      color: onSoftFillOf(AppColors.cyanDark),
      size: AppIconSize.s32,
    ),
  );

  Future<void> _open(BuildContext context) async {
    final action = await showPhotoActions(
      context,
      hasPhoto: imagePath != null,
    );
    switch (action) {
      case PhotoAction.change:
        onPick();
      case PhotoAction.remove:
        onRemove();
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final path = imagePath;
    return Center(
      child: Semantics(
        button: true,
        label: path == null ? 'Elegir foto' : 'Editar foto',
        child: GestureDetector(
          key: const ValueKey('photo-slot'),
          onTap: () => _open(context),
          child: SizedBox(
            width: size + AppSpacing.s8,
            height: size + AppSpacing.s8,
            child: Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppFlat.tileRadius),
                  child: path != null
                      ? Image.file(
                          File(path),
                          width: size,
                          height: size,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _placeholder(),
                        )
                      : _placeholder(),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    key: const ValueKey('photo-edit-badge'),
                    width: AppSheet.closeSize,
                    height: AppSheet.closeSize,
                    decoration: BoxDecoration(
                      color: AppColors.cyanDark,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.background,
                        width: AppStroke.medium,
                      ),
                    ),
                    child: Icon(
                      Icons.edit_rounded,
                      size: AppIconSize.s16,
                      color: AppColors.onDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
