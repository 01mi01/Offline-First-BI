import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/module_permission_provider.dart';
import '../pages/purchases_page.dart';
import '../pages/sales_page.dart';
import 'module_tab_page.dart';
import 'nav_resolver.dart';

class VentasComprasTabPage extends ConsumerWidget {
  const VentasComprasTabPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modules = ref.watch(readableModulesProvider).valueOrNull ?? const [];
    final cards = resolveVentasComprasCards(modules);
    return ModuleTabPage(
      group: NavGroupId.ventasCompras,
      title: navTabLabel(NavGroupId.ventasCompras, modules),
      emptyIcon: Icons.point_of_sale_rounded,
      emptyText: 'Esta cuenta no tiene acceso a ventas ni compras.',
      segments: [
        for (final card in cards)
          switch (card) {
            VentasComprasCard.ventas => TabSegment(
              id: 'ventas',
              label: 'Ventas',
              body: (_) => const SalesListBody(),
            ),
            VentasComprasCard.compras => TabSegment(
              id: 'compras',
              label: 'Compras',
              body: (_) => const PurchasesListBody(),
            ),
          },
      ],
    );
  }
}
