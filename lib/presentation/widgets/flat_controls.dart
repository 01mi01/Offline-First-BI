import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class ViewModeButton extends StatelessWidget {
  final bool isGrid;
  final ValueChanged<bool> onChanged;

  const ViewModeButton({
    super.key,
    required this.isGrid,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final label = isGrid ? 'Ver como lista' : 'Vista de catálogo';
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: InkWell(
          key: const ValueKey('view-mode-button'),
          onTap: () => onChanged(!isGrid),
          borderRadius: BorderRadius.circular(AppMetrics.controlRadius),
          child: Container(
            width: AppMetrics.controlHeight,
            height: AppMetrics.controlHeight,
            decoration: BoxDecoration(
              color: AppColors.track,
              borderRadius: BorderRadius.circular(AppMetrics.controlRadius),
            ),
            child: Icon(
              isGrid ? Icons.view_agenda_rounded : Icons.grid_view_rounded,
              size: AppIconSize.s22,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
