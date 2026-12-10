import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/module_permission_provider.dart';
import '../../theme/app_theme.dart';
import '../pages/home_page.dart';
import 'contactos_eventos_tab_page.dart';
import 'inventario_tab_page.dart';
import 'nav_resolver.dart';
import 'reportes_bi_tab_page.dart';
import 'ventas_compras_tab_page.dart';
import '../widgets/focus_utils.dart';

String labelForGroup(NavGroupId group, [List<String>? readableModules]) {
  if (readableModules != null) return navTabLabel(group, readableModules);
  switch (group) {
    case NavGroupId.home:
      return 'Inicio';
    case NavGroupId.inventario:
      return 'Inventario';
    case NavGroupId.ventasCompras:
      return 'Ventas';
    case NavGroupId.contactos:
      return 'Contactos';
    case NavGroupId.reportes:
      return 'Reportes';
  }
}

IconData iconForGroup(NavGroupId group, [List<String>? readableModules]) {
  final readable = readableModules;
  switch (group) {
    case NavGroupId.home:
      return Icons.home_rounded;
    case NavGroupId.inventario:
      if (readable != null && !readable.contains('inventario')) {
        return Icons.palette_rounded;
      }
      return Icons.inventory_2_rounded;
    case NavGroupId.ventasCompras:
      if (readable != null && !readable.contains('ventas')) {
        return Icons.shopping_bag_rounded;
      }
      return Icons.shopping_cart_rounded;
    case NavGroupId.contactos:
      if (readable == null) return Icons.people_rounded;
      final cards = resolveContactosCards(readable);
      if (cards.length == 1) {
        switch (cards.single) {
          case ContactosCard.clientes:
            return Icons.person_rounded;
          case ContactosCard.proveedores:
            return Icons.local_shipping_rounded;
          case ContactosCard.eventos:
            return readable.contains('eventos')
                ? Icons.event_rounded
                : Icons.place_rounded;
        }
      }
      return Icons.people_rounded;
    case NavGroupId.reportes:
      if (readable != null && !readable.contains('reportes')) {
        return Icons.insights_rounded;
      }
      return Icons.bar_chart_rounded;
  }
}

Widget bodyForGroup(NavGroupId group) {
  switch (group) {
    case NavGroupId.home:
      return const HomePage();
    case NavGroupId.inventario:
      return const InventarioTabPage();
    case NavGroupId.ventasCompras:
      return const VentasComprasTabPage();
    case NavGroupId.contactos:
      return const ContactosEventosTabPage();
    case NavGroupId.reportes:
      return const ReportesBiTabPage();
  }
}

class MainNavigationPage extends ConsumerStatefulWidget {
  const MainNavigationPage({super.key});

  @override
  ConsumerState<MainNavigationPage> createState() =>
      _MainNavigationPageState();
}

final mainTabIndexProvider = StateProvider.autoDispose<int>((ref) => 0);

class _MainNavigationPageState extends ConsumerState<MainNavigationPage> {
  @override
  Widget build(BuildContext context) {
    final readableModulesAsync = ref.watch(readableModulesProvider);
    final selectedIndex = ref.watch(mainTabIndexProvider);

    return readableModulesAsync.when(
      data: (readableModules) {
        final groups = resolveVisibleGroups(readableModules);
        final index = selectedIndex >= groups.length ? 0 : selectedIndex;

        return Scaffold(
          backgroundColor: AppColors.background,
          resizeToAvoidBottomInset: false,
          body: IndexedStack(
            index: index,
            children: groups.map(bodyForGroup).toList(),
          ),
          bottomNavigationBar: MainBottomBar(
            groups: groups,
            readableModules: readableModules,
            selectedIndex: index,
            onSelect: (i) =>
                ref.read(mainTabIndexProvider.notifier).state = i,
          ),
        );
      },
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (_, _) => const Scaffold(
        body: Center(child: Text('No se pudo cargar la aplicación')),
      ),
    );
  }
}

class MainBottomBar extends StatelessWidget {
  final List<NavGroupId> groups;
  final List<String>? readableModules;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  const MainBottomBar({
    super.key,
    required this.groups,
    this.readableModules,
    required this.selectedIndex,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final overflow = groups.length > maxVisibleNavTabs;
    final visibleGroups = overflow
        ? groups.sublist(0, maxVisibleNavTabs - 1)
        : groups;
    final overflowGroups = overflow
        ? groups.sublist(maxVisibleNavTabs - 1)
        : const <NavGroupId>[];

    return SafeArea(
      top: false,
      child: Container(
        height: AppExtent.e64,
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            for (final group in visibleGroups)
              Expanded(
                child: _NavTabButton(
                  label: labelForGroup(group, readableModules),
                  icon: iconForGroup(group, readableModules),
                  selected: groups.indexOf(group) == selectedIndex,
                  onTap: () => onSelect(groups.indexOf(group)),
                ),
              ),
            if (overflow)
              Expanded(
                child: _NavTabButton(
                  label: 'Más',
                  icon: Icons.more_horiz_rounded,
                  selected: overflowGroups.contains(groups[selectedIndex]),
                  onTap: () => _showOverflowSheet(context, overflowGroups),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _showOverflowSheet(BuildContext context, List<NavGroupId> overflowGroups) {
    dismissKeyboard();
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppMetrics.sheetRadius),
        ),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: overflowGroups
              .map(
                (group) => ListTile(
                  leading: Icon(iconForGroup(group, readableModules), color: AppColors.cyanDark),
                  title: Text(labelForGroup(group, readableModules)),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    onSelect(groups.indexOf(group));
                  },
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}

class _NavTabButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _NavTabButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.cyanDark : AppColors.textSecondary;
    return InkWell(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: color, size: AppIconSize.s22),
          const SizedBox(height: AppSpacing.s2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textScaler: MediaQuery.textScalerOf(
              context,
            ).clamp(maxScaleFactor: 1.2),
            style: TextStyle(
              color: color,
              fontSize: AppMetrics.navLabelSize,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
