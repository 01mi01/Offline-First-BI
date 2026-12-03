import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

class AppText {
  static TextStyle _base(BuildContext context) =>
      Theme.of(context).textTheme.bodyLarge ?? const TextStyle();

  static TextStyle rowTitle(BuildContext context, {Color? color}) =>
      _base(context).copyWith(
        fontSize: AppMetrics.rowTitleSize,
        color: color ?? AppColors.textPrimary,
        height: AppLineHeight.normal,
      );

  static TextStyle rowSubtitle(BuildContext context, {Color? color}) =>
      _base(context).copyWith(
        fontSize: AppMetrics.rowSubtitleSize,
        color: color ?? AppColors.textSecondary,
        height: AppLineHeight.normal,
      );

  static TextStyle header(BuildContext context) => _base(context).copyWith(
    fontSize: AppMetrics.headerSize,
    color: AppColors.textSecondary,
  );

  static TextStyle footnote(BuildContext context) => header(context);

  static TextStyle formLabel(BuildContext context) => _base(context).copyWith(
    fontSize: AppMetrics.formLabelSize,
    fontWeight: FontWeight.w600,
    color: AppColors.textSecondary,
  );

  static TextStyle link(BuildContext context) => _base(context).copyWith(
    fontSize: AppMetrics.rowTitleSize,
    color: AppColors.cyanDark,
  );

  static TextStyle navTitle(BuildContext context) => _base(context).copyWith(
    fontSize: AppMetrics.navTitleSize,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  static TextStyle largeTitle(BuildContext context) => _base(context).copyWith(
    fontSize: AppMetrics.largeTitleSize,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );
}

class AppChevron extends StatelessWidget {
  const AppChevron({super.key});

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.chevron_right_rounded,
      size: AppIconSize.s22,
      color: AppColors.chevron,
    );
  }
}

class MiddleEllipsisText extends StatelessWidget {
  final String text;
  final TextStyle? style;

  const MiddleEllipsisText(this.text, {super.key, this.style});

  bool _fits(String value, double width, TextScaler scaler) {
    final painter = TextPainter(
      text: TextSpan(text: value, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout(maxWidth: width);
    final fits = !painter.didExceedMaxLines;
    painter.dispose();
    return fits;
  }

  String _shorten(double width, TextScaler scaler) {
    if (_fits(text, width, scaler)) return text;
    final dot = text.lastIndexOf('.');
    final ext = dot > 0 ? text.substring(dot) : '';
    final base = dot > 0 ? text.substring(0, dot) : text;
    for (var keep = base.length - 1; keep > 1; keep--) {
      final head = (keep + 1) ~/ 2;
      final tail = keep - head;
      final candidate =
          '${base.substring(0, head)}…${base.substring(base.length - tail)}$ext';
      if (_fits(candidate, width, scaler)) return candidate;
    }
    return '…$ext';
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, constraints) => Text(
        _shorten(constraints.maxWidth, scaler),
        maxLines: 1,
        softWrap: false,
        style: style,
      ),
    );
  }
}

class AppSectionHeader extends StatelessWidget {
  final String text;

  const AppSectionHeader(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: AppSpacing.s16),
      child: Text(text, style: AppText.formLabel(context)),
    );
  }
}

class AppSectionTitle extends StatelessWidget {
  final String title;

  const AppSectionTitle(this.title, {super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.bold,
        color: AppColors.textPrimary,
      ),
    );
  }
}
