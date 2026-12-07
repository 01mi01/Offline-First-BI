import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../theme/app_theme.dart';
import '../widgets/app_controls.dart';
import '../widgets/app_group.dart';
import '../widgets/app_style.dart';
import '../widgets/empty_state.dart';
import '../widgets/profile_button.dart';
import '../widgets/screen_header.dart';
import 'nav_resolver.dart';

class TabSegment {
  final String id;
  final String label;
  final WidgetBuilder body;
  final WidgetBuilder? header;

  const TabSegment({
    required this.id,
    required this.label,
    required this.body,
    this.header,
  });
}

final tabSegmentProvider = StateProvider.family<String?, NavGroupId>(
  (ref, group) => null,
);

TabSegment selectedSegment(List<TabSegment> segments, String? id) =>
    segments.where((s) => s.id == id).firstOrNull ?? segments.first;

class ModuleSegmentSelector extends StatelessWidget {
  final List<TabSegment> segments;
  final String selectedId;
  final ValueChanged<String> onChanged;

  const ModuleSegmentSelector({
    super.key,
    required this.segments,
    required this.selectedId,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    if (segments.length < 2) return const SizedBox.shrink();
    return Padding(
      key: const ValueKey('module-segment-selector'),
      padding: const EdgeInsets.fromLTRB(
        AppHeader.sidePadding,
        0,
        AppHeader.sidePadding,
        AppSpacing.s4,
      ),
      child: AppSegmented<String>(
        segments: [for (final s in segments) AppSegment(s.id, s.label)],
        selected: selectedId,
        onChanged: onChanged,
      ),
    );
  }
}

class SubPageLink extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const SubPageLink({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AppSection(
      padding: const EdgeInsets.fromLTRB(
        AppHeader.sidePadding,
        AppSpacing.s8,
        AppHeader.sidePadding,
        0,
      ),
      children: [
        AppRow(
          key: ValueKey('sub-page-$label'),
          leading: AppTile(
            icon: icon,
            color: softFillOf(AppColors.cyanDark),
            iconColor: onSoftFillOf(AppColors.cyanDark),
          ),
          title: label,
          trailing: const AppChevron(),
          onTap: onTap,
        ),
      ],
    );
  }
}

class ModuleTabPage extends ConsumerWidget {
  final NavGroupId group;
  final String title;
  final List<TabSegment> segments;
  final IconData emptyIcon;
  final String emptyText;

  const ModuleTabPage({
    super.key,
    required this.group,
    required this.title,
    required this.segments,
    required this.emptyIcon,
    required this.emptyText,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (segments.isEmpty) {
      return ScreenScaffold(
        title: title,
        actions: const [ProfileButton()],
        body: AppEmptyState.hint(icon: emptyIcon, text: emptyText),
      );
    }
    final segment = selectedSegment(segments, ref.watch(tabSegmentProvider(group)));
    final header = segment.header;
    return ScreenScaffold(
      title: title,
      actions: const [ProfileButton()],
      bottom: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ModuleSegmentSelector(
            segments: segments,
            selectedId: segment.id,
            onChanged: (id) =>
                ref.read(tabSegmentProvider(group).notifier).state = id,
          ),
          if (header != null) header(context),
        ],
      ),
      body: KeyedSubtree(
        key: ValueKey('segment-${segment.id}'),
        child: segment.body(context),
      ),
    );
  }
}
