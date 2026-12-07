import '../../config/quantity_format.dart';
import 'package:flutter/material.dart';
import '../../application/module_permission_provider.dart';
import '../../models/access_control.dart';
import '../widgets/module_gate.dart';
import '../widgets/form_style.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/material_provider.dart';
import '../../application/unit_provider.dart';
import '../../config/rounding.dart';
import '../../models/material_model.dart';
import '../../models/unit_model.dart';
import '../../theme/app_theme.dart';
import '../widgets/app_buttons.dart';
import '../widgets/confirm_cancel_dialog.dart';
import '../widgets/discard_guard.dart';
import '../widgets/live_validation.dart';
import '../widgets/single_flight.dart';
import '../../application/form_validation.dart';
import '../widgets/app_sheet.dart';
import '../widgets/form_widgets.dart';
import '../widgets/linked_price_fields.dart';
import '../widgets/unit_quantity_input.dart';
import '../widgets/decimal_input.dart';

const String autoPurchaseHint =
    'Al guardar se registrará una compra por el stock agregado';
const String priceQuantityLabel = 'Cantidad del total pagado';
const String priceQuantityHelper =
    'Solo para calcular el precio; no cambia el stock';

class MaterialDialog extends ConsumerStatefulWidget {
  final MaterialModel? material;
  final Function(
    int materialId,
    String materialName,
    double pricePerUnit,
    double stock,
  )?
  onSaved;

  final AppModule? from;

  const MaterialDialog({super.key, this.material, this.onSaved, this.from});

  @override
  ConsumerState<MaterialDialog> createState() => _MaterialDialogState();
}

class _MaterialDialogState extends ConsumerState<MaterialDialog>
    with SingleFlight<MaterialDialog>, LiveValidation<MaterialDialog> {
  String? _accessError;
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descController;
  late final TextEditingController _stockController;
  late final TextEditingController _priceController;
  late final LinkedPriceController _container;
  final _quantityController = TextEditingController(text: '1');
  int? _selectedUnitId;
  late bool _isActive;
  late final String _initialSignature;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.material?.name ?? '');
    _descController = TextEditingController(
      text: widget.material?.description ?? '',
    );
    _stockController = TextEditingController(
      text: widget.material?.stock != null
          ? _stockText(widget.material!)
          : '',
    );
    _priceController = TextEditingController(
      text: widget.material?.pricePerUnit != null
          ? fixed2(widget.material!.pricePerUnit)
          : '',
    );
    _container = LinkedPriceController(price: _priceController);
    if (widget.material != null) {
      _container.setQuantity(1);
      _container.setPrice(widget.material!.pricePerUnit);
    }
    _selectedUnitId = widget.material?.unitId;
    _isActive = widget.material?.isActive ?? true;
    _initialSignature = _signature();
  }

  @override
  GlobalKey<FormState> get validationKey => _formKey;

  @override
  String valuesSnapshot() => _signature();

  @override
  void clearMessages() {}

  String _signature() => [
    _nameController.text,
    _descController.text,
    _stockController.text,
    _priceController.text,
    _quantityController.text,
    _selectedUnitId,
    _isActive,
  ].join('\u0000');

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _stockController.dispose();
    _priceController.dispose();
    _container.dispose();
    _quantityController.dispose();
    super.dispose();
  }

  String _stockText(MaterialModel material) => formatQuantity(material.stock);

  bool _createsPurchase(UnitModel? unit) {
    final stock = double.tryParse(_stockController.text.trim()) ?? 0;
    final current = widget.material?.stock ?? 0;
    final added = roundQuantity(
      stock - current,
      unitType: unit?.type ?? unitTypeMedida,
    );
    return added > 0;
  }

  UnitModel? _unitById(List<UnitModel> units) =>
      units.where((u) => u.id == _selectedUnitId).firstOrNull;

  String? _validateStock(String? value, UnitModel? unit) {
    if (unit != null && wholeNumberUnitNames.contains(unit.name.trim().toLowerCase())) {
      final error = validateDecimal(
        value,
        allowZero: true,
        maxDecimals: 0,
        max: maxQuantity,
      );
      return error;
    }
    final error = validateDecimal(
      value,
      allowZero: true,
      maxDecimals: 2,
      max: maxQuantity,
    );
    if (error != null) return error;
    if (unit != null && unit.type == unitTypeContenedor) {
      final quarters = (parseNumber(value) ?? 0) * 4;
      if ((quarters - quarters.roundToDouble()).abs() > 1e-9) {
        return 'Solo se permiten cuartos (0.25, 0.5, 0.75)';
      }
    }
    return null;
  }

  Future<void> _save() async {
    if (widget.material != null &&
        !ref.read(accessControlProvider).canUpdate(AppModule.materiales)) {
      final error = await ref
          .read(materialProvider.notifier)
          .setActive(widget.material!.id, _isActive);
      if (!mounted) return;
      if (error != null) {
        setState(() => _accessError = error);
        return;
      }
      Navigator.pop(context);
      return;
    }
    if (!validateForm()) return;
    final stock = double.tryParse(_stockController.text.trim()) ?? 0;
    final pricePerUnit = _container.resolvedPrice ?? 0;
    final int savedId;
    try {
      savedId = await ref
          .read(materialProvider.notifier)
          .save(
            id: widget.material?.id,
            name: _nameController.text.trim(),
            description: optionalText(_descController.text),
            unitId: _selectedUnitId!,
            stock: stock,
            pricePerUnit: pricePerUnit,
            isActive: _isActive,
            from: widget.from,
          );
    } on AccessDeniedException catch (e) {
      if (mounted) setState(() => _accessError = e.toString());
      return;
    }
    if (mounted) Navigator.pop(context);
    if (widget.onSaved != null) {
      final materials = ref.read(materialProvider).materials;
      final saved = materials.where((m) => m.id == savedId).firstOrNull;
      if (saved != null) {
        widget.onSaved!(saved.id, saved.name, saved.pricePerUnit, saved.stock);
      }
    }
  }

  Future<void> _onToggleActive(bool value) async {
    final confirm = await confirmCancellation(
      context,
      title: value ? '¿Activar el material?' : '¿Desactivar el material?',
      message: value
          ? 'El material volverá a estar disponible para nuevas compras y productos.'
          : 'El material no estará disponible para nuevas compras y productos.',
      confirmLabel: value ? 'Activar' : 'Desactivar',
      confirmKind: value ? AppButtonKind.primary : AppButtonKind.destructive,
    );
    if (!confirm) return;
    setState(() => _isActive = value);
  }

  @override
  Widget build(BuildContext context) {
    return DiscardChangesGuard(
      hasChanges: () => _signature() != _initialSignature,
      onValuesChanged: syncValues,
      changes: Listenable.merge([
        _nameController,
        _descController,
        _stockController,
        _priceController,
        _quantityController,
      ]),
      child: _buildForm(context),
    );
  }

  Widget _buildForm(BuildContext context) {
    final isEditing = widget.material != null;
    final access = ref.watch(accessControlProvider);
    final locked = isEditing && !access.canUpdate(AppModule.materiales);
    final allUnits = ref.watch(unitProvider).units;
    final currentUnit = isEditing
        ? allUnits.where((u) => u.id == widget.material!.unitId).firstOrNull
        : null;
    final units = selectableUnitsFor(allUnits, current: currentUnit);
    final selectedUnit = _unitById(allUnits);
    final isMedida = selectedUnit?.type == unitTypeMedida;
    final unitName = selectedUnit?.name ?? 'unidad';

    return FormSheet(
      locked: locked,
      lockedNotice: deactivateOnlyNotice,
      title: isEditing ? 'Editar material' : 'Nuevo material',
      formKey: _formKey,
      actions: FormActions(
        onSecondary: () => Navigator.maybePop(context),
        primaryLabel: isEditing ? 'Guardar' : 'Crear',
        onPrimary: () => runOnce(_save),
        busy: inFlight,
      ),
      children: [
        LabeledField(
          label: 'Nombre',
          builder: (_) => TextFormField(
            autovalidateMode: AutovalidateMode.onUserInteraction,
            controller: _nameController,
            decoration: const InputDecoration(hintText: 'Nombre del material'),
            validator: validateName,
          ),
        ),
        const SizedBox(height: AppSpacing.s16),

        LabeledField(
          label: 'Descripción',
          builder: (_) => TextFormField(
            autovalidateMode: AutovalidateMode.onUserInteraction,
            controller: _descController,
            decoration: const InputDecoration(hintText: 'Descripción opcional'),
            maxLines: 2,
            validator: validateOptionalText,
          ),
        ),
        const SizedBox(height: AppSpacing.s16),

        AppDropdownField<int>(
          label: 'Unidad',
          hint: 'Seleccionar unidad',
          value: _selectedUnitId,
          helperText: currentUnit != null ? 'Solo unidades del mismo tipo' : null,
          options: [
            for (final u in units)
              DropdownOption<int>(u.id, unitDisplayName(u.name)),
          ],
          onChanged: (val) => setState(() => _selectedUnitId = val),
          validator: (v) => v == null ? 'Se requiere una unidad' : null,
        ),
        const SizedBox(height: AppSpacing.s16),

        LabeledField(
          label: 'Stock',
          builder: (_) => TextFormField(
            autovalidateMode: AutovalidateMode.onUserInteraction,
            controller: _stockController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              decimalCommaFormatter,
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
            ],
            decoration: InputDecoration(
              hintText: '0',
              helperText: _createsPurchase(selectedUnit)
                  ? autoPurchaseHint
                  : null,
            ),
            onChanged: (v) => setState(() {
              if (!isEditing) {
                _container.setQuantity(double.tryParse(v.trim()) ?? 0);
              }
            }),
            validator: (v) => _validateStock(v, selectedUnit),
          ),
        ),
        const SizedBox(height: AppSpacing.s16),
        LinkedPriceFields(
          controller: _container,
          onChanged: () => setState(() {}),
          extraInfo: isMedida ? measureUnitInfoMessage : null,
        ),
        if (isEditing) ...[
          const SizedBox(height: AppSpacing.s16),
          LabeledField(
            label: '$priceQuantityLabel (${unitDisplayName(unitName)})',
            builder: (_) => TextFormField(
              autovalidateMode: AutovalidateMode.onUserInteraction,
              controller: _quantityController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                decimalCommaFormatter,
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
              ],
              decoration: const InputDecoration(
                hintText: '0',
                helperText: priceQuantityHelper,
              ),
              onChanged: (v) => setState(
                () => _container.setQuantity(double.tryParse(v.trim()) ?? 0),
              ),
              validator: (v) =>
                  validateDecimal(v, maxDecimals: 2, max: maxQuantity),
            ),
          ),
        ],

        if (isEditing && access.canDeactivate(AppModule.materiales)) ...[
          const SizedBox(height: AppSpacing.s16),
          AppToggleRow(
            title: 'Material activo',
            subtitle: _isActive
                ? 'Disponible en el sistema'
                : 'No disponible en el sistema',
            value: _isActive,
            onChanged: _onToggleActive,
          ),
        ],
        if (_accessError != null) FormErrorText(_accessError!),
      ],
    );
  }
}
