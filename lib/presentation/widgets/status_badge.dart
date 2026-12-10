import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class StatusBadge extends StatelessWidget {
  final String label;
  final bool positive;
  final bool _neutral;
  final bool _quiet;

  const StatusBadge.purchaseType({super.key, required bool isMaterial})
    : label = isMaterial ? 'Material' : 'Gasto',
      positive = isMaterial,
      _neutral = true,
      _quiet = false;

  const StatusBadge.forState({
    super.key,
    required bool isActive,
    String activeLabel = 'Activo',
    String inactiveLabel = 'Inactivo',
  }) : label = isActive ? activeLabel : inactiveLabel,
       positive = isActive,
       _neutral = false,
       _quiet = false;

  const StatusBadge.neutral(this.label, {super.key})
    : positive = true,
      _neutral = true,
      _quiet = true;

  const StatusBadge.warning(this.label, {super.key})
    : positive = false,
      _neutral = false,
      _quiet = false;

  const StatusBadge.canceled({super.key, this.label = 'Cancelada'})
    : positive = false,
      _neutral = false,
      _quiet = false;

  static Color textColor(bool positive) =>
      positive ? AppColors.onSuccessSoft : AppColors.onErrorSoft;

  static Color backgroundColor(bool positive) =>
      positive ? AppColors.successSoft : AppColors.errorSoft;

  @override
  Widget build(BuildContext context) {
    final large = LargeBadges.of(context);
    final style = large
        ? Theme.of(context).textTheme.labelLarge?.copyWith(
            fontSize: AppMetrics.formLabelSize,
          )
        : Theme.of(context).textTheme.labelSmall;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: large ? AppSpacing.s14 : AppSpacing.s10,
        vertical: large ? AppSpacing.s6 : AppSpacing.s4,
      ),
      decoration: BoxDecoration(
        color: _quiet
            ? softFillOf(AppColors.cyanDark)
            : _neutral
            ? AppColors.blueSoft
            : backgroundColor(positive),
        borderRadius: BorderRadius.circular(AppFlat.fieldRadius),
      ),
      child: Text(
        label,
        style: style?.copyWith(
          fontWeight: FontWeight.w600,
          color: _quiet
              ? onSoftFillOf(AppColors.cyanDark)
              : _neutral
              ? AppColors.onBlueSoft
              : textColor(positive),
        ),
      ),
    );
  }
}

class LargeBadges extends InheritedWidget {
  const LargeBadges({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LargeBadges>() != null;

  @override
  bool updateShouldNotify(LargeBadges oldWidget) => false;
}
