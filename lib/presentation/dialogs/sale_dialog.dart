import 'package:flutter/material.dart';
import '../../application/module_permission_provider.dart';
import '../../models/access_control.dart';
import '../widgets/module_gate.dart';
import 'location_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/sale_provider.dart';
import '../widgets/catalog_filter_bar.dart' show RevealOnFocus;
import '../../application/client_provider.dart';
import '../../application/product_provider.dart';
import '../../application/location_provider.dart';
import '../../application/location_options.dart' show locationLabel;
import '../../application/event_provider.dart';
import '../../models/product_model.dart';
import '../../models/sale_model.dart';
import '../../theme/app_theme.dart';
import 'client_dialog.dart';
import '../widgets/focus_utils.dart';
import '../widgets/app_controls.dart';
import '../widgets/app_group.dart';
import '../widgets/app_sheet.dart';
import '../widgets/form_style.dart';
import '../widgets/form_widgets.dart';
import '../widgets/searchable_picker.dart';
import '../widgets/transaction_date_field.dart';
import '../../application/form_validation.dart';
import '../../config/date_formatters.dart';
import '../widgets/app_style.dart';
import '../../models/default_records.dart';
import '../../config/app_clock.dart';
import '../../config/rounding.dart';
import '../widgets/discard_guard.dart';
import '../widgets/live_validation.dart';
import '../widgets/single_flight.dart';
import '../widgets/empty_state.dart';
import '../widgets/picker_options.dart';
import '../widgets/status_badge.dart';
import '../../application/record_search.dart';
import '../widgets/decimal_input.dart';

class SaleDialog extends ConsumerStatefulWidget {
  final SaleModel? sale;

  const SaleDialog({super.key, this.sale});

  @override
  ConsumerState<SaleDialog> createState() => _SaleDialogState();
}

const Key saleProductSearchKey = ValueKey('sale-product-search');
const Key saleProductResultsKey = ValueKey('sale-product-results');

class _SaleDialogState extends ConsumerState<SaleDialog>
    with SingleFlight<SaleDialog>, LiveValidation<SaleDialog> {
  final _formKey = GlobalKey<FormState>();
  final _discountController = TextEditingController();
  final _notesController = TextEditingController();
  final _productSearchController = TextEditingController();
  final _productSearchFocus = FocusNode();
  final _productAreaKey = GlobalKey();
  String _productQuery = '';

  int? _selectedClientId;
  final Map<int, int> _cartItems = {};
  final Map<int, String> _cartPriceTypes = {};
  final Map<int, ({double price, String type})> _savedLines = {};
  final Set<int> _priceEditorOpen = {};
  final Map<int, int> _reservedByThisSale = {};
  late String _initialSignature;
  int? _selectedLocationId;
  int? _selectedEventId;
  String? _cartError;
  String? _error;
  final _discountKey = GlobalKey<FormFieldState<String>>();
  late DateTime _date = widget.sale?.date ?? appNow();
  bool _detailsOpen = false;
  bool _dateChanged = false;

  @override
  GlobalKey<FormState> get validationKey => _formKey;

  @override
  String valuesSnapshot() => _signature();

  @override
  void clearMessages() {_cartError = null;
    _error = null;
  }

  String? get _cartMessage =>
      _cartError ??
      (submitAttempted && _cartItems.isEmpty
          ? 'Se requiere al menos un producto'
          : null);

  String _signature() => [
    _selectedClientId,
    _selectedLocationId,
    _selectedEventId,
    _date.millisecondsSinceEpoch,
    _discountController.text,
    _notesController.text,
    for (final id in _cartItems.keys.toList()..sort())
      '$id:${_cartItems[id]}:${_cartPriceTypes[id]}',
  ].join('\u0000');

  @override
  void initState() {
    super.initState();
    if (widget.sale != null) {
      _selectedClientId = widget.sale!.clientId;
      _discountController.text = widget.sale!.discount > 0
          ? fixed2(widget.sale!.discount)
          : '';
      _notesController.text = widget.sale!.notes ?? '';
      _loadExistingItems();
      _selectedLocationId = widget.sale?.locationId;
      _selectedEventId = widget.sale?.eventId;
    }
    _initialSignature = _signature();
  }

  Future<void> _loadExistingItems() async {
    final items = await ref
        .read(saleProvider.notifier)
        .getItemsForSale(widget.sale!.id);
    final reserved = await ref
        .read(saleProvider.notifier)
        .getReservedQuantities(widget.sale!.id);
    if (mounted) {
      final pristine = _signature() == _initialSignature;
      setState(() {
        _reservedByThisSale
          ..clear()
          ..addAll(reserved);
        for (final item in items) {
          _cartItems[item.productId] = item.quantity;
          _cartPriceTypes[item.productId] = item.priceType;
          _savedLines[item.productId] = (
            price: item.unitPrice,
            type: item.priceType,
          );        }
      });
      if (pristine) _initialSignature = _signature();
    }
  }

  int _availableStock(ProductModel product) {
    return ref
        .read(saleRepositoryProvider)
        .availableStock(
          currentStock: product.stock,
          reservedByThisSale: _reservedByThisSale[product.id] ?? 0,
        );
  }

  @override
  void dispose() {
    _discountController.dispose();
    _notesController.dispose();
    _productSearchController.dispose();
    _productSearchFocus.dispose();
    super.dispose();
  }

  void _onProductQuery(String value) {
    final opening = _productQuery.trim().isEmpty && value.trim().isNotEmpty;
    setState(() => _productQuery = value);
    if (!opening) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final area = _productAreaKey.currentContext;
      if (area != null && area.mounted) revealFieldAtTop(area);
    });
  }

  void _clearProductSearch() {
    _productQuery = '';
    _productSearchController.clear();
    _productSearchFocus.unfocus();
  }

  Map<int, double> get _savedUnitPrices => {
    for (final id in _cartItems.keys)
      if (_savedLines[id] case final saved?
          when saved.type == (_cartPriceTypes[id] ?? 'A'))
        id: saved.price,
  };

  double get _subtotal {
    final products = ref.read(productProvider).products;
    return ref
        .read(saleRepositoryProvider)
        .calculateSubtotal(
          products,
          _cartItems,
          priceTypes: _cartPriceTypes,
          savedUnitPrices: _savedUnitPrices,
        );
  }

  double get _discount {
    final text = _discountController.text.trim();
    if (text.isEmpty || _validateDiscount(text) != null) return 0;
    return round2(double.tryParse(text) ?? 0);
  }

  double get _total =>
      ref.read(saleRepositoryProvider).calculateTotal(_subtotal, _discount);

  void _showAddClientSheet() {
    dismissKeyboard();
    showFormSheet<void>(
      context,
      builder: (_) => ClientDialog(
        from: AppModule.ventas,
        onSaved: (clientId) {
          setState(() => _selectedClientId = clientId);
        },
      ),
    );
  }

  void _showAddLocationSheet() {
    dismissKeyboard();
    showFormSheet<void>(
      context,
      builder: (_) => LocationDialog(
        from: AppModule.ventas,
        onSaved: (locationId) {
          setState(() => _selectedLocationId = locationId);
        },
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await pickTransactionDate(context, _date);
    if (picked != null) {
      setState(() {
        _date = picked;
        _dateChanged = true;
      });
    }
  }

  void _cartChanged() {
    _cartError = null;
    _error = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _discountController.text.trim().isNotEmpty) {
        _discountKey.currentState?.validate();
      }
    });
  }

  String? _validateDiscount(String? value) {
    final error = validateDecimal(value, required: false, allowZero: true);
    if (error != null) return error;
    return ref
        .read(saleRepositoryProvider)
        .validateDiscount(round2(parseNumber(value) ?? 0), _subtotal);
  }

  String _detailsSummary() {
    final location = ref
        .read(locationProvider)
        .locations
        .where((l) => l.id == _selectedLocationId)
        .firstOrNull;
    final event = ref
        .read(eventProvider)
        .events
        .where((e) => e.id == _selectedEventId)
        .firstOrNull;
    return [
      if (location != null) locationLabel(location),
      if (event != null) event.name,
      formatDate(_date),
    ].join(' · ');
  }

  Future<void> _save() async {
    final valid = validateForm();
    if (!valid && validateOptionalText(_notesController.text) != null) {
      setState(() => _detailsOpen = true);
    }
    if (_cartItems.isEmpty || !valid) return;

    final discount = _discount;
    final discountError = ref
        .read(saleRepositoryProvider)
        .validateDiscount(discount, _subtotal);
    if (discountError != null) {
      setState(() => _error = discountError);
      return;
    }

    setState(() => _error = null);

    final products = ref.read(productProvider).products;
    final items = <Map<String, dynamic>>[];

    for (final entry in _cartItems.entries) {
      final product = products.where((p) => p.id == entry.key).firstOrNull;
      if (product != null) {
        final availableStock = _availableStock(product);

        if (entry.value > availableStock) {
          setState(() {
            _cartError =
                'Stock insuficiente para ${product.name}. Disponible: $availableStock';
          });
          return;
        }

        final priceType = _cartPriceTypes[entry.key] ?? 'A';
        final unitPrice =
            _savedUnitPrices[entry.key] ??
            (priceType == 'B' ? product.priceB : product.priceA);
        items.add({
          'productId': product.id,
          'quantity': entry.value,
          'unitPrice': unitPrice,
          'priceType': priceType,
        });
      }
    }

    String? error;
    if (widget.sale == null) {
      error = await ref
          .read(saleProvider.notifier)
          .createSale(
            clientId: _selectedClientId,
            locationId: _selectedLocationId,
            eventId: _selectedEventId,
            totalAmount: _subtotal,
            discount: discount,
            finalAmount: _total,
            date: _dateChanged ? _date : appNow(),
            notes: optionalText(_notesController.text),
            items: items,
          );
    } else {
      error = await ref
          .read(saleProvider.notifier)
          .editSale(
            saleId: widget.sale!.id,
            clientId: _selectedClientId,
            locationId: _selectedLocationId,
            eventId: _selectedEventId,
            totalAmount: _subtotal,
            discount: discount,
            finalAmount: _total,
            date: _date,
            notes: optionalText(_notesController.text),
            newItems: items,
          );
    }

    if (!mounted) return;
    if (error != null) {
      setState(() => _error = error);
    } else {
      Navigator.pop(context);
    }
  }

  void _onEventChanged(int? id) {
    setState(() {
      _selectedEventId = id;
      if (id == null) return;
      final event = ref
          .read(eventProvider)
          .events
          .where((e) => e.id == id)
          .firstOrNull;
      _selectedLocationId = event?.locationId;
    });
  }

  @override
  Widget build(BuildContext context) {
    return DiscardChangesGuard(
      hasChanges: () => _signature() != _initialSignature,
      onValuesChanged: syncValues,
      changes: Listenable.merge([
        _discountController,
        _notesController,
      ]),
      child: _buildForm(context),
    );
  }

  Widget _buildForm(BuildContext context) {
    final isEditing = widget.sale != null;
    final allClients = ref.watch(clientProvider).clients;
    final clients = allClients
        .where((c) => !c.isDefault && (c.isActive || c.id == _selectedClientId))
        .toList();
    final clientValue = clients.any((c) => c.id == _selectedClientId)
        ? _selectedClientId
        : null;
    final allProducts = ref.watch(productProvider).products;
    final searchingProducts = _productQuery.trim().isNotEmpty;
    final visibleProducts = searchingProducts
        ? ref
              .watch(productSearchIndexProvider)
              .search(_productQuery)
              .where((p) => p.isActive)
              .toList()
        : const <ProductModel>[];

    final access = ref.watch(accessControlProvider);
    final locked = isEditing && !access.canUpdate(AppModule.ventas);

    return AppSheetScaffold(
      title: isEditing ? 'Editar venta' : 'Nueva venta',
      actions: FormActions(
        primaryLabel: isEditing ? 'Guardar' : 'Registrar venta',
        onPrimary: locked ? null : () => runOnce(_save),
        busy: inFlight,
        requireChanges: isEditing,
      ),
      child: Form(
        key: _formKey,
        child: FormScroll(
            children: lockChildren(locked, [
              if (locked) const LockedFormNotice(cancelOnlyNotice),
              LabeledField(
                label: 'Productos',
                builder: (_) => RevealOnFocus(
                  child: Column(
                    key: _productAreaKey,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        key: saleProductSearchKey,
                        controller: _productSearchController,
                        focusNode: _productSearchFocus,
                        textInputAction: TextInputAction.search,
                        onChanged: _onProductQuery,
                        decoration: InputDecoration(
                          hintText: 'Buscar producto',
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: AppColors.textSecondary,
                            size: AppIconSize.s20,
                          ),
                          suffixIcon: searchingProducts
                              ? IconButton(
                                  tooltip: 'Borrar búsqueda',
                                  icon: Icon(
                                    Icons.close_rounded,
                                    color: AppColors.textSecondary,
                                    size: AppIconSize.s18,
                                  ),
                                  onPressed: () => setState(_clearProductSearch),
                                )
                              : null,
                        ),
                      ),
                      if (searchingProducts) ...[
                        const SizedBox(height: AppSpacing.s8),
                        Container(
                          key: saleProductResultsKey,
                          constraints: const BoxConstraints(
                            maxHeight: AppExtent.e240,
                          ),
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(
                              AppMetrics.groupRadius,
                            ),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: visibleProducts.isEmpty
                              ? const AppEmptyState.noMatch(compact: true)
                              : ListView.separated(
                                  shrinkWrap: true,
                                  padding: EdgeInsets.zero,
                                  itemCount: visibleProducts.length,
                                  separatorBuilder: (_, _) => Divider(
                                    height: AppStroke.hairline,
                                    thickness: AppStroke.hairline,
                                    indent: AppMetrics.dividerIndent,
                                    color: AppColors.separator,
                                  ),
                                  itemBuilder: (context, index) {
                                    final p = visibleProducts[index];
                                    final inCart = _cartItems.containsKey(p.id);
                                    return AppRow(
                                      title: p.name,
                                      subtitle: Text(
                                        'A: Bs. ${fixed2(p.priceA)}  •  B: Bs. ${fixed2(p.priceB)}  •  Stock: ${_availableStock(p)}',
                                        style: AppText.rowSubtitle(context),
                                      ),
                                      trailing: Icon(
                                        inCart
                                            ? Icons.check_circle_rounded
                                            : Icons.add_circle_rounded,
                                        color: inCart
                                            ? AppColors.cyanDark
                                            : AppColors.chevron,
                                      ),
                                      onTap: () => setState(() {
                                        _cartChanged();
                                        if (inCart) {
                                          _cartItems.remove(p.id);
                                          _cartPriceTypes.remove(p.id);
                                          _savedLines.remove(p.id);
                                          _clearProductSearch();
                                        } else if (_availableStock(p) < 1) {
                                          _cartError =
                                              'No hay stock disponible de ${p.name}';
                                        } else {
                                          _cartItems[p.id] = 1;
                                          _cartPriceTypes[p.id] = 'A';
                                          _clearProductSearch();
                                        }
                                      }),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (_cartMessage != null) FormErrorText(_cartMessage!),
              const SizedBox(height: AppSpacing.s16),
              if (_cartItems.isNotEmpty) ...[
                const FormSectionLabel('Carrito'),
                const SizedBox(height: AppSpacing.s6),
                AppSection(
                  padding: EdgeInsets.zero,
                  children: [
                    for (final entry in _cartItems.entries)
                      _cartRow(context, entry, allProducts),
                  ],
                ),
                const SizedBox(height: AppSpacing.s16),
              ],
              SearchablePickerField<int>(
                label: 'Cliente',
                searchHint: 'Buscar cliente',
                value: clientValue,
                options: clientPickerOptions(
                  clients,
                  noneLabel: DefaultRecords.client,
                ),
                onChanged: (val) => setState(() {
                  _selectedClientId = val;
                  _error = null;
                }),
                labelAction:
                    !locked &&
                        access.canQuickAdd(AppModule.clientes, AppModule.ventas)
                    ? FormAddButton(
                        label: 'Nuevo cliente',
                        onPressed: _showAddClientSheet,
                      )
                    : null,
              ),
              const SizedBox(height: AppSpacing.s16),
              CollapsibleFormSection(
                title: 'Más detalles',
                summary: _detailsSummary(),
                expanded: _detailsOpen,
                onChanged: (value) => setState(() => _detailsOpen = value),
                children: [
                  SearchablePickerField<int>(
                    label: 'Ubicación',
                    searchHint: 'Buscar ubicación',
                    value: _selectedLocationId,
                    options: locationPickerOptions(
                      ref.watch(locationProvider).locations,
                      noneLabel: 'Sin ubicación',
                      keepId: _selectedLocationId,
                    ),
                    onChanged: (val) => setState(() => _selectedLocationId = val),
                    labelAction:
                        !locked &&
                            access.canQuickAdd(
                              AppModule.ubicaciones,
                              AppModule.ventas,
                            )
                        ? FormAddButton(
                            label: 'Nueva ubicación',
                            onPressed: _showAddLocationSheet,
                          )
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.s16),
                  SearchablePickerField<int>(
                    label: 'Evento',
                    searchHint: 'Buscar evento',
                    value: _selectedEventId,
                    options: eventPickerOptions(
                      ref.watch(eventProvider).events,
                      ref.watch(locationProvider).locations,
                      noneLabel: 'Sin evento',
                      keepId: _selectedEventId,
                    ),
                    onChanged: _onEventChanged,
                  ),
                  const SizedBox(height: AppSpacing.s16),
                  AppDateField(
                    label: 'Fecha',
                    valueText: formatDate(_date),
                    onTap: _pickDate,
                  ),
                  const SizedBox(height: AppSpacing.s16),
                  LabeledField(
                    label: 'Notas',
                    builder: (_) => TextFormField(
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      controller: _notesController,
                      decoration: const InputDecoration(
                        hintText: 'Observaciones opcionales',
                      ),
                      minLines: 2,
                      maxLines: 4,
                      validator: validateOptionalText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.s16),
              LabeledField(
                label: 'Descuento (Bs.)',
                builder: (_) => TextFormField(
                  key: _discountKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _discountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(hintText: '0.00'),
                  inputFormatters: [
                    decimalCommaFormatter,
                    FilteringTextInputFormatter.allow(RegExp('[0-9.]')),
                    TextInputFormatter.withFunction((oldValue, newValue) {
                      if (newValue.text.isEmpty) return newValue;
                      if (newValue.text == '0') return newValue;
                      if (newValue.text.startsWith('0') &&
                          !newValue.text.startsWith('0.')) {
                        return oldValue;
                      }
                      if (double.tryParse(newValue.text) == null &&
                          newValue.text != '.') {
                        return oldValue;
                      }
                      return newValue;
                    }),
                  ],
                  validator: _validateDiscount,
                  onChanged: (_) => setState(() => _error = null),
                ),
              ),
              const SizedBox(height: AppSpacing.s16),
              const SizedBox(height: AppSpacing.s24),
              AppSection(
                padding: const EdgeInsets.only(bottom: AppSpacing.s16),
                children: [
                  AppValueRow(
                    label: 'Subtotal',
                    value: 'Bs. ${fixed2(_subtotal)}',
                  ),
                  AppValueRow(
                    label: 'Descuento',
                    value: _discount > 0
                        ? '- Bs. ${fixed2(_discount)}'
                        : 'Bs. 0.00',
                    valueColor: _discount > 0 ? AppColors.textSecondary : null,
                  ),
                  AppValueRow(
                    label: 'Total',
                    value: 'Bs. ${fixed2(_total)}',
                    bold: true,
                    valueColor: AppColors.textPrimary,
                  ),
                ],
              ),
              if (_error != null) ...[
                FormErrorText(_error!),
                const SizedBox(height: AppSpacing.s16),
              ],
            ]),
        ),
      ),
    );
  }

  Widget _cartRow(
    BuildContext context,
    MapEntry<int, int> entry,
    List<ProductModel> products,
  ) {
    final product = products.where((p) => p.id == entry.key).firstOrNull;
    if (product == null) return const SizedBox();
    final priceType = _cartPriceTypes[entry.key] ?? 'A';
    final linePrice =
        _savedUnitPrices[entry.key] ??
        (priceType == 'B' ? product.priceB : product.priceA);
    final available = _availableStock(product);
    final priceOpen = _priceEditorOpen.contains(entry.key);
    void remove() => setState(() {
      _cartChanged();
      _cartItems.remove(entry.key);
      _cartPriceTypes.remove(entry.key);
      _savedLines.remove(entry.key);
      _priceEditorOpen.remove(entry.key);
    });
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s16,
        AppSpacing.s10,
        AppSpacing.s12,
        AppSpacing.s10,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.rowTitle(
                        context,
                      ).copyWith(fontWeight: FontWeight.w500),
                    ),
                    if (!product.isActive) ...[
                      const SizedBox(height: AppSpacing.s4),
                      const StatusBadge.forState(isActive: false),
                    ],
                    Tooltip(
                      message: 'Cambiar precio',
                      child: InkWell(
                        key: ValueKey('cart-price-${entry.key}'),
                        borderRadius: BorderRadius.circular(
                          AppMetrics.thumbRadius,
                        ),
                        onTap: () => setState(() {
                          if (!_priceEditorOpen.remove(entry.key)) {
                            _priceEditorOpen.add(entry.key);
                          }
                        }),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.s4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  '${entry.value} × Bs. ${fixed2(linePrice)} ($priceType)',
                                  style: AppText.rowSubtitle(
                                    context,
                                    color: AppColors.cyanDark,
                                  ),
                                ),
                              ),
                              Icon(
                                priceOpen
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                                size: AppIconSize.s18,
                                color: AppColors.cyanDark,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.s12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Bs. ${fixed2(linePrice * entry.value)}',
                    key: ValueKey('cart-subtotal-${entry.key}'),
                    style: AppText.rowTitle(
                      context,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                  AppStepper(
                    value: '${entry.value}',
                    minusRemoves: entry.value <= 1,
                    onMinus: entry.value <= 1
                        ? remove
                        : () => setState(() {
                            _cartChanged();
                            _cartItems[entry.key] = entry.value - 1;
                          }),
                    onPlus: entry.value >= available
                        ? null
                        : () => setState(() {
                            _cartChanged();
                            _cartItems[entry.key] = entry.value + 1;
                          }),
                  ),
                ],
              ),
            ],
          ),
          if (entry.value >= available)
            Text(
              'Máximo disponible: $available',
              style: AppText.rowSubtitle(context),
            ),
          if (priceOpen)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.s4),
              child: AppMiniToggle<String>(
                segments: const [
                  AppSegment('A', 'Precio A'),
                  AppSegment('B', 'Precio B'),
                ],
                selected: priceType,
                onChanged: (type) => setState(() {
                  _cartChanged();
                  _cartPriceTypes[entry.key] = type;
                }),
              ),
            ),
        ],
      ),
    );
  }
}
