import 'package:flutter/material.dart';
import '../../models/access_control.dart';
import '../../application/module_permission_provider.dart';
import '../widgets/module_gate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/category_provider.dart';
import '../../application/category_catalog_filter.dart';
import '../../application/record_search.dart';
import '../../models/category_model.dart';
import '../../models/default_records.dart';
import '../widgets/app_group.dart';
import '../widgets/app_sheet.dart';
import '../widgets/flat_controls.dart';
import '../widgets/screen_header.dart';
import '../widgets/flat_list.dart';
import '../widgets/protected_record_icon.dart';
import '../widgets/record_detail.dart';
import '../widgets/record_list.dart';
import '../widgets/status_badge.dart';
import '../../theme/app_theme.dart';
import '../dialogs/category_dialog.dart';
import '../widgets/app_controls.dart';
import '../widgets/filter_panel.dart';
import '../widgets/empty_state.dart';
import '../widgets/sync_refresh.dart';

class CategoriesPage extends ConsumerStatefulWidget {
  const CategoriesPage({super.key});

  @override
  ConsumerState<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends ConsumerState<CategoriesPage> {
  bool _isGrid = false;

  @override
  Widget build(BuildContext context) {
    final access = ref.watch(accessControlProvider);
    final state = ref.watch(categoryProvider);
    final filter = ref.watch(categoryCatalogFilterProvider);
    final setFilter = ref.read(categoryCatalogFilterProvider.notifier);
    final visible = filter.apply(
      state.categories,
      index: ref.watch(categorySearchIndexProvider),
    );

    return AppListBody(
      floatingActionButton: access.canCreate(AppModule.inventario)
          ? FlatFab(
              heroTag: 'categories_page_fab',
              onPressed: () => _showForm(context, null),
            )
          : null,
      filter: FilterArea(
            extra: ViewModeButton(
              isGrid: _isGrid,
              onChanged: (value) => setState(() => _isGrid = value),
            ),
            search: AppSearchBar(
              initialText: filter.query,
              hintText: 'Buscar categoría',
              onChanged: (value) =>
                  setFilter.update((f) => f.copyWith(query: value)),
            ),
            fields: [
              FilterDropdown<CategoryStatusFilter>(
                label: 'Estado',
                options: const [
                  FilterOption(CategoryStatusFilter.all, 'Todas'),
                  FilterOption(CategoryStatusFilter.active, 'Activas'),
                  FilterOption(CategoryStatusFilter.inactive, 'Inactivas'),
                ],
                current: filter.status,
                defaultValue: CategoryStatusFilter.all,
                onApply: (value) =>
                    setFilter.update((f) => f.copyWith(status: value)),
              ),
            ],
          ),
      child: state.isLoading
                  ? const RefreshFill(child: CircularProgressIndicator())
                  : state.categories.isEmpty
                  ? RefreshFill(
                      child: AppEmptyState.list(
                        plural: 'categorías',
                        icon: Icons.category_rounded,
                        actionLabel: access.canCreate(AppModule.inventario)
                            ? 'Nueva categoría'
                            : null,
                        onAction: access.canCreate(AppModule.inventario)
                            ? () => _showForm(context, null)
                            : null,
                      ),
                    )
                  : visible.isEmpty
                  ? const RefreshFill(
                      center: false,
                      child: AppEmptyState.noMatch(),
                    )
                  : _isGrid
                  ? _GridView(categories: visible)
                  : _ListViewWidget(categories: visible),
    );
  }
}

void _showForm(BuildContext context, CategoryModel? category) {
  showFormSheet<void>(
    context,
    builder: (_) => CategoryDialog(category: category),
  );
}

void _showDetail(BuildContext context, CategoryModel category) {
  final description = category.description;
  showAppSheet<void>(
    context,
    builder: (sheetContext) => RecordDetailSheet(
      title: 'Categoría',
      onEdit:
          category.isDefault ||
              !readAccess(context).canUpdate(AppModule.inventario)
          ? null
          : () => _showForm(context, category),
      actions: [
        if (!category.isDefault &&
            readAccess(context).canDeactivate(AppModule.inventario))
          _categoryToggle(sheetContext, category),
      ],
      children: [
        RecordHeadline(
          title: category.name,
          thumb: RecordThumb(
            imagePath: category.image,
            icon: Icons.category_rounded,
            size: AppIconSize.s120,
          ),
          pill: _pill(category),
          note: category.isDefault
              ? DefaultRecords.protectedCategoryMessage
              : null,
        ),
        AppSection(
          children: [
            AppValueRow(
              label: 'Descripción',
              value: description == null || description.isEmpty
                  ? 'Sin descripción'
                  : description,
            ),
          ],
        ),
      ],
    ),
  );
}

DetailAction _categoryToggle(BuildContext context, CategoryModel category) {
  final container = ProviderScope.containerOf(context, listen: false);
  final notifier = container.read(categoryProvider.notifier);
  return activeToggleAction(
    isActive: category.isActive,
    noun: 'categoría',
    article: 'la',
    activateMessage:
        'La categoría volverá a estar disponible para nuevos productos.',
    deactivateMessage: 'La categoría no estará disponible para nuevos productos.',
    deactivatePrecheck: () => notifier.deactivateBlockedReason(category.id),
    setActive: (value) async {
      await notifier.setActive(category.id, value);
      return container.read(categoryProvider).error;
    },
  );
}

StatusBadge _pill(CategoryModel category) => StatusBadge.forState(
  isActive: category.isActive,
  activeLabel: 'Activa',
  inactiveLabel: 'Inactiva',
);

class _ListViewWidget extends StatelessWidget {
  final List<CategoryModel> categories;

  const _ListViewWidget({required this.categories});

  @override
  Widget build(BuildContext context) {
    return AppGroupListView(
      itemCount: categories.length,
      itemBuilder: (context, index) {
        final cat = categories[index];
        return _CategoryRow(
          category: cat,
          onTap: () => _showDetail(context, cat),
        );
      },
    );
  }
}

class _GridView extends StatelessWidget {
  final List<CategoryModel> categories;

  const _GridView({required this.categories});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: AppFlat.gridWithFab,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: AppSpacing.s16,
        mainAxisSpacing: AppSpacing.s16,
        childAspectRatio: 0.9,
      ),
      itemCount: categories.length,
      itemBuilder: (context, index) {
        final cat = categories[index];
        return FlatTile(
          imagePath: cat.image,
          icon: Icons.category_rounded,
          title: cat.name,
          pill: cat.isActive ? null : _pill(cat),
          onTap: () => showCatalogPopup(
            context,
            title: cat.name,
            icon: Icons.category_rounded,
            imagePath: cat.image,
            description: cat.description,
          ),
        );
      },
    );
  }
}

class _CategoryRow extends StatelessWidget {
  final CategoryModel category;
  final VoidCallback onTap;

  const _CategoryRow({required this.category, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final description = category.description;
    return RecordRow(
      onTap: onTap,
      leading: RecordLeading(name: category.name, imagePath: category.image),
      title: category.name,
      subtitle: description == null || description.isEmpty
          ? 'Sin descripción'
          : description,
      badge: category.isActive ? null : _pill(category),
      accessory: category.isDefault
          ? const ProtectedRecordIcon(
              message: DefaultRecords.protectedCategoryMessage,
            )
          : null,
    );
  }
}
