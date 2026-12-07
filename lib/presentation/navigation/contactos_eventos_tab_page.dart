import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/module_permission_provider.dart';
import '../pages/clients_page.dart';
import '../pages/events_page.dart';
import '../pages/suppliers_page.dart';
import 'module_tab_page.dart';
import 'nav_resolver.dart';

class ContactosEventosTabPage extends ConsumerWidget {
  const ContactosEventosTabPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modules = ref.watch(readableModulesProvider).valueOrNull ?? const [];
    final cards = resolveContactosCards(modules);
    final events = modules.contains('eventos');
    final locations = modules.contains('ubicaciones');
    return ModuleTabPage(
      group: NavGroupId.contactos,
      title: navTabLabel(NavGroupId.contactos, modules),
      emptyIcon: Icons.people_rounded,
      emptyText:
          'Esta cuenta no tiene acceso a clientes, proveedores ni eventos.',
      segments: [
        for (final card in cards)
          switch (card) {
            ContactosCard.clientes => TabSegment(
              id: 'clientes',
              label: 'Clientes',
              body: (_) => const ClientsListBody(),
            ),
            ContactosCard.proveedores => TabSegment(
              id: 'proveedores',
              label: 'Proveedores',
              body: (_) => const SuppliersListBody(),
            ),
            ContactosCard.eventos => TabSegment(
              id: 'eventos',
              label: eventosUbicacionesLabel(modules),
              header: events && locations
                  ? (_) => const LocationsLink()
                  : null,
              body: (_) =>
                  events ? const EventsListBody() : const LocationsListBody(),
            ),
          },
      ],
    );
  }
}
