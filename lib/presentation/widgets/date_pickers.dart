import 'package:flutter/material.dart';
import '../../application/date_range_filter.dart';
import '../../theme/app_theme.dart';
import 'focus_utils.dart';
import '../../config/app_clock.dart';

Future<DateTime?> pickFilterDate(
  BuildContext context, {
  DateTime? initial,
}) {
  dismissKeyboard();
  final today = dateOnly(appNow());
  var start = dateOnly(initial ?? today);
  if (start.isAfter(today)) start = today;
  if (start.isBefore(filterFirstDate)) start = filterFirstDate;
  return showAppDatePicker(
    context,
    initialDate: start,
    firstDate: filterFirstDate,
    lastDate: today,
  );
}

ButtonStyle _pickerButtonStyle({
  required Color background,
  required Color foreground,
  required double endGap,
}) {
  final radius = BorderRadius.circular(AppButtons.radius);
  return TextButton.styleFrom(
    foregroundColor: foreground,
    backgroundColor: Colors.transparent,
    overlayColor: Colors.transparent,
    splashFactory: NoSplash.splashFactory,
    minimumSize: Size.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
    textStyle: const TextStyle(
      fontSize: AppMetrics.buttonTextSize,
      fontWeight: FontWeight.w600,
    ),
    shape: RoundedRectangleBorder(borderRadius: radius),
    backgroundBuilder: (context, states, child) => Padding(
      padding: EdgeInsetsDirectional.only(end: endGap, bottom: AppSpacing.s12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: AppExtent.e96,
          minHeight: AppMetrics.segmentedHeight,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: states.contains(WidgetState.pressed)
                ? background.withValues(alpha: AppOpacity.a70)
                : background,
            borderRadius: radius,
          ),
          child: child,
        ),
      ),
    ),
  );
}

DatePickerThemeData get _appDatePickerTheme => DatePickerThemeData(
  backgroundColor: AppColors.surface,
  surfaceTintColor: Colors.transparent,
  headerForegroundColor: AppColors.isDark ? AppColors.textPrimary : null,
  todayBorder: BorderSide.none,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppMetrics.groupRadius),
  ),
  cancelButtonStyle: _pickerButtonStyle(
    background: AppColors.neutralButton,
    foreground: AppColors.textPrimary,
    endGap: AppSpacing.s4,
  ),
  confirmButtonStyle: _pickerButtonStyle(
    background: AppColors.cyanDark,
    foreground: AppColors.onDark,
    endGap: AppSpacing.s8,
  ),
);

Future<DateTime?> showAppDatePicker(
  BuildContext context, {
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  dismissKeyboard();
  return showDatePicker(
    context: context,
    initialDate: initialDate,
    firstDate: firstDate,
    lastDate: lastDate,
    cancelText: 'Cancelar',
    confirmText: 'Aceptar',
    builder: (ctx, child) => Theme(
      data: Theme.of(ctx).copyWith(
        colorScheme: AppColors.isDark
            ? Theme.of(ctx).colorScheme
            : ColorScheme.light(primary: AppColors.cyanDark),
        datePickerTheme: _appDatePickerTheme,
      ),
      child: child!,
    ),
  );
}

void showDateRangeError(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

