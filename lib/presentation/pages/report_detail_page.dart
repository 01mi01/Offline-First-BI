import 'package:flutter/material.dart';
import '../widgets/module_gate.dart';
import '../../application/module_permission_provider.dart';
import '../../models/access_control.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/audit_provider.dart';
import '../../application/report_provider.dart';
import '../../config/rounding.dart';
import '../../data/services/export_storage.dart';
import '../../models/purchase_model.dart';
import '../../models/report_models.dart';
import '../../theme/app_theme.dart';
import '../widgets/app_group.dart';
import '../widgets/filter_panel.dart';
import '../widgets/profile_button.dart';
import '../widgets/report_records.dart';
import '../widgets/screen_header.dart';

enum ReportType { sales, purchases }

class ReportDetailPage extends ConsumerStatefulWidget {
  final String title;
  final ReportType type;
  final List<SaleReportRow> saleRows;
  final List<PurchaseModel> purchases;

  const ReportDetailPage({
    super.key,
    required this.title,
    required this.type,
    required this.saleRows,
    required this.purchases,
  });

  @override
  ConsumerState<ReportDetailPage> createState() => _ReportDetailPageState();
}

class _ReportDetailPageState extends ConsumerState<ReportDetailPage> {
  bool _isExporting = false;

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
              report: widget.type == ReportType.sales ? 'ventas' : 'compras',
              format: format,
              title: widget.title,
              fileName: outcome.fileName,
              rows: widget.type == ReportType.sales
                  ? widget.saleRows.length
                  : widget.purchases.length,
            );
      }
      if (outcome != null && mounted) _showOutcome(outcome);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al exportar: $e'),
            backgroundColor: AppColors.error,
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
            backgroundColor: AppColors.error,
          ),
        );
      case ExportSaved():
        final exports = ref.read(reportExportRepositoryProvider);
        final buttonStyle = TextButton.styleFrom(
          foregroundColor: Theme.of(context).colorScheme.inversePrimary,
        );
        messenger.showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 15),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Archivo guardado: ${outcome.fileName}'),
                Text('Carpeta: ${outcome.folder}'),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    children: [
                      TextButton(
                        style: buttonStyle,
                        onPressed: () async {
                          final opened = await exports.openFolder();
                          if (opened != null) return;
                          messenger.hideCurrentSnackBar();
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                'No hay una aplicación para abrir la carpeta. Ruta: ${outcome.folder}',
                              ),
                            ),
                          );
                        },
                        child: const Text('Abrir carpeta'),
                      ),
                      TextButton(
                        style: buttonStyle,
                        onPressed: () async {
                          try {
                            await exports.shareSaved(outcome);
                          } catch (e) {
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text('Error al exportar: $e'),
                                backgroundColor: AppColors.error,
                              ),
                            );
                          }
                        },
                        child: const Text('Compartir'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
    }
  }

  Future<void> _exportPdf() => _export('pdf', () async {
    final exports = ref.read(reportExportRepositoryProvider);
    if (widget.type == ReportType.sales) {
      final summary = ref
          .read(reportServiceProvider)
          .summarizeSaleRows(widget.saleRows);
      return exports.exportSalesPdf(
        title: widget.title,
        rows: widget.saleRows,
        summary: summary,
      );
    } else {
      final rows = ref.read(purchaseReportRowsProvider(widget.purchases));
      final summary = ref.read(purchasesSummaryProvider(widget.purchases));
      return exports.exportPurchasesPdf(
        title: widget.title,
        rows: rows,
        summary: summary,
      );
    }
  });

  Future<void> _exportExcel() => _export('excel', () async {
    final exports = ref.read(reportExportRepositoryProvider);
    if (widget.type == ReportType.sales) {
      return exports.exportSalesExcel(
        title: widget.title,
        rows: widget.saleRows,
      );
    } else {
      final rows = ref.read(purchaseReportRowsProvider(widget.purchases));
      return exports.exportPurchasesExcel(title: widget.title, rows: rows);
    }
  });

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(accessControlProvider).canRead(AppModule.reportes)) {
      return const ModuleDeniedScreen(title: 'Reportes');
    }
    final isSales = widget.type == ReportType.sales;
    final saleSummary = isSales
        ? ref.watch(reportServiceProvider).summarizeSaleRows(widget.saleRows)
        : null;
    final purchaseSummary = isSales
        ? null
        : ref.watch(purchasesSummaryProvider(widget.purchases));
    final purchaseRows = isSales
        ? const <PurchaseReportRow>[]
        : ref.watch(purchaseReportRowsProvider(widget.purchases));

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
                      'Exportar Excel',
                      icon: Icons.table_chart_rounded,
                      iconColor: AppColors.success,
                    ),
                    FilterOption<String?>(
                      'pdf',
                      'Exportar PDF',
                      icon: Icons.picture_as_pdf_rounded,
                      iconColor: AppColors.error,
                    ),
                  ],
                  current: null,
                  defaultValue: null,
                  onApply: (value) {
                    if (_isExporting) return;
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
            children: isSales
                ? [
                    AppValueRow(
                      label: 'Total ventas',
                      value: '${saleSummary!.count}',
                    ),
                    AppValueRow(
                      label: 'Ingresos totales',
                      value: 'Bs. ${fixed2(saleSummary.totalAmount)}',
                    ),
                    AppValueRow(
                      label: 'Descuentos',
                      value: 'Bs. ${fixed2(saleSummary.totalDiscount)}',
                    ),
                  ]
                : [
                    AppValueRow(
                      label: 'Total compras',
                      value: '${purchaseSummary!.count}',
                    ),
                    AppValueRow(
                      label: 'Gasto total',
                      value: 'Bs. ${fixed2(purchaseSummary.totalAmount)}',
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
        SliverToBoxAdapter(
          child: SizedBox(
            height: AppSpacing.s24 + MediaQuery.paddingOf(context).bottom,
          ),
        ),
      ],
    );
  }
}
