import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/module_permission_provider.dart';
import '../pages/categories_page.dart';
import '../pages/materials_page.dart';
import '../pages/products_page.dart';
import '../widgets/screen_header.dart';
import 'module_tab_page.dart';
import 'nav_resolver.dart';
import '../widgets/profile_button.dart';
import '../widgets/module_gate.dart';
import '../../models/access_control.dart';

class InventarioTabPage extends ConsumerWidget {
  const InventarioTabPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modules = ref.watch(readableModulesProvider).valueOrNull ?? const [];
    final cards = resolveInventarioCards(modules);
    return ModuleTabPage(
      group: NavGroupId.inventario,
      title: navTabLabel(NavGroupId.inventario, modules),
      emptyIcon: Icons.inventory_2_rounded,
      emptyText: 'Esta cuenta no tiene acceso a ningún módulo de inventario.',
      segments: [for (final card in cards) _segmentFor(card)],
    );
  }
}

TabSegment _segmentFor(InventarioCard card) {
  switch (card) {
    case InventarioCard.productos:
      return TabSegment(
        id: 'productos',
        label: 'Productos',
        body: (_) => const ProductsPage(),
      );
    case InventarioCard.categorias:
      return TabSegment(
        id: 'categorias',
        label: 'Categorías',
        body: (_) => const CategoriesPage(),
      );
    case InventarioCard.materiales:
      return TabSegment(
        id: 'materiales',
        label: 'Materiales',
        header: (_) => const MaterialsUsageLink(),
        body: (_) => const MaterialsListTab(),
      );
  }
}

class ProductsScreen extends StatelessWidget {
  const ProductsScreen({super.key});

  @override
  Widget build(BuildContext context) => const ModuleGate(
    modules: [AppModule.inventario],
    title: 'Productos',
    child: ScreenScaffold(
      title: 'Productos',
      actions: [ProfileButton()],
      body: ProductsPage(),
    ),
  );
}

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) => const ModuleGate(
    modules: [AppModule.inventario],
    title: 'Categorías',
    child: ScreenScaffold(
      title: 'Categorías',
      actions: [ProfileButton()],
      body: CategoriesPage(),
    ),
  );
}
