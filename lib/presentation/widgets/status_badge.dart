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
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.s10,
        vertical: AppSpacing.s4,
      ),
      decoration: BoxDecoration(
        color: _quiet
            ? AppColors.track
            : _neutral
            ? AppColors.blueSoft
            : backgroundColor(positive),
        borderRadius: BorderRadius.circular(AppFlat.fieldRadius),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w600,
          color: _quiet
              ? AppColors.textSecondary
              : _neutral
              ? AppColors.onBlueSoft
              : textColor(positive),
        ),
      ),
    );
  }
}
