import '../../config/quantity_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/auth_provider.dart';
import '../../application/bi_provider.dart';
import '../../application/client_provider.dart';
import '../../application/date_range_filter.dart';
import '../../application/home_dashboard.dart';
import '../../application/home_data_provider.dart';
import '../../application/module_permission_provider.dart';
import '../../application/home_period_provider.dart';
import '../../application/purchase_provider.dart';
import '../../application/report_provider.dart';
import '../../application/sale_provider.dart';
import '../../application/supplier_provider.dart';
import '../../application/sync_provider.dart';
import '../../application/today_provider.dart';
import '../../config/app_clock.dart';
import '../../models/bi_config.dart';
import '../../models/bi_models.dart';
import '../../models/purchase_model.dart';
import '../../models/report_filters.dart';
import '../../models/sale_model.dart';
import '../../theme/app_theme.dart';
import '../navigation/inventario_tab_page.dart';
import '../widgets/profile_button.dart';
import '../widgets/screen_header.dart';
import '../widgets/bi_charts.dart';
import '../widgets/bi_drilldown.dart';
import '../widgets/bi_insight_widgets.dart' show BiGroupedBars;
import '../widgets/home_widgets.dart';
import '../widgets/app_style.dart';
import '../widgets/kpi_grid.dart';
import 'business_intelligence_page.dart';
import 'reports_page.dart';
import 'sales_page.dart';
import '../widgets/empty_state.dart';

const String homeNothingToShowMessage =
    'No hay información disponible para mostrar en Inicio.';

const String homeNoModulesMessage =
    'Todavía no hay módulos habilitados para esta cuenta. '
    'Los permisos los asigna el administrador.';

const String homeShortcutsTitle = 'Acceso rápido';

List<AppKpi> homeOverviewKpis(HomeOverview overview) => [
  if (overview.activeProducts != null)
    AppKpi(
      key: 'productos',
      label: 'Productos activos',
      value: '${overview.activeProducts}',
      icon: Icons.inventory_2_rounded,
      color: AppColors.cyanDark,
    ),
  if (overview.lowStockProducts != null)
    AppKpi(
      key: 'stock-bajo',
      label: 'Stock bajo',
      value: '${overview.lowStockProducts}',
      icon: Icons.warning_amber_rounded,
      color: AppColors.error,
      background: AppColors.isDark ? null : AppColors.errorSoft,
    ),
  if (overview.activeMaterials != null)
    AppKpi(
      key: 'materiales',
      label: 'Materiales activos',
      value: '${overview.activeMaterials}',
      icon: Icons.palette_rounded,
      color: AppColors.blue,
    ),
  if (overview.upcomingEvents != null)
    AppKpi(
      key: 'eventos',
      label: 'Próximos eventos',
      value: '${overview.upcomingEvents}',
      icon: Icons.event_rounded,
      color: AppColors.success,
    ),
];

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<bool>(syncControllerProvider.select((s) => s.syncing), (
      previous,
      syncing,
    ) {
      if (previous != true || syncing) return;
      if (ref.read(saleProvider).error != null) {
        ref.read(saleProvider.notifier).load();
      }
      if (ref.read(purchaseProvider).error != null) {
        ref.read(purchaseProvider.notifier).load();
      }
    });
    final user = ref.watch(authProvider).user;
    final readable = ref.watch(readableModulesProvider).valueOrNull;
    final access = HomeAccess.from(readable ?? const []);
    final noModules = readable != null && readable.isEmpty;
    final period = ref.watch(homePeriodProvider);

    final saleState = ref.watch(saleProvider);
    final purchaseState = ref.watch(purchaseProvider);
    final loading = saleState.isLoading || purchaseState.isLoading;
    final failed = saleState.error != null || purchaseState.error != null;

    final today = ref.watch(todayProvider);
    final now = appNow();
    final filters = ReportFilters(
      startDate: period.start(today),
      endDate: today,
      datePreset: DatePreset.values.byName(period.name),
    );
    final query = BiQuery(filters: filters);
    final report = !loading && !failed
        ? ref.watch(homeReportProvider(query))
        : null;

    BiSummary summaryOf(ReportFilters f) {
      final reports = ref.watch(reportServiceProvider);
      return ref
          .watch(biServiceProvider)
          .summarize(
            sales: reports.summarizeSaleRows(
              ref.watch(homeSaleRowsProvider(f)),
            ),
            purchases: reports.summarizePurchases(
              ref.watch(homePurchasesProvider(f)),
            ),
          );
    }

    BiSummary? previous;
    HomeProfitSeries? profitSeries;
    if (report != null && access.profit) {
      final range = period.previous(today);
      previous = summaryOf(
        filters.copyWith(startDate: range.start, endDate: range.end),
      );
      profitSeries = buildProfitSeries(
        period: period,
        sales: [
          for (final r in ref.watch(homeSaleRowsProvider(filters)))
            (date: r.sale.date, amount: r.netAmount),
        ],
        expenses: [
          for (final p in ref.watch(homePurchasesProvider(filters)))
            (date: p.date, amount: p.totalAmount),
        ],
        now: now,
      );
    }

    void reload() {
      ref.read(saleProvider.notifier).load();
      ref.read(purchaseProvider.notifier).load();
    }

    final side = homeSidePadding(context);
    Widget padded(Widget child, {double bottom = AppSpacing.s16}) => Padding(
      padding: EdgeInsets.fromLTRB(side, 0, side, bottom),
      child: child,
    );

    Widget? hero;
    if (access.profit) {
      if (loading) {
        hero = const HomeLoadingCard();
      } else if (failed) {
        hero = HomeErrorCard(onRetry: reload);
      } else if (report != null && previous != null && profitSeries != null) {
        hero = HomeEntrance(
          child: HomeHeroCard(
            period: period,
            title: 'Ganancias ${period.ofLabel}',
            amount: formatMoney(report.summary.balance),
            change: HomeChange.of(
              report.summary.balance,
              previous.balance,
              versus: homeVersusLabel(period, period.previous(today).start),
            ),
            sales: report.summary.ingresos,
            expenses: report.summary.gastos,
            series: profitSeries,
          ),
        );
      }
    }

    final sections = <Widget Function(BuildContext)>[];

    if ((loading || failed) && !access.profit && access.needsReport) {
      sections.add(
        (_) => padded(
          loading
              ? const HomeLoadingCard()
              : HomeErrorCard(onRetry: reload),
        ),
      );
    }

    final shortcutItems = [
      for (final shortcut in access.shortcuts)
        HomeShortcutItem(
          shortcut: shortcut,
          icon: _iconFor(shortcut),
          onTap: () => _open(context, shortcut),
        ),
    ];
    if (shortcutItems.isNotEmpty) {
      sections.add(
        (_) => Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.s16),
          child: HomeEntrance(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(side, 0, side, AppSpacing.s8),
                  child: const AppSectionTitle(homeShortcutsTitle),
                ),
                HomeShortcutRow(items: shortcutItems),
              ],
            ),
          ),
        ),
      );
    }

    if (report != null) {
      final kpis = <AppKpi>[
        if (access.salesFigures)
          AppKpi(
            key: 'ventas',
            label: 'Ventas ${period.ofLabel}',
            value: formatMoney(report.summary.ingresos),
            icon: Icons.trending_up_rounded,
            color: AppColors.cyanDark,
          ),
        if (access.purchaseFigures)
          AppKpi(
            key: 'gastos',
            label: 'Gastos ${period.ofLabel}',
            value: formatMoney(report.summary.gastos),
            icon: Icons.trending_down_rounded,
            color: AppColors.error,
            background: AppColors.isDark ? null : AppColors.errorSoft,
          ),
        if (access.salesFigures)
          AppKpi(
            key: 'cantidad',
            label: 'Cantidad de ventas',
            value: '${report.ticket.salesCount}',
            icon: Icons.receipt_long_rounded,
            color: AppColors.success,
          ),
        if (access.profit)
          AppKpi(
            key: 'margen',
            label: 'Margen de ganancia',
            value: marginText(report.summary.ingresos, report.summary.balance),
            icon: Icons.percent_rounded,
            color: AppColors.blue,
          ),
      ];
      if (kpis.isNotEmpty) {
        sections.add(
          (_) => padded(
            HomeEntrance(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(bottom: AppSpacing.s8),
                    child: AppSectionTitle('Resumen'),
                  ),
                  AppKpiGrid(items: kpis),
                ],
              ),
            ),
          ),
        );
      }
    }

    if (report != null) {
      final noMovements =
          report.timeSeries.isEmpty ||
          (report.summary.ingresos == 0 && report.summary.gastos == 0);
      final noMovementsEmpty = AppEmptyState.noData(
        what: 'movimientos',
        period: period.duringLabel,
      );
      final noSalesEmpty = AppEmptyState.noData(
        what: 'ventas',
        period: period.duringLabel,
      );

      if (access.profit || access.salesBreakdown) {
        sections.add(
          (_) => padded(
            const AppSectionTitle('Análisis'),
            bottom: AppSpacing.s8,
          ),
        );
      }

      if (access.profit) {
        if (period != HomePeriod.today) {
          sections.add(
            (_) => padded(
              HomeChartCard(
                id: 'evolucion',
                title: 'Evolución ${period.ofLabel}',
                subtitle: period == HomePeriod.year
                    ? 'Ingresos y gastos por mes'
                    : 'Ingresos y gastos por día',
                child: noMovements
                    ? noMovementsEmpty
                    : report.timeSeries.buckets.length == 1
                    ? HomeSinglePointSummary(
                        dateLabel: homeBucketLabel(
                          HomeBucket.day,
                          report.timeSeries.buckets.first.start,
                        ),
                        incomeText: formatMoney(report.summary.ingresos),
                        expensesText: formatMoney(report.summary.gastos),
                      )
                    : BiTimeSeriesChart(series: report.timeSeries),
              ),
            ),
          );
        }
        sections.add(
          (_) => padded(
            HomeChartCard(
              id: 'comparacion',
              title: 'Ingresos y gastos',
              subtitle: period.comparisonLabel,
              child: noMovements || previous == null
                  ? noMovementsEmpty
                  : previous.ingresos == 0 && previous.gastos == 0
                  ? AppEmptyState.noData(
                      what: 'movimientos',
                      period: '${period.previousDuringLabel} para comparar',
                    )
                  : BiGroupedBars(
                      groups: const ['Ingresos', 'Gastos', 'Balance'],
                      seriesNames: const ['Actual', 'Anterior'],
                      values: [
                        [
                          report.summary.ingresos,
                          report.summary.gastos,
                          report.summary.balance,
                        ],
                        [previous.ingresos, previous.gastos, previous.balance],
                      ],
                      format: formatMoney,
                    ),
            ),
          ),
        );
      }
      if (access.salesBreakdown) {
        sections.add(
          (_) => padded(
            HomeChartCard(
              id: 'categorias',
              title: 'Ventas por categoría',
              subtitle: 'Ingresos ${period.ofLabel}',
              child: report.salesByCategory.isEmpty
                  ? noSalesEmpty
                  : BiPieChart(
                      entries: report.salesByCategory,
                      byQuantity: false,
                      quantityText: (e) => unitsText(e.quantity),
                      maxItems: 5,
                    ),
            ),
          ),
        );
        sections.add(
          (ctx) => padded(
            HomeChartCard(
              id: 'productos',
              title: 'Productos más vendidos',
              subtitle: 'Ingresos ${period.ofLabel}',
              child: report.salesByProduct.isEmpty
                  ? noSalesEmpty
                  : BiRankingChart(
                      entries: report.salesByProduct,
                      byQuantity: false,
                      quantityText: (e) => unitsText(e.quantity),
                      maxItems: 5,
                      onEntryTap: access.drillDown
                          ? (entry) => showBiDrillDown(
                              ctx,
                              kind: BiDrillKind.product,
                              entry: entry,
                              query: query,
                            )
                          : null,
                    ),
            ),
          ),
        );
      }
    }

    final overview = ref.watch(homeOverviewProvider);
    if (access.overview && !overview.isEmpty) {
      sections.add(
        (_) => padded(
          HomeEntrance(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: AppSpacing.s8),
                  child: AppSectionTitle('Resumen'),
                ),
                AppKpiGrid(items: homeOverviewKpis(overview)),
              ],
            ),
          ),
        ),
      );
    }

    if (access.recentActivity) {
      final clients = ref.watch(clientProvider).clients;
      final suppliers = ref.watch(supplierProvider).suppliers;
      String clientName(SaleModel sale) =>
          clients.where((c) => c.id == sale.clientId).firstOrNull?.name ??
          'Sin nombre';
      String supplierName(PurchaseModel purchase) =>
          suppliers.where((s) => s.id == purchase.supplierId).firstOrNull?.name ??
          'Sin proveedor';
      final activities = loading || failed
          ? const <HomeActivity>[]
          : recentActivity(
              sales: saleState.sales,
              purchases: purchaseState.purchases,
              clientName: clientName,
              supplierName: supplierName,
              now: now,
              includeSales: access.recentSales,
              includePurchases: access.recentPurchases,
            );
      if (!loading && !failed) {
        sections.add(
          (_) => padded(
            const AppSectionTitle('Actividad reciente'),
            bottom: AppSpacing.s8,
          ),
        );
        sections.add(
          (_) => padded(HomeActivityCard(activities: activities)),
        );
      }
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          const ScreenTopBar(actions: [ProfileButton()]),
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: HomeHeader(
                    userName: user?.username ?? '',
                    period: period,
                    onPeriodChanged: access.usesPeriod
                        ? (value) =>
                              ref.read(homePeriodProvider.notifier).state =
                                  value
                        : null,
                    hero: hero,
                  ),
                ),
                const SliverToBoxAdapter(
                  child: SizedBox(height: AppSpacing.s16),
                ),
                if (!access.showsAnything)
                  SliverToBoxAdapter(
                    child: padded(
                      AppEmptyState.hint(
                        icon: noModules
                            ? Icons.lock_outline_rounded
                            : Icons.home_rounded,
                        text: noModules
                            ? homeNoModulesMessage
                            : homeNothingToShowMessage,
                      ),
                    ),
                  ),
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) => sections[index](context),
                    childCount: sections.length,
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: AppSpacing.s24 + MediaQuery.paddingOf(context).bottom,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  IconData _iconFor(HomeShortcut shortcut) => switch (shortcut) {
    HomeShortcut.products => Icons.inventory_2_rounded,
    HomeShortcut.sales => Icons.point_of_sale_rounded,
    HomeShortcut.reports => Icons.bar_chart_rounded,
    HomeShortcut.businessIntelligence => Icons.insights_rounded,
  };

  void _open(BuildContext context, HomeShortcut shortcut) {
    final Widget page = switch (shortcut) {
      HomeShortcut.products => const ProductsScreen(),
      HomeShortcut.sales => const SalesPage(),
      HomeShortcut.reports => const ReportsPage(),
      HomeShortcut.businessIntelligence => const BusinessIntelligencePage(),
    };
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }
}
