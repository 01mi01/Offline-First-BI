import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/audit_provider.dart';
import '../../application/category_provider.dart';
import '../../application/client_provider.dart';
import '../../application/event_provider.dart';
import '../../application/location_provider.dart';
import '../../application/module_permission_provider.dart';
import '../../application/product_provider.dart';
import '../../application/report_filter_summary.dart';
import '../../application/report_provider.dart';
import '../../application/supplier_provider.dart';
import '../../config/app_clock.dart';
import '../../config/date_formatters.dart';
import '../../config/rounding.dart';
import '../../data/services/export_storage.dart';
import '../../models/access_control.dart';
import '../../models/purchase_model.dart';
import '../../models/report_filters.dart';
import '../../models/report_models.dart';
import '../../theme/app_theme.dart';
import '../widgets/app_group.dart';
import '../widgets/filter_panel.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_style.dart';
import '../widgets/module_gate.dart';
import '../widgets/profile_button.dart';
import '../widgets/report_records.dart';
import '../widgets/screen_header.dart';
import '../widgets/form_style.dart';

enum ReportType { sales, purchases }

const String reportFiltersHeader = 'Filtros aplicados';
const String exportPdfLabel = 'PDF';
const String exportExcelLabel = 'Excel';
const String exportSavedTitle = 'Archivo guardado';
const Key exportPdfKey = ValueKey('report-export-pdf');
const Key exportExcelKey = ValueKey('report-export-excel');

final reportFilterSummaryProvider = Provider.family<ReportFilterSummary,
    ({ReportFilters filters, bool sales})>(
  (ref, args) => describeReportFilters(
    args.filters,
    sales: args.sales,
    categories: ref.watch(categoryProvider).categories,
    products: ref.watch(productProvider).products,
    clients: ref.watch(clientProvider).clients,
    suppliers: ref.watch(supplierProvider).suppliers,
    events: ref.watch(eventProvider).events,
    locations: ref.watch(locationProvider).locations,
  ),
);

class ReportDetailPage extends ConsumerStatefulWidget {
  final String title;
  final ReportType type;
  final List<SaleReportRow> saleRows;
  final List<PurchaseModel> purchases;
  final ReportFilters filters;

  const ReportDetailPage({
    super.key,
    required this.title,
    required this.type,
    required this.saleRows,
    required this.purchases,
    this.filters = const ReportFilters(),
  });

  @override
  ConsumerState<ReportDetailPage> createState() => _ReportDetailPageState();
}

class _ReportDetailPageState extends ConsumerState<ReportDetailPage> {
  bool _isExporting = false;

  bool get _isSales => widget.type == ReportType.sales;

  int get _rowCount =>
      _isSales ? widget.saleRows.length : widget.purchases.length;

  List<ReportFilterLine> get _filterLines => ref
      .read(
        reportFilterSummaryProvider((filters: widget.filters, sales: _isSales)),
      )
      .lines;

  Future<void> _export(
    String format,
    Future<ExportOutcome?> Function() action,
  ) async {
    setState(() => _isExporting = true);
    try {
      final outcome = await action();
      if (outcome is ExportSaved) {
        await ref
            .read(auditRepositoryProvider)
            .recordExport(
              report: _isSales ? 'ventas' : 'compras',
              format: format,
              title: widget.title,
              fileName: outcome.fileName,
              rows: _rowCount,
            );
      }
      if (outcome != null && mounted) _showOutcome(outcome);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al exportar: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _showOutcome(ExportOutcome outcome) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    switch (outcome) {
      case ExportNotSaved(:final permanentlyDenied):
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              permanentlyDenied
                  ? 'No se guardó el archivo. El permiso de almacenamiento está bloqueado. Se puede activar en Ajustes > Aplicaciones > Permisos.'
                  : 'No se guardó el archivo. Se necesita el permiso de almacenamiento para guardar en Descargas.',
            ),
          ),
        );
      case ExportSaved():
        showAppSheet<void>(
          context,
          builder: (_) => ExportSavedSheet(outcome: outcome),
        );
    }
  }

  Future<void> _exportPdf() => _export('pdf', () async {
    final exports = ref.read(reportExportRepositoryProvider);
    final filters = _filterLines;
    if (_isSales) {
      final summary = ref
          .read(reportServiceProvider)
          .summarizeSaleRows(widget.saleRows);
      return exports.exportSalesPdf(
        title: widget.title,
        rows: widget.saleRows,
        summary: summary,
        filters: filters,
      );
    }
    final rows = ref.read(purchaseReportRowsProvider(widget.purchases));
    final summary = ref.read(purchasesSummaryProvider(widget.purchases));
    return exports.exportPurchasesPdf(
      title: widget.title,
      rows: rows,
      summary: summary,
      filters: filters,
    );
  });

  Future<void> _exportExcel() => _export('excel', () async {
    final exports = ref.read(reportExportRepositoryProvider);
    final filters = _filterLines;
    if (_isSales) {
      return exports.exportSalesExcel(
        title: widget.title,
        rows: widget.saleRows,
        summary: ref
            .read(reportServiceProvider)
            .summarizeSaleRows(widget.saleRows),
        filters: filters,
      );
    }
    final rows = ref.read(purchaseReportRowsProvider(widget.purchases));
    return exports.exportPurchasesExcel(
      title: widget.title,
      rows: rows,
      summary: ref.read(purchasesSummaryProvider(widget.purchases)),
      filters: filters,
    );
  });

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(accessControlProvider).canRead(AppModule.reportes)) {
      return const ModuleDeniedScreen(title: 'Reportes');
    }
    final isSales = _isSales;
    final saleSummary = isSales
        ? ref.watch(reportServiceProvider).summarizeSaleRows(widget.saleRows)
        : null;
    final purchaseSummary = isSales
        ? null
        : ref.watch(purchasesSummaryProvider(widget.purchases));
    final purchaseRows = isSales
        ? const <PurchaseReportRow>[]
        : ref.watch(purchaseReportRowsProvider(widget.purchases));
    final filterSummary = ref.watch(
      reportFilterSummaryProvider((filters: widget.filters, sales: isSales)),
    );
    final canExport = _rowCount > 0 && !_isExporting;

    return ScreenScaffold.slivers(
      title: widget.title,
      actions: const [ProfileButton()],
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.s16,
              0,
              AppSpacing.s16,
              AppSpacing.s16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilterDropdown<String?>(
                  label: 'Exportar',
                  placeholder: 'Elegir formato',
                  options: [
                    FilterOption<String?>(
                      'excel',
                      exportExcelLabel,
                      icon: Icons.table_chart_rounded,
                      iconColor: AppColors.spreadsheet,
                    ),
                    FilterOption<String?>(
                      'pdf',
                      exportPdfLabel,
                      icon: Icons.picture_as_pdf_rounded,
                      iconColor: AppColors.error,
                    ),
                  ],
                  current: null,
                  defaultValue: null,
                  onApply: (value) {
                    if (!canExport) return;
                    if (value == 'pdf') _exportPdf();
                    if (value == 'excel') _exportExcel();
                  },
                ).build(context),
                if (_isExporting) ...[
                  const SizedBox(height: AppSpacing.s8),
                  LinearProgressIndicator(color: AppColors.cyanDark),
                ],
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: AppSection(
            key: const ValueKey('report-filter-summary'),
            header: reportFiltersHeader,
            children: [
              for (final line in filterSummary.lines)
                AppValueRow(label: line.label, value: line.value),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: AppSection(
            header: 'Totales',
            children: [
              for (final total
                  in isSales ? saleSummary!.totals : purchaseSummary!.totals)
                AppValueRow(
                  label: total.label,
                  value: total.isMoney
                      ? 'Bs. ${fixed2(total.value.toDouble())}'
                      : '${total.value}',
                ),
            ],
          ),
        ),
        AppSliverGroup(
          itemCount: isSales ? widget.saleRows.length : purchaseRows.length,
          itemBuilder: (context, index) => isSales
              ? ReportSaleRowTile(row: widget.saleRows[index])
              : ReportPurchaseRowTile(row: purchaseRows[index]),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.s24)),
      ],
    );
  }
}

String exportFormatLabel(String fileName) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.pdf')) return 'PDF';
  if (lower.endsWith('.xlsx')) return 'Excel';
  final dot = lower.lastIndexOf('.');
  return dot < 0 ? '' : lower.substring(dot + 1).toUpperCase();
}

String exportReadableTitle(ExportSaved outcome, DateTime savedAt) {
  final format = exportFormatLabel(outcome.fileName);
  final base = '${outcome.title} · ${formatDate(savedAt)}';
  return format.isEmpty ? base : '$base ($format)';
}

class ExportSavedSheet extends ConsumerStatefulWidget {
  final ExportSaved outcome;

  const ExportSavedSheet({super.key, required this.outcome});

  @override
  ConsumerState<ExportSavedSheet> createState() => _ExportSavedSheetState();
}

class _ExportSavedSheetState extends ConsumerState<ExportSavedSheet> {
  String? _message;
  bool _isError = false;

  Future<void> _openFolder() async {
    final opened = await ref.read(reportExportRepositoryProvider).openFolder();
    if (opened != null || !mounted) return;
    setState(() {
      _isError = false;
      _message =
          'No hay una aplicación para abrir la carpeta. '
          'Ruta: ${widget.outcome.folder}';
    });
  }

  Future<void> _share() async {
    try {
      await ref.read(reportExportRepositoryProvider).shareSaved(widget.outcome);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _message = 'Error al compartir: $e';
      });
    }
  }

  Widget _actionRow(String title, IconData icon, VoidCallback onTap) {
    return AppRow(
      leading: AppTile(
        icon: icon,
        color: AppColors.cyanDark,
        iconColor: AppColors.onDark,
      ),
      title: title,
      trailing: const AppChevron(),
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final outcome = widget.outcome;
    final message = _message;
    return AppSheetScaffold(
      key: const ValueKey('export-saved-sheet'),
      title: exportSavedTitle,
      expand: false,
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(
          top: AppSpacing.s8,
          bottom: AppSpacing.s16,
        ),
        children: [
          AppSection(
            children: [
              AppRow(
                leading: AppTile(
                  icon: Icons.insert_drive_file_rounded,
                  color: AppColors.cyanDark,
                  iconColor: AppColors.onDark,
                ),
                title: exportReadableTitle(outcome, appNow()),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      outcome.fileName,
                      key: const ValueKey('export-saved-file-name'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.rowSubtitle(context),
                    ),
                    Text(
                      outcome.folder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.rowSubtitle(
                        context,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          AppSection(
            dividerIndent: AppMetrics.dividerIndentWithTile,
            children: [
              _actionRow('Abrir carpeta', Icons.folder_open_rounded, _openFolder),
              _actionRow('Compartir', Icons.ios_share_rounded, _share),
            ],
          ),
          if (message != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.s32,
                0,
                AppSpacing.s32,
                AppSpacing.s8,
              ),
              child: _isError
                  ? Text(
                      message,
                      style: AppText.footnote(
                        context,
                      ).copyWith(color: AppColors.error),
                    )
                  : InfoNote(message),
            ),
        ],
      ),
    );
  }
}
