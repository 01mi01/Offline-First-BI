import '../../config/quantity_format.dart';
import 'package:flutter/material.dart';
import '../../application/module_permission_provider.dart';
import '../../models/access_control.dart';
import '../widgets/module_gate.dart';
import 'location_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/purchase_provider.dart';
import '../../application/supplier_provider.dart';
import '../../application/material_provider.dart';
import '../../application/unit_provider.dart';
import '../../models/purchase_model.dart';
import '../../models/unit_model.dart';
import '../../theme/app_theme.dart';
import '../dialogs/supplier_dialog.dart';
import '../dialogs/material_dialog.dart';
import '../widgets/linked_price_fields.dart'
    show
        LinkedPriceController,
        LinkedPriceFields,
        measureUnitInfoMessage,
        priceInfoMessage;
import '../widgets/unit_quantity_input.dart';
import '../../application/location_provider.dart';
import '../../application/location_options.dart' show locationLabel;
import '../../application/event_provider.dart';
import '../widgets/focus_utils.dart';
import '../widgets/app_controls.dart';
import '../../application/form_validation.dart';
import '../../config/date_formatters.dart';
import '../widgets/form_style.dart';
import '../widgets/form_widgets.dart';
import '../widgets/searchable_picker.dart';
import '../widgets/transaction_date_field.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_group.dart';
import '../widgets/app_style.dart';
import '../../models/default_records.dart';
import '../../config/app_clock.dart';
import '../../config/rounding.dart';
import '../widgets/discard_guard.dart';
import '../widgets/live_validation.dart';
import '../widgets/single_flight.dart';
import '../widgets/empty_state.dart';
import '../widgets/picker_options.dart';
import '../widgets/decimal_input.dart';

class PurchaseDialog extends ConsumerStatefulWidget {
  final PurchaseModel? purchase;

  const PurchaseDialog({super.key, this.purchase});

  @override
  ConsumerState<PurchaseDialog> createState() => _PurchaseDialogState();
}

class _PurchaseDialogState extends ConsumerState<PurchaseDialog>
    with SingleFlight<PurchaseDialog>, LiveValidation<PurchaseDialog> {
  final _formKey = GlobalKey<FormState>();
  final _descriptionController = TextEditingController();
  final _totalController = TextEditingController();
  final _notesController = TextEditingController();

  int? _selectedSupplierId;
  bool _isMaterial = true;
  int? _selectedLocationId;
  int? _selectedEventId;
  final List<Map<String, dynamic>> _materialItems = [];
  late String _initialSignature;
  String? _error;
  bool _totalOverridden = false;
  late DateTime _date = widget.purchase?.date ?? appNow();
  bool _detailsOpen = false;
  bool _dateChanged = false;

  @override
  GlobalKey<FormState> get validationKey => _formKey;

  @override
  String valuesSnapshot() => _signature();

  @override
  void clearMessages() {_error = null;}

  String? get _itemsError =>
      submitAttempted && _isMaterial && _materialItems.isEmpty
          ? 'Se requiere al menos un material'
          : null;

  String _signature() => [
    _selectedSupplierId,
    _isMaterial,
    _selectedLocationId,
    _selectedEventId,
    _date.millisecondsSinceEpoch,
    _descriptionController.text,
    !_isMaterial || _totalOverridden ? _totalController.text : '',
    _notesController.text,
    for (final item in _materialItems)
      '${item['materialId']}:${item['quantity']}:${item['unitPrice']}',
  ].join('\u0000');

  @override
  void initState() {
    super.initState();
    _totalController.addListener(_clearError);
    if (widget.purchase != null) {
      _selectedSupplierId = widget.purchase!.supplierId;
      _isMaterial = widget.purchase!.isMaterial;
      _selectedLocationId = widget.purchase?.locationId;
      _selectedEventId = widget.purchase?.eventId;
      _descriptionController.text = widget.purchase!.description ?? '';
      _totalController.text = widget.purchase!.totalAmount > 0
          ? fixed2(widget.purchase!.totalAmount)
          : '';
      _notesController.text = widget.purchase!.notes ?? '';
      _loadExistingItems();
    }
    _initialSignature = _signature();
  }

  Future<void> _loadExistingItems() async {
    if (widget.purchase == null || !widget.purchase!.isMaterial) return;
    final items = await ref
        .read(purchaseProvider.notifier)
        .getItemsForPurchase(widget.purchase!.id);
    if (mounted) {
      final pristine = _signature() == _initialSignature;
      setState(() {
        for (final item in items) {
          _materialItems.add({
            'materialId': item.materialId,
            'materialName': item.materialName,
            'quantity': item.quantity,
            'unitPrice': item.unitPrice,
          });
        }
        final calculated = ref
            .read(purchaseRepositoryProvider)
            .calculateMaterialsTotal(_materialItems);
        _totalOverridden =
            (widget.purchase!.totalAmount - calculated).abs() > 0.005;
        _recalcTotal();
      });
      if (pristine) _initialSignature = _signature();
    }
  }

  void _clearError() {
    if (_error != null && mounted) setState(() => _error = null);
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _totalController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _recalcTotal() {
    if (!_isMaterial || _totalOverridden) return;
    final total = ref
        .read(purchaseRepositoryProvider)
        .calculateMaterialsTotal(_materialItems);
    _totalController.text = fixed2(total);
  }

  static TextInputFormatter _amountFormatter() =>
      TextInputFormatter.withFunction((oldValue, newValue) {
        final text = newValue.text;
        if (text.isEmpty || text == '0') return newValue;
        if (!RegExp(r'^[0-9.]*$').hasMatch(text)) return oldValue;
        if (text.startsWith('0') && !text.startsWith('0.')) return oldValue;
        if (double.tryParse(text) == null && text != '.') return oldValue;
        return newValue;
      });

  void _showAddSupplierSheet() {
    dismissKeyboard();
    showFormSheet<void>(
      context,
      builder: (_) => SupplierDialog(
        from: AppModule.compras,
        onSaved: (supplierId) {
          setState(() {
            _selectedSupplierId = supplierId;
            _error = null;
          });
        },
      ),
    );
  }

  void _showAddLocationSheet() {
    dismissKeyboard();
    showFormSheet<void>(
      context,
      builder: (_) => LocationDialog(
        from: AppModule.compras,
        onSaved: (locationId) {
          setState(() => _selectedLocationId = locationId);
        },
      ),
    );
  }

  void _showAddMaterialItem() {
    dismissKeyboard();
    showFormSheet<void>(
      context,
      heightFactor: 0.94,
      builder: (_) => _AddMaterialItemSheet(
        existingMaterialIds: {
          for (final item in _materialItems) item['materialId'] as int,
        },
        onAdded: (item) {
          setState(() {
            _error = null;
            _materialItems.add(item);
            _recalcTotal();
          });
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

  String? _validateTotal(String? value) =>
      validateAmountField(value, required: !_isMaterial);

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
    if ((_isMaterial && _materialItems.isEmpty) || !valid) return;

    var total = round2(double.tryParse(_totalController.text.trim()) ?? 0);
    if (_isMaterial && _totalController.text.trim().isEmpty) {
      total = ref
          .read(purchaseRepositoryProvider)
          .calculateMaterialsTotal(_materialItems);
    }
    if (total <= 0) {
      setState(() => _error = 'El total debe ser mayor a 0');
      return;
    }

    setState(() => _error = null);

    String? error;
    if (widget.purchase == null) {
      error = await ref
          .read(purchaseProvider.notifier)
          .createPurchase(
            supplierId: _selectedSupplierId,
            locationId: _selectedLocationId,
            eventId: _selectedEventId,
            isMaterial: _isMaterial,
            description: optionalText(_descriptionController.text),
            totalAmount: total,
            date: _dateChanged ? _date : appNow(),
            notes: optionalText(_notesController.text),
            items: _isMaterial ? _materialItems : [],
          );
    } else {
      error = await ref
          .read(purchaseProvider.notifier)
          .editPurchase(
            purchaseId: widget.purchase!.id,
            supplierId: _selectedSupplierId,
            locationId: _selectedLocationId,
            eventId: _selectedEventId,
            isMaterial: _isMaterial,
            description: optionalText(_descriptionController.text),
            totalAmount: total,
            date: _date,
            notes: optionalText(_notesController.text),
            newItems: _isMaterial ? _materialItems : [],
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
        _descriptionController,
        _totalController,
        _notesController,
      ]),
      child: _buildForm(context),
    );
  }

  Widget _buildForm(BuildContext context) {
    final isEditing = widget.purchase != null;
    final allSuppliers = ref.watch(supplierProvider).suppliers;
    final suppliers = allSuppliers
        .where(
          (s) => !s.isDefault && (s.isActive || s.id == _selectedSupplierId),
        )
        .toList();
    final supplierValue = suppliers.any((s) => s.id == _selectedSupplierId)
        ? _selectedSupplierId
        : null;

    final allMaterials = ref.watch(materialProvider).materials;
    final allUnits = ref.watch(unitProvider).units;
    UnitModel? unitOf(Object? materialId) {
      final material = allMaterials
          .where((m) => m.id == materialId)
          .firstOrNull;
      if (material == null) return null;
      return allUnits.where((u) => u.id == material.unitId).firstOrNull;
    }

    final access = ref.watch(accessControlProvider);
    final locked = isEditing && !access.canUpdate(AppModule.compras);

    return AppSheetScaffold(
      title: isEditing ? 'Editar compra' : 'Nueva compra',
      actions: FormActions(
        primaryLabel: isEditing
            ? 'Guardar'
            : _isMaterial
            ? 'Registrar compra'
            : 'Registrar gasto',
        onPrimary: locked ? null : () => runOnce(_save),
        busy: inFlight,
        requireChanges: isEditing,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            if (locked)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: AppSpacing.s16),
                child: LockedFormNotice(cancelOnlyNotice),
              ),
            EditLock(
              locked: locked,
              child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
              child: AppSegmented<bool>(
                expand: true,
                segments: const [
                  AppSegment(true, 'Materiales'),
                  AppSegment(false, 'Gasto general'),
                ],
                selected: _isMaterial,
                onChanged: (value) {
                  if (value == _isMaterial) return;
                  setState(() {
                    _error = null;
                            _isMaterial = value;
                    _totalOverridden = false;
                    _materialItems.clear();
                    _totalController.clear();
                    _descriptionController.clear();
                  });
                },
              ),
            ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.s16,
                  AppSpacing.s8,
                  AppSpacing.s16,
                  AppSpacing.s32 + MediaQuery.paddingOf(context).bottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: lockChildren(locked, [
                    if (_isMaterial) ...[
                      FormSectionLabel(
                        'Materiales',
                        action: locked
                            ? null
                            : FormAddButton(onPressed: _showAddMaterialItem),
                      ),
                      AppSection(
                        padding: EdgeInsets.zero,
                        children: _materialItems.isEmpty
                            ? [
                                AppEmptyState.list(
                                  plural: 'materiales',
                                  adjective: 'agregados',
                                  icon: Icons.palette_rounded,
                                  compact: true,
                                ),
                              ]
                            : [
                                for (var i = 0; i < _materialItems.length; i++)
                                  _materialRow(context, i, unitOf),
                              ],
                      ),
                      if (_itemsError != null) FormErrorText(_itemsError!),
                      const SizedBox(height: AppSpacing.s16),
                      LabeledField(
                        label: 'Total (Bs.)',
                        builder: (_) => TextFormField(
                          key: const ValueKey('purchase-total-materials'),
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: _totalController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [decimalCommaFormatter, _amountFormatter()],
                          validator: _validateTotal,
                          decoration: InputDecoration(
                            hintText: '0.00',
                            helperText: _totalOverridden
                                ? 'Total escrito a mano'
                                : 'Calculado de los materiales; se puede editar',
                            suffixIcon: _totalOverridden
                                ? IconButton(
                                    tooltip: 'Usar el total calculado',
                                    icon: Icon(
                                      Icons.restart_alt_rounded,
                                      color: AppColors.textSecondary,
                                    ),
                                    onPressed: () => setState(() {
                                      _totalOverridden = false;
                                      _recalcTotal();
                                    }),
                                  )
                                : null,
                          ),
                          onChanged: (_) {
                            if (!_totalOverridden) {
                              setState(() => _totalOverridden = true);
                            }
                          },
                        ),
                      ),
                    ] else ...[
                      LabeledField(
                        label: 'Descripción del gasto',
                        builder: (_) => TextFormField(
                          key: const ValueKey('purchase-description'),
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: _descriptionController,
                          minLines: 2,
                          maxLines: 4,
                          decoration: const InputDecoration(
                            hintText: 'Por ejemplo, alquiler del puesto en la feria',
                          ),
                          validator: (v) =>
                              validateRequired(v) ?? validateOptionalText(v),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.s16),
                      LabeledField(
                        label: 'Total (Bs.)',
                        builder: (_) => TextFormField(
                          key: const ValueKey('purchase-total-expense'),
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          controller: _totalController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [decimalCommaFormatter, _amountFormatter()],
                          decoration: const InputDecoration(hintText: '0.00'),
                          validator: _validateTotal,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.s16),
                    SearchablePickerField<int>(
                      label: 'Proveedor',
                      searchHint: 'Buscar proveedor',
                      value: supplierValue,
                      options: supplierPickerOptions(
                        suppliers,
                        noneLabel: DefaultRecords.supplier,
                      ),
                      onChanged: (val) => setState(() {
                        _selectedSupplierId = val;
                        _error = null;
                      }),
                      labelAction:
                          !locked &&
                              access.canQuickAdd(
                                AppModule.proveedores,
                                AppModule.compras,
                              )
                          ? FormAddButton(
                              label: 'Nuevo proveedor',
                              onPressed: _showAddSupplierSheet,
                            )
                          : null,
                    ),
                    const SizedBox(height: AppSpacing.s16),
                    CollapsibleFormSection(
                      title: 'Más detalles',
                      summary: _detailsSummary(),
                      expanded: _detailsOpen,
                      onChanged: (value) =>
                          setState(() => _detailsOpen = value),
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
                            onChanged: (val) =>
                                setState(() => _selectedLocationId = val),
                            labelAction:
                                !locked &&
                                    access.canQuickAdd(
                                      AppModule.ubicaciones,
                                      AppModule.compras,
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
                              minLines: 2,
                              maxLines: 4,
                              decoration: const InputDecoration(
                                hintText: 'Observaciones opcionales',
                              ),
                              validator: validateOptionalText,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.s24),
                    if (_error != null) FormErrorText(_error!),
                  ]),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _materialRow(
    BuildContext context,
    int index,
    UnitModel? Function(Object?) unitOf,
  ) {
    final item = _materialItems[index];
    final quantity = item['quantity'] as double;
    final unitPrice = item['unitPrice'] as double;
    final unitName = unitOf(item['materialId'])?.name;
    void remove() => setState(() {
      _error = null;
      _materialItems.removeAt(index);
      _recalcTotal();
    });
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.s16,
        AppSpacing.s10,
        AppSpacing.s12,
        AppSpacing.s10,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item['materialName'] as String,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.rowTitle(
                    context,
                  ).copyWith(fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: AppSpacing.s2),
                Text(
                  '${quantityWithUnit(quantity, unitName)} × Bs. ${fixed2(unitPrice)}',
                  style: AppText.rowSubtitle(context),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.s12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'Bs. ${fixed2(quantity * unitPrice)}',
                style: AppText.rowTitle(
                  context,
                ).copyWith(fontWeight: FontWeight.w600),
              ),
              AppStepper(
                value: formatQuantity(quantity),
                minusRemoves: quantity <= 1,
                removeTooltip: 'Quitar material',
                onMinus: quantity <= 1
                    ? remove
                    : () => setState(() {
                        _error = null;
                        _materialItems[index]['quantity'] = quantity - 1;
                        _recalcTotal();
                      }),
                onPlus: () => setState(() {
                  _error = null;
                  _materialItems[index]['quantity'] = quantity + 1;
                  _recalcTotal();
                }),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AddMaterialItemSheet extends ConsumerStatefulWidget {
  final Function(Map<String, dynamic>) onAdded;
  final Set<int> existingMaterialIds;

  const _AddMaterialItemSheet({
    required this.onAdded,
    required this.existingMaterialIds,
  });

  @override
  ConsumerState<_AddMaterialItemSheet> createState() =>
      _AddMaterialItemSheetState();
}

class _AddMaterialItemSheetState extends ConsumerState<_AddMaterialItemSheet>
    with SingleFlight<_AddMaterialItemSheet>, LiveValidation<_AddMaterialItemSheet> {
  final _formKey = GlobalKey<FormState>();
  final _quantityController = TextEditingController();
  final _priceController = TextEditingController();
  int? _selectedMaterialId;
  String? _selectedMaterialName;
  double _fractionQuantity = 0;
  late final LinkedPriceController _container = LinkedPriceController(
    price: _priceController,
  );
  late final String _initialSignature;

  @override
  GlobalKey<FormState> get validationKey => _formKey;

  @override
  String valuesSnapshot() => _signature();

  @override
  void clearMessages() {}

  String? get _materialError =>
      _duplicateError(_selectedMaterialId) ??
      (submitAttempted && _selectedMaterialId == null
          ? 'Se requiere un material'
          : null);

  String? get _quantityError =>
      submitAttempted && _isContainer(_selectedMaterialId) && _fractionQuantity <= 0
          ? 'Se requiere una cantidad'
          : null;

  String _signature() => [
    _selectedMaterialId,
    _quantityController.text,
    _fractionQuantity,
    _priceController.text,
  ].join('\u0000');

  @override
  void initState() {
    super.initState();
    _initialSignature = _signature();
    _quantityController.addListener(() {
      if (!_isContainer(_selectedMaterialId)) {
        setState(() => _container.setQuantity(_currentQuantity));
      }
    });
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _priceController.dispose();
    _container.dispose();
    super.dispose();
  }

  UnitModel? _unitOf(int? materialId) {
    final material = ref
        .read(materialProvider)
        .materials
        .where((m) => m.id == materialId)
        .firstOrNull;
    if (material == null) return null;
    return ref
        .read(unitProvider)
        .units
        .where((u) => u.id == material.unitId)
        .firstOrNull;
  }

  bool _isContainer(int? materialId) {
    final unit = _unitOf(materialId);
    return unit != null && isFractionFriendlyUnitType(unit.type);
  }

  bool _isMedida(int? materialId) => _unitOf(materialId)?.type == unitTypeMedida;

  double get _currentQuantity => _isContainer(_selectedMaterialId)
      ? _fractionQuantity
      : (double.tryParse(_quantityController.text.trim()) ?? 0);

  void _resetFor(double? pricePerUnit) {
    _fractionQuantity = 0;
    _quantityController.clear();
    _container.setQuantity(0);
    _container.setPrice(pricePerUnit);
  }

  String? _duplicateError(int? materialId) =>
      materialId != null && widget.existingMaterialIds.contains(materialId)
      ? 'Ese material ya está en la compra. Se puede quitar de la lista o cambiar su cantidad con + y −.'
      : null;

  void _showCreateMaterialSheet() {
    dismissKeyboard();
    showFormSheet<void>(
      context,
      builder: (_) => MaterialDialog(
        from: AppModule.compras,
        onSaved: (materialId, materialName, pricePerUnit, _) {
          if (mounted) {
            setState(() {
              _selectedMaterialId = materialId;
              _selectedMaterialName = materialName;
              _resetFor(pricePerUnit);
              _quantityController.clear();
            });
          }
        },
      ),
    );
  }

  void _add() {
    final valid = validateForm();
    if (_materialError != null || _quantityError != null || !valid) return;
    final quantity = roundQuantity(
      _currentQuantity,
      unitType: _unitOf(_selectedMaterialId)?.type ?? 'medida',
    );
    final unitPrice = _container.resolvedPrice ?? 0;
    widget.onAdded({
      'materialId': _selectedMaterialId,
      'materialName': _selectedMaterialName,
      'quantity': quantity,
      'unitPrice': unitPrice,
    });
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return DiscardChangesGuard(
      hasChanges: () => _signature() != _initialSignature,
      onValuesChanged: syncValues,
      changes: Listenable.merge([
        _quantityController,
        _priceController,
      ]),
      child: _buildForm(context),
    );
  }

  Widget _buildForm(BuildContext context) {
    final materials = ref
        .watch(materialProvider)
        .materials
        .where((m) => m.isActive)
        .toList();
    final units = ref.watch(unitProvider).units;
    final selectedMaterial = materials
        .where((m) => m.id == _selectedMaterialId)
        .firstOrNull;
    final selectedUnit = selectedMaterial != null
        ? units.where((u) => u.id == selectedMaterial.unitId).firstOrNull
        : null;
    final discrete =
        selectedUnit != null &&
        isDiscreteUnit(selectedUnit.type, selectedUnit.name);
    final label = selectedUnit != null
        ? 'Cantidad (${unitDisplayName(selectedUnit.name)})'
        : 'Cantidad';

    return AppSheetScaffold(
      title: 'Agregar material',
      actions: FormActions(
        primaryLabel: 'Agregar',
        onPrimary: () => runOnce(() async => _add()),
        busy: inFlight,
      ),
      child: Form(
        key: _formKey,
        child: FormScroll(
            children: [
              SearchablePickerField<int>(
                label: 'Material',
                searchHint: 'Buscar material',
                value: _selectedMaterialId,
                options: materialPickerOptions(
                  materials,
                  ref.watch(unitProvider).units,
                ),
                onChanged: (val) {
                  final mat = materials.where((m) => m.id == val).firstOrNull;
                  setState(() {
                    _selectedMaterialId = val;
                    _selectedMaterialName = mat?.name;
                    _resetFor(mat?.pricePerUnit);
                  });
                },
                labelAction:
                    ref
                        .watch(accessControlProvider)
                        .canQuickAdd(AppModule.materiales, AppModule.compras)
                    ? FormAddButton(
                        label: 'Nuevo material',
                        onPressed: _showCreateMaterialSheet,
                      )
                    : null,
              ),
              if (_materialError != null) FormErrorText(_materialError!),
              const SizedBox(height: AppSpacing.s16),
              if (selectedUnit != null &&
                  isFractionFriendlyUnitType(selectedUnit.type))
                FractionQuantityPicker(
                  unit: selectedUnit.name,
                  value: _fractionQuantity,
                  onChanged: (v) => setState(() {
                    _fractionQuantity = v;
                    _container.setQuantity(v);
                  }),
                )
              else if (discrete)
                WholeNumberQuantityField(
                  controller: _quantityController,
                  labelText: label,
                  extraValidator: (qty) =>
                      qty > maxQuantity ? 'El valor es demasiado grande' : null,
                )
              else
                LabeledField(
                  label: label,
                  builder: (_) => TextFormField(
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    controller: _quantityController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(hintText: '0'),
                    inputFormatters: [
                      decimalCommaFormatter,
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
                    validator: (v) =>
                        validateDecimal(v, maxDecimals: 2, max: maxQuantity),
                  ),
                ),
              if (_quantityError != null) FormErrorText(_quantityError!),
              const SizedBox(height: AppSpacing.s16),
              LinkedPriceFields(
                controller: _container,
                onChanged: () => setState(() {}),
                priceLabel: 'Precio por unidad (Bs.)',
              ),
              FormHelperText(
                _isMedida(_selectedMaterialId)
                    ? '$priceInfoMessage $measureUnitInfoMessage'
                    : priceInfoMessage,
              ),
            ],
        ),
      ),
    );
  }
}
