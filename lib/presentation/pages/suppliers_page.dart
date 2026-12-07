import 'package:flutter/material.dart';
import '../../application/module_permission_provider.dart';
import '../widgets/module_gate.dart';
import '../../models/access_control.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/supplier_provider.dart';
import '../../application/record_search.dart';
import '../../application/status_filter.dart';
import '../../models/default_records.dart';
import '../../models/supplier_model.dart';
import '../dialogs/supplier_dialog.dart';
import '../widgets/screen_header.dart';
import '../widgets/app_group.dart';
import '../widgets/app_sheet.dart';
import '../widgets/contact_record.dart';
import '../widgets/record_detail.dart';
import '../widgets/app_controls.dart';
import '../widgets/flat_list.dart';
import '../widgets/profile_button.dart';
import '../widgets/filter_panel.dart';
import '../widgets/empty_state.dart';
import '../widgets/sync_refresh.dart';

class SuppliersPage extends ConsumerWidget {
  const SuppliersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ModuleGate(
      modules: const [AppModule.proveedores],
      title: 'Proveedores',
      child: ScreenScaffold(
        title: 'Proveedores',
        actions: const [ProfileButton()],
        body: const SuppliersListBody(),
      ),
    );
  }
}

class SuppliersListBody extends ConsumerWidget {
  const SuppliersListBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(accessControlProvider);
    final state = ref.watch(supplierProvider);
    final status = ref.watch(supplierStatusFilterProvider);
    final query = ref.watch(supplierListQueryProvider);
    final visible = ref
        .watch(supplierSearchIndexProvider)
        .search(query)
        .where((r) => status.matches(r.isActive))
        .toList();

    return AppListBody(
      floatingActionButton: access.canCreate(AppModule.proveedores)
          ? FlatFab(
              heroTag: 'suppliers_list_body_fab',
              onPressed: () => _showDialog(context, null),
            )
          : null,
      filter: FilterArea(
            search: AppSearchBar(
              initialText: query,
              hintText: 'Buscar proveedor',
              onChanged: (value) =>
                  ref.read(supplierListQueryProvider.notifier).state = value,
            ),
            fields: [
              FilterDropdown<StatusFilter>(
                label: 'Estado',
                options: statusFilterOptions(),
                current: status,
                defaultValue: StatusFilter.all,
                onApply: (value) =>
                    ref.read(supplierStatusFilterProvider.notifier).state = value,
              ),
            ],
          ),
      child: state.isLoading
                  ? const RefreshFill(child: CircularProgressIndicator())
                  : state.suppliers.isEmpty
                  ? RefreshFill(
                      child: AppEmptyState.list(
                        plural: 'proveedores',
                        icon: Icons.local_shipping_rounded,
                        actionLabel: access.canCreate(AppModule.proveedores)
                            ? 'Nuevo proveedor'
                            : null,
                        onAction: access.canCreate(AppModule.proveedores)
                            ? () => _showDialog(context, null)
                            : null,
                      ),
                    )
                  : visible.isEmpty
                  ? const RefreshFill(
                      center: false,
                      child: AppEmptyState.noMatch(),
                    )
                  : AppGroupListView(
                      itemCount: visible.length,
                      itemBuilder: (context, index) {
                        final s = visible[index];
                        final protected = s.isDefault
                            ? DefaultRecords.protectedSupplierMessage
                            : null;
                        return ContactRow(
                          name: s.name,
                          contactInfo: s.contactInfo,
                          isActive: s.isActive,
                          protectedMessage: protected,
                          onTap: () => showContactDetail(
                            context,
                            title: 'Proveedor',
                            name: s.name,
                            contactInfo: s.contactInfo,
                            isActive: s.isActive,
                            protectedMessage: protected,
                            onEdit: access.canUpdate(AppModule.proveedores)
                                ? () => _showDialog(context, s)
                                : null,
                            actions: [
                              if (access.canDeactivate(AppModule.proveedores))
                                activeToggleAction(
                                  isActive: s.isActive,
                                  noun: 'proveedor',
                                  article: 'el',
                                  activateMessage:
                                      'El proveedor volverá a estar disponible para nuevas compras.',
                                  deactivateMessage:
                                      'El proveedor no estará disponible para nuevas compras.',
                                  setActive: (value) => ref
                                      .read(supplierProvider.notifier)
                                      .setActive(s.id, value),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
    );
  }

  void _showDialog(BuildContext context, SupplierModel? supplier) {
    showFormSheet<void>(
      context,
      builder: (_) => SupplierDialog(supplier: supplier),
    );
  }
}
