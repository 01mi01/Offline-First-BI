import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'focus_utils.dart';

class AppMenuOption<T> {
  final T value;
  final String label;
  final IconData? icon;
  final Color? iconColor;
  final Key? key;

  const AppMenuOption(
    this.value,
    this.label, {
    this.icon,
    this.iconColor,
    this.key,
  });
}

class AppMenuButton<T> extends StatelessWidget {
  final List<AppMenuOption<T>> options;
  final T? selected;
  final ValueChanged<T> onSelected;
  final Widget child;
  final String? tooltip;
  final bool enabled;
  final double textInset;
  final bool matchWidth;

  const AppMenuButton({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    required this.child,
    this.tooltip,
    this.enabled = true,
    this.textInset = AppSpacing.s20,
    this.matchWidth = true,
  });

  PopupMenuButton<int> _menu(BoxConstraints? anchor) => PopupMenuButton<int>(
    enabled: enabled,
    tooltip: tooltip,
    position: PopupMenuPosition.under,
    constraints: BoxConstraints(
      minWidth: anchor?.maxWidth ?? AppExtent.e180,
      maxWidth: anchor?.maxWidth ?? double.infinity,
      maxHeight: AppMetrics.menuMaxHeight,
    ),
    color: AppColors.menuSurface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppMetrics.groupRadius),
    ),
    onSelected: (i) => onSelected(options[i].value),
    itemBuilder: (context) => [
      for (var i = 0; i < options.length; i++)
        PopupMenuItem<int>(
          key: options[i].key,
          value: i,
          padding: EdgeInsets.symmetric(horizontal: textInset),
          child: Row(
            children: [
              if (options[i].icon != null) ...[
                Icon(
                  options[i].icon,
                  size: AppIconSize.s20,
                  color: options[i].iconColor ?? AppColors.textSecondary,
                ),
                const SizedBox(width: AppSpacing.s12),
              ],
              Expanded(child: Text(options[i].label)),
              if (options[i].value == selected) ...[
                const SizedBox(width: AppSpacing.s8),
                Icon(
                  Icons.check_rounded,
                  size: AppIconSize.s20,
                  color: AppColors.cyanDark,
                ),
              ],
            ],
          ),
        ),
    ],
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) {
        if (enabled) dismissKeyboard();
      },
      child: matchWidth
          ? LayoutBuilder(
              builder: (context, constraints) => _menu(constraints),
            )
          : _menu(null),
    );
  }
}
