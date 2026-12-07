import 'package:flutter/material.dart';
import '../widgets/module_gate.dart';
import '../../application/module_permission_provider.dart';
import '../../models/access_control.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/date_range_filter.dart';
import '../../application/today_provider.dart';
import '../../application/client_options.dart';
import '../../application/event_options.dart';
import '../../application/location_options.dart';
import '../../application/sale_provider.dart';
import '../../application/product_provider.dart';
import '../../application/client_provider.dart';
import '../../application/location_provider.dart';
import '../../application/event_provider.dart';
import '../../models/location_model.dart';
import '../../models/sale_model.dart';
import '../../models/sale_item_model.dart';
import '../../theme/app_theme.dart';
import '../dialogs/sale_dialog.dart';
import '../widgets/app_group.dart';
import '../widgets/screen_header.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_style.dart';
import '../../config/date_formatters.dart';
import '../../config/rounding.dart';
import '../widgets/flat_list.dart';
import '../widgets/record_detail.dart';
import '../widgets/confirm_cancel_dialog.dart';
import '../widgets/transaction_rows.dart';
import '../../application/report_provider.dart' show saleItemsMapProvider;
import '../widgets/status_badge.dart';
import '../widgets/profile_button.dart';
import '../widgets/filter_panel.dart';
import '../widgets/sync_refresh.dart';
import '../../application/record_search.dart';
import '../widgets/app_controls.dart' show AppSearchBar;
import '../widgets/empty_state.dart';

class SalesListBody extends ConsumerWidget {
  const SalesListBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(todayProvider);
    final canCreate = ref
        .watch(accessControlProvider)
        .canCreate(AppModule.ventas);
    final state = ref.watch(saleProvider);
    final clients = ref.watch(clientProvider).clients;
    final dates = ref.watch(saleDateFilterProvider);
    final timeFilter = ref.watch(saleTimeFilterProvider);
    final query = ref.watch(saleListQueryProvider);
    final visible = ref
        .watch(saleSearchIndexProvider)
        .search(query)
        .where((s) => dates.matches(s.date) && timeFilter.includes(s.date))
        .toList();

    String clientName(SaleModel sale) {
      final client = clients.where((c) => c.id == sale.clientId).firstOrNull;
      return client == null ? 'Sin nombre' : clientNameText(client, clients);
    }

    final fields = <FilterField>[
      FilterDropdown<RecordTimeFilter>(
        label: 'Mostrar',
        options: const [
          FilterOption(RecordTimeFilter.current, 'Ventas actuales'),
          FilterOption(RecordTimeFilter.all, 'Todas'),
        ],
        current: timeFilter,
        defaultValue: RecordTimeFilter.current,
        onApply: (value) =>
            ref.read(saleTimeFilterProvider.notifier).state = value,
      ),
      FilterDates(
        current: dates,
        onApply: (value) =>
            ref.read(saleDateFilterProvider.notifier).state = value,
      ),
    ];

    return AppListBody(
      floatingActionButton: canCreate
          ? FlatFab(
              heroTag: 'sales_list_fab',
              onPressed: () => showSaleForm(context),
            )
          : null,
      filter: state.isLoading || state.sales.isEmpty
          ? null
          : FilterArea(
              search: AppSearchBar(
                initialText: query,
                hintText: 'Buscar por producto o cliente',
                onChanged: (value) =>
                    ref.read(saleListQueryProvider.notifier).state = value,
              ),
              fields: fields,
            ),
      child: state.isLoading
          ? const RefreshFill(child: CircularProgressIndicator())
          : state.sales.isEmpty
          ? RefreshFill(
              child: AppEmptyState.list(
                plural: 'ventas',
                icon: Icons.point_of_sale_rounded,
                actionLabel: canCreate ? 'Nueva venta' : null,
                onAction: canCreate ? () => showSaleForm(context) : null,
              ),
            )
          : visible.isEmpty
          ? const RefreshFill(center: false, child: AppEmptyState.noMatch())
          : AppGroupListView(
              itemCount: visible.length,
              itemBuilder: (context, index) {
                final sale = visible[index];
                return _SaleRow(
                  sale: sale,
                  clientName: clientName(sale),
                  onTap: () =>
                      showSaleReceipt(context, sale, clientName(sale)),
                );
              },
            ),
    );
  }
}

class SalesPage extends StatelessWidget {
  const SalesPage({super.key});

  @override
  Widget build(BuildContext context) => const ModuleGate(
    modules: [AppModule.ventas],
    title: 'Ventas',
    child: ScreenScaffold(
      title: 'Ventas',
      actions: [ProfileButton()],
      body: SalesListBody(),
    ),
  );
}

void showSaleForm(BuildContext context, [SaleModel? sale]) {
  showFormSheet<void>(
    context,
    heightFactor: 0.94,
    builder: (_) => SaleDialog(sale: sale),
  );
}

void showSaleReceipt(BuildContext context, SaleModel sale, String clientName) {
  showAppSheet<void>(
    context,
    builder: (_) => _SaleReceiptSheet(
      sale: sale,
      clientName: clientName,
      canCancel:
          !sale.isCanceled && readAccess(context).canDeactivate(AppModule.ventas),
      onEdit: sale.isCanceled || !readAccess(context).canUpdate(AppModule.ventas)
          ? null
          : () => showSaleForm(context, sale),
    ),
  );
}

class _SaleRow extends ConsumerWidget {
  final SaleModel sale;
  final String clientName;
  final VoidCallback onTap;

  const _SaleRow({
    required this.sale,
    required this.clientName,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(saleItemsMapProvider).valueOrNull?[sale.id];
    final firstId = items == null || items.isEmpty ? null : items.first.productId;
    final imagePath = firstId == null
        ? null
        : ref
              .watch(productProvider)
              .products
              .where((p) => p.id == firstId)
              .firstOrNull
              ?.image;
    return saleRecordRow(
      productNames: [for (final i in items ?? const []) i.productName],
      clientName: clientName,
      date: sale.date,
      imagePath: imagePath,
      amount: sale.finalAmount,
      canceled: sale.isCanceled,
      onTap: onTap,
    );
  }
}

class _SaleReceiptSheet extends ConsumerStatefulWidget {
  final SaleModel sale;
  final String clientName;
  final VoidCallback? onEdit;
  final bool canCancel;

  const _SaleReceiptSheet({
    required this.sale,
    required this.clientName,
    required this.onEdit,
    required this.canCancel,
  });

  @override
  ConsumerState<_SaleReceiptSheet> createState() => _SaleReceiptSheetState();
}

class _SaleReceiptSheetState extends ConsumerState<_SaleReceiptSheet> {
  List<SaleItemModel> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  Future<void> _loadItems() async {
    final items = await ref
        .read(saleProvider.notifier)
        .getItemsForSale(widget.sale.id);
    if (mounted) {
      setState(() {
        _items = items;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sale = widget.sale;
    final location = sale.locationId == null
        ? null
        : ref
              .watch(locationProvider)
              .locations
              .where((l) => l.id == sale.locationId)
              .firstOrNull;
    final event = sale.eventId == null
        ? null
        : ref
              .watch(eventProvider)
              .events
              .where((e) => e.id == sale.eventId)
              .firstOrNull;
    final eventName = sale.eventId == null
        ? null
        : event == null
        ? ''
        : eventLabel(event);

    return RecordDetailSheet(
      title: 'Venta',
      subtitle: formatDateTime(sale.date),
      onEdit: widget.onEdit,
      actions: [
        if (widget.canCancel)
          DetailAction(
            label: 'Cancelar la venta',
            confirm: (context) => confirmCancellation(
              context,
              title: '¿Cancelar la venta?',
              message: 'Se cancelará la venta pero se mantendrá el registro.',
              confirmLabel: 'Cancelar venta',
            ),
            run: () => ref.read(saleProvider.notifier).cancelSale(sale.id),
          ),
      ],
      children: [
          AppBigTotal(
            label: 'Total',
            value: 'Bs. ${fixed2(sale.finalAmount)}',
            pill: sale.isCanceled ? const StatusBadge.canceled() : null,
            note: sale.isCanceled
                ? 'Su stock fue devuelto al inventario.'
                : null,
          ),
          AppSection(
            children: [
              AppValueRow(label: 'Cliente', value: widget.clientName),
              AppValueRow(label: 'Fecha', value: formatDateTime(sale.date)),
              if (sale.locationId != null)
                AppValueRow(label: 'Ubicación', value: _locationText(location)),
              if (sale.eventId != null)
                AppValueRow(label: 'Evento', value: eventName ?? ''),
              if (sale.notes != null && sale.notes!.isNotEmpty)
                AppValueRow(label: 'Notas', value: sale.notes!),
            ],
          ),
          AppSection(
            header: 'Productos',
            children: [
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.s16),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                for (final item in _items)
                  AppRow(
                    title: item.productName,
                    subtitle: Text(
                      '${item.quantity} × Bs. ${fixed2(item.unitPrice)} (Precio ${item.priceType})',
                      style: AppText.rowSubtitle(context),
                    ),
                    trailing: Text(
                      'Bs. ${fixed2(item.subtotal)}',
                      style: AppText.rowTitle(context).copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
            ],
          ),
          AppSection(
            children: [
              AppValueRow(
                label: 'Subtotal',
                value: 'Bs. ${fixed2(sale.totalAmount)}',
              ),
              AppValueRow(
                label: 'Descuento',
                value: sale.discount > 0
                    ? '- Bs. ${fixed2(sale.discount)}'
                    : 'Bs. 0.00',
                valueColor: sale.discount > 0 ? AppColors.textSecondary : null,
              ),
              AppValueRow(
                label: 'Total',
                value: 'Bs. ${fixed2(sale.finalAmount)}',
                bold: true,
                valueColor: AppColors.textPrimary,
              ),
            ],
          ),
      ],
    );
  }
}

String _locationText(LocationModel? l) => l == null ? '' : locationLabelWithZone(l);
