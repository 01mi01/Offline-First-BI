import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'app_group.dart';
import 'app_style.dart';

class AppListCard extends StatelessWidget {
  final List<Widget> children;

  const AppListCard({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s4),
      clipBehavior: Clip.antiAlias,
      decoration: AppCards.decoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: AppStroke.hairline,
                thickness: AppStroke.hairline,
                indent: AppMetrics.dividerIndentWithIcon,
                color: AppColors.separator,
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

class AppListRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color? iconBackground;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool chevron;
  final VoidCallback? onTap;

  const AppListRow({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.title,
    this.iconBackground,
    this.subtitle,
    this.trailing,
    this.chevron = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppExtent.e64),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.s16,
            vertical: AppSpacing.s10,
          ),
          child: Row(
            children: [
              AppTile(
                icon: icon,
                size: AppExtent.e44,
                iconSize: AppIconSize.s22,
                color: iconBackground ?? softFillOf(iconColor),
                iconColor: onSoftFillOf(iconColor),
              ),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppText.rowTitle(context)),
                    if (subtitle != null) ...[
                      const SizedBox(height: AppSpacing.s2),
                      Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.rowSubtitle(context),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpacing.s8),
                trailing!,
              ],
              if (chevron) ...[
                const SizedBox(width: AppSpacing.s4),
                const AppChevron(),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
