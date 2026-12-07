import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/module_permission_provider.dart';
import '../pages/business_intelligence_page.dart';
import '../pages/reports_page.dart';
import 'module_tab_page.dart';
import 'nav_resolver.dart';

class ReportesBiTabPage extends ConsumerWidget {
  const ReportesBiTabPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modules = ref.watch(readableModulesProvider).valueOrNull ?? const [];
    final cards = resolveReportesCards(modules);
    final title = navTabLabel(NavGroupId.reportes, modules);
    final segments = [
      for (final card in cards)
        switch (card) {
          ReportesCard.reportes => TabSegment(
            id: 'reportes',
            label: 'Reportes',
            body: (_) => const SizedBox.shrink(),
          ),
          ReportesCard.businessIntelligence => TabSegment(
            id: 'bi',
            label: 'Business Intelligence',
            body: (_) => const SizedBox.shrink(),
          ),
        },
    ];
    if (segments.isEmpty) {
      return ModuleTabPage(
        group: NavGroupId.reportes,
        title: title,
        segments: const [],
        emptyIcon: Icons.bar_chart_rounded,
        emptyText:
            'Esta cuenta no tiene acceso a reportes ni business intelligence.',
      );
    }
    final segment = selectedSegment(
      segments,
      ref.watch(tabSegmentProvider(NavGroupId.reportes)),
    );
    final selector = segments.length < 2
        ? null
        : ModuleSegmentSelector(
            segments: segments,
            selectedId: segment.id,
            onChanged: (id) =>
                ref.read(tabSegmentProvider(NavGroupId.reportes).notifier).state =
                    id,
          );
    return segment.id == 'reportes'
        ? ReportsPage(key: const ValueKey('segment-reportes'), title: title, header: selector)
        : BusinessIntelligencePage(
            key: const ValueKey('segment-bi'),
            title: title,
            header: selector,
          );
  }
}
