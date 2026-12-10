import 'dart:io';

import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'app_style.dart';

String initialsOf(String name) {
  final words = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return '';
  String first(String w) {
    final match = RegExp('[A-Za-z0-9À-ÿ]').firstMatch(w);
    return match == null ? w.substring(0, 1) : match.group(0)!;
  }

  if (words.length == 1) {
    final letters = words.first.replaceAll(RegExp('[^A-Za-z0-9À-ÿ]'), '');
    final text = letters.isEmpty ? words.first : letters;
    return text.substring(0, text.length < 2 ? text.length : 2).toUpperCase();
  }
  return (first(words[0]) + first(words[1])).toUpperCase();
}

class RecordLeading extends StatelessWidget {
  final String? imagePath;
  final String name;
  final IconData? icon;
  final Color? iconColor;

  const RecordLeading({
    super.key,
    required this.name,
    this.imagePath,
  }) : icon = null,
       iconColor = null;

  const RecordLeading.icon(
    IconData this.icon, {
    super.key,
    this.iconColor,
  }) : name = '',
       imagePath = null;

  Widget _fill(BuildContext context) {
    final accent = iconColor ?? AppColors.cyanDark;
    final glyph = icon;
    return Container(
      width: AppMetrics.leadingSize,
      height: AppMetrics.leadingSize,
      alignment: Alignment.center,
      color: softFillOf(accent),
      child: glyph != null
          ? Icon(glyph, size: AppIconSize.s20, color: onSoftFillOf(accent))
          : Text(
              initialsOf(name),
              maxLines: 1,
              textScaler: MediaQuery.textScalerOf(
                context,
              ).clamp(maxScaleFactor: 1.2),
              style: AppText.rowTitle(
                context,
                color: onSoftFillOf(accent),
              ).copyWith(
                fontSize: AppMetrics.leadingTextSize,
                fontWeight: FontWeight.w700,
                height: AppLineHeight.tight,
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final path = imagePath;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppMetrics.leadingRadius),
      child: path != null
          ? Image.file(
              File(path),
              width: AppMetrics.leadingSize,
              height: AppMetrics.leadingSize,
              fit: BoxFit.cover,
              errorBuilder: (context, _, _) => _fill(context),
            )
          : _fill(context),
    );
  }
}

class CompactRecordRow extends StatelessWidget {
  final String title;
  final String? titleSuffix;
  final Color? titleColor;
  final String? subtitle;
  final String? subtitleSuffix;
  final Widget? leading;
  final String? value;
  final bool canceled;
  final Widget? badge;
  final Widget? accessory;
  final VoidCallback? onTap;

  const CompactRecordRow({
    super.key,
    required this.title,
    this.titleSuffix,
    this.titleColor,
    this.subtitle,
    this.subtitleSuffix,
    this.leading,
    this.value,
    this.canceled = false,
    this.badge,
    this.accessory,
    this.onTap,
  });

  Widget _title(BuildContext context) {
    final style = AppText.rowTitle(
      context,
      color: titleColor ?? (canceled ? AppColors.textSecondary : null),
    ).copyWith(fontWeight: FontWeight.w500);
    final suffix = titleSuffix;
    final main = Text(
      title,
      style: style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    if (suffix == null) return main;
    return Row(
      children: [
        Flexible(child: main),
        const SizedBox(width: AppSpacing.s6),
        Text(
          suffix,
          maxLines: 1,
          softWrap: false,
          style: AppText.rowSubtitle(
            context,
            color: AppColors.textMuted,
          ).copyWith(fontSize: AppMetrics.formLabelSize),
        ),
      ],
    );
  }

  Widget _subtitle(BuildContext context, String detail) {
    final style = AppText.rowSubtitle(context);
    final main = Text(
      detail,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    final suffix = subtitleSuffix;
    if (suffix == null) return main;
    return Row(
      children: [
        Flexible(child: main),
        Text(suffix, maxLines: 1, softWrap: false, style: style),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final lead = leading;
    final detail = subtitle;
    final amount = value;
    final status = badge;
    final hasTrailing = amount != null || status != null;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppMetrics.rowMinHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s16,
            vertical: AppSpacing.s10,
          ),
          child: Row(
            children: [
              if (lead != null) ...[
                lead,
                const SizedBox(width: AppSpacing.s12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _title(context),
                    if (detail != null && detail.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.s2),
                      _subtitle(context, detail),
                    ],
                  ],
                ),
              ),
              if (hasTrailing) ...[
                const SizedBox(width: AppSpacing.s12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (amount != null) RecordValue(amount, canceled: canceled),
                    if (amount != null && status != null)
                      const SizedBox(height: AppSpacing.s4),
                    ?status,
                  ],
                ),
              ],
              ?accessory,
            ],
          ),
        ),
      ),
    );
  }
}

class RecordRow extends StatelessWidget {
  final String title;
  final String? titleSuffix;
  final Color? titleColor;
  final List<Widget> details;
  final Widget? pill;
  final Widget? trailing;
  final Widget? thumb;
  final Widget? below;
  final VoidCallback? onTap;

  const RecordRow({
    super.key,
    required this.title,
    this.titleSuffix,
    this.titleColor,
    this.details = const [],
    this.pill,
    this.trailing,
    this.thumb,
    this.below,
    this.onTap,
  });

  Widget _title(BuildContext context) {
    final style = AppText.rowTitle(context, color: titleColor);
    final suffix = titleSuffix;
    if (suffix == null) return Text(title, style: style);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.s6,
      children: [
        Text(title, style: style),
        Text(
          suffix,
          maxLines: 1,
          softWrap: false,
          style: AppText.rowSubtitle(
            context,
            color: AppColors.textMuted,
          ).copyWith(fontSize: AppMetrics.formLabelSize),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasThumb = thumb != null;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppMetrics.rowMinHeight),
        child: Center(
          child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.s16,
            vertical: hasThumb ? AppSpacing.s14 : AppSpacing.s12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (hasThumb) ...[
                    thumb!,
                    const SizedBox(width: AppSpacing.s12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _title(context),
                        for (final detail in details) ...[
                          const SizedBox(height: AppSpacing.s2),
                          detail,
                        ],
                        if (pill != null) ...[
                          const SizedBox(height: AppSpacing.s6),
                          pill!,
                        ],
                      ],
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: AppSpacing.s8),
                    trailing!,
                  ],
                  const SizedBox(width: AppSpacing.s4),
                  const AppChevron(),
                ],
              ),
              if (below != null)
                Padding(
                  padding: EdgeInsets.only(
                    left: hasThumb ? AppFlat.thumbSize + AppSpacing.s12 : 0,
                    top: AppSpacing.s10,
                  ),
                  child: below,
                ),
            ],
          ),
          ),
        ),
      ),
    );
  }
}

Color get imagePlaceholderColor => softFillOf(AppColors.cyanDark);

class RecordThumb extends StatelessWidget {
  final String? imagePath;
  final IconData icon;
  final double size;

  const RecordThumb({
    super.key,
    required this.icon,
    this.imagePath,
    this.size = AppFlat.thumbSize,
  });

  Widget _placeholder() => Container(
    width: size,
    height: size,
    color: imagePlaceholderColor,
    child: Icon(icon, color: AppColors.cyanDark, size: size * 0.45),
  );

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppFlat.thumbRadius),
      child: imagePath != null
          ? Image.file(
              File(imagePath!),
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _placeholder(),
            )
          : _placeholder(),
    );
  }
}

class RecordLine extends StatelessWidget {
  final String text;
  final int? maxLines;
  final Color? color;

  const RecordLine(this.text, {super.key, this.maxLines, this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: AppText.rowSubtitle(context, color: color),
    );
  }
}

class RecordPrice extends StatelessWidget {
  final String text;

  const RecordPrice(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      softWrap: false,
      style: AppText.rowSubtitle(
        context,
        color: AppColors.textPrimary,
      ).copyWith(fontSize: AppMetrics.formLabelSize, fontWeight: FontWeight.w600),
    );
  }
}

class RecordValue extends StatelessWidget {
  final String text;
  final bool canceled;

  const RecordValue(this.text, {super.key, this.canceled = false});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      softWrap: false,
      textAlign: TextAlign.end,
      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
      style:
          AppText.rowTitle(
            context,
            color: canceled ? AppColors.textMuted : AppColors.textPrimary,
          ).copyWith(
            fontWeight: FontWeight.w600,
            decoration: canceled ? TextDecoration.lineThrough : null,
            decorationColor: AppColors.textMuted,
          ),
    );
  }
}
