import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../application/date_range_filter.dart';
import '../../application/event_provider.dart';
import '../../application/location_provider.dart';
import '../../application/location_options.dart';
import '../../application/record_search.dart';
import '../../application/status_filter.dart';
import '../../models/event_model.dart';
import '../../models/location_model.dart';
import '../dialogs/event_dialog.dart';
import '../dialogs/location_dialog.dart';
import '../widgets/screen_header.dart';
import '../../application/today_provider.dart';
import '../../theme/app_theme.dart';
import '../navigation/module_tab_page.dart' show SubPageLink;
import '../widgets/status_badge.dart';
import '../../config/date_formatters.dart';
import '../widgets/app_controls.dart';
import '../widgets/flat_list.dart';
import '../widgets/app_group.dart';
import '../widgets/app_sheet.dart';
import '../widgets/record_detail.dart';
import '../widgets/record_list.dart';
import '../widgets/transaction_rows.dart' show listDateText;
import '../widgets/profile_button.dart';
import '../widgets/filter_panel.dart';
import '../widgets/empty_state.dart';
import '../widgets/sync_refresh.dart';
import '../widgets/module_gate.dart';
import '../../application/module_permission_provider.dart';
import '../../models/access_control.dart';

class EventsPage extends ConsumerWidget {
  const EventsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(accessControlProvider);
    final events = access.canRead(AppModule.eventos);
    final locations = access.canRead(AppModule.ubicaciones);
    if (!events && !locations) {
      return const ModuleDeniedScreen(title: 'Eventos');
    }
    return ScreenScaffold(
      title: events ? 'Eventos' : 'Ubicaciones',
      actions: const [ProfileButton()],
      bottom: events && locations ? const LocationsLink() : null,
      body: events ? const EventsListBody() : const LocationsListBody(),
    );
  }
}

class LocationsPage extends StatelessWidget {
  const LocationsPage({super.key});

  @override
  Widget build(BuildContext context) => const ModuleGate(
    modules: [AppModule.ubicaciones],
    title: 'Ubicaciones',
    child: ScreenScaffold(
      title: 'Ubicaciones',
      actions: [ProfileButton()],
      body: LocationsListBody(),
    ),
  );
}

class LocationsLink extends StatelessWidget {
  const LocationsLink({super.key});

  @override
  Widget build(BuildContext context) => SubPageLink(
    icon: Icons.place_rounded,
    label: 'Ubicaciones',
    onTap: () => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const LocationsPage()),
    ),
  );
}

class EventsListBody extends ConsumerWidget {
  const EventsListBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(accessControlProvider);
    final state = ref.watch(eventProvider);
    final locations = ref.watch(locationProvider).locations;
    final status = ref.watch(eventStatusFilterProvider);
    final dates = ref.watch(eventDateFilterProvider);
    final country = ref.watch(eventCountryFilterProvider);
    final city = ref.watch(eventCityFilterProvider);
    final query = ref.watch(eventListQueryProvider);
    final today = ref.watch(todayProvider);
    final locationById = {for (final l in locations) l.id: l};
    final visible = ref
        .watch(eventSearchIndexProvider)
        .search(query)
        .where(
          (e) =>
              status.matches(e.isActive) &&
              dates.overlaps(e.startDate, e.endDate) &&
              locationMatches(
                locationById[e.locationId],
                country: country,
                city: city,
              ),
        )
        .toList();
    final countries = countryOptions(locations);
    final cities = cityOptions(locations, country: country);

    final fields = <FilterField>[
      FilterDropdown<String?>(
        label: 'País',
        options: [
          const FilterOption<String?>(null, 'Todos los países'),
          for (final c in countries) FilterOption<String?>(c, c),
        ],
        current: country,
        defaultValue: null,
        onApply: (value) {
          ref.read(eventCountryFilterProvider.notifier).state = value;
          if (city != null &&
              !cityOptions(locations, country: value).contains(city)) {
            ref.read(eventCityFilterProvider.notifier).state = null;
          }
        },
      ),
      FilterDropdown<String?>(
        label: 'Ciudad',
        options: [
          const FilterOption<String?>(null, 'Todas las ciudades'),
          for (final c in cities) FilterOption<String?>(c, c),
        ],
        current: city,
        defaultValue: null,
        onApply: (value) =>
            ref.read(eventCityFilterProvider.notifier).state = value,
      ),
      FilterDropdown<StatusFilter>(
        label: 'Estado',
        options: [
          for (final s in StatusFilter.values)
            FilterOption(s, statusFilterLabel(s)),
        ],
        current: status,
        defaultValue: StatusFilter.all,
        onApply: (value) =>
            ref.read(eventStatusFilterProvider.notifier).state = value,
      ),
      FilterDates(
        current: dates,
        onApply: (value) =>
            ref.read(eventDateFilterProvider.notifier).state = value,
      ),
    ];

    return AppListBody(
      floatingActionButton: access.canCreate(AppModule.eventos)
          ? FlatFab(
              heroTag: 'events_tab_fab',
              onPressed: () => _showDialog(context, null),
            )
          : null,
      filter: FilterArea(
            search: AppSearchBar(
              initialText: query,
              hintText: 'Buscar evento',
              onChanged: (value) =>
                  ref.read(eventListQueryProvider.notifier).state = value,
            ),
            fields: fields,
          ),
      child: state.isLoading
                  ? const RefreshFill(child: CircularProgressIndicator())
                  : state.events.isEmpty
                  ? RefreshFill(
                      child: AppEmptyState.list(
                        plural: 'eventos',
                        icon: Icons.event_rounded,
                        actionLabel: access.canCreate(AppModule.eventos)
                            ? 'Nuevo evento'
                            : null,
                        onAction: access.canCreate(AppModule.eventos)
                            ? () => _showDialog(context, null)
                            : null,
                      ),
                    )
                  : visible.isEmpty
                  ? const RefreshFill(
                      center: false,
                      child: AppEmptyState.noMatch(),
                    )
                  : CustomScrollView(
                      slivers: [
                        for (final section in eventSections(visible, today))
                          if (section.events.isNotEmpty)
                            StickySection(
                              label: section.label,
                              itemCount: section.events.length,
                              itemBuilder: (context, index) {
                                final event = section.events[index];
                                return _EventRow(
                                  event: event,
                                  location: locationById[event.locationId],
                                  onEdit: access.canUpdate(AppModule.eventos)
                                      ? () => _showDialog(context, event)
                                      : null,
                                );
                              },
                            ),
                        SliverToBoxAdapter(
                          child: SizedBox(
                            height:
                                AppFlat.listWithFab.bottom +
                                MediaQuery.paddingOf(context).bottom,
                          ),
                        ),
                      ],
                    ),
    );
  }

  void _showDialog(BuildContext context, EventModel? event) {
    showFormSheet<void>(context, builder: (_) => EventDialog(event: event));
  }
}

class LocationsListBody extends ConsumerWidget {
  const LocationsListBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(accessControlProvider);
    final state = ref.watch(locationProvider);
    final status = ref.watch(locationStatusFilterProvider);
    final country = ref.watch(locationCountryFilterProvider);
    final city = ref.watch(locationCityFilterProvider);
    final query = ref.watch(locationListQueryProvider);
    final visible = ref
        .watch(locationSearchIndexProvider)
        .search(query)
        .where(
          (l) =>
              status.matches(l.isActive) &&
              locationMatches(l, country: country, city: city),
        )
        .toList();
    final countries = countryOptions(state.locations);
    final cities = cityOptions(state.locations, country: country);

    return AppListBody(
      floatingActionButton: access.canCreate(AppModule.ubicaciones)
          ? FlatFab(
              heroTag: 'locations_tab_fab',
              onPressed: () => _showDialog(context, null),
            )
          : null,
      filter: FilterArea(
            search: AppSearchBar(
              initialText: query,
              hintText: 'Buscar ubicación',
              onChanged: (value) =>
                  ref.read(locationListQueryProvider.notifier).state = value,
            ),
            fields: [
              FilterDropdown<String?>(
                label: 'País',
                options: [
                  const FilterOption<String?>(null, 'Todos los países'),
                  for (final c in countries) FilterOption<String?>(c, c),
                ],
                current: country,
                defaultValue: null,
                onApply: (value) {
                  ref.read(locationCountryFilterProvider.notifier).state =
                      value;
                  if (city != null &&
                      !cityOptions(state.locations, country: value)
                          .contains(city)) {
                    ref.read(locationCityFilterProvider.notifier).state = null;
                  }
                },
              ),
              FilterDropdown<String?>(
                label: 'Ciudad',
                options: [
                  const FilterOption<String?>(null, 'Todas las ciudades'),
                  for (final c in cities) FilterOption<String?>(c, c),
                ],
                current: city,
                defaultValue: null,
                onApply: (value) =>
                    ref.read(locationCityFilterProvider.notifier).state = value,
              ),
              FilterDropdown<StatusFilter>(
                label: 'Estado',
                options: statusFilterOptions(feminine: true),
                current: status,
                defaultValue: StatusFilter.all,
                onApply: (value) =>
                    ref.read(locationStatusFilterProvider.notifier).state =
                        value,
              ),
            ],
          ),
      child: state.isLoading
                  ? const RefreshFill(child: CircularProgressIndicator())
                  : state.locations.isEmpty
                  ? RefreshFill(
                      child: AppEmptyState.list(
                        plural: 'ubicaciones',
                        icon: Icons.place_rounded,
                        actionLabel: access.canCreate(AppModule.ubicaciones)
                            ? 'Nueva ubicación'
                            : null,
                        onAction: access.canCreate(AppModule.ubicaciones)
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
                        final loc = visible[index];
                        return _LocationRow(
                          location: loc,
                          onEdit: access.canUpdate(AppModule.ubicaciones)
                              ? () => _showDialog(context, loc)
                              : null,
                        );
                      },
                    ),
    );
  }

  void _showDialog(BuildContext context, LocationModel? location) {
    showFormSheet<void>(context, builder: (_) => LocationDialog(location: location));
  }
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String eventDatesText(EventModel event) {
  final end = event.endDate;
  if (end == null || _sameDay(end, event.startDate)) {
    return formatDate(event.startDate);
  }
  return '${formatDate(event.startDate)} — ${formatDate(end)}';
}

String _eventDates(EventModel event) => eventDatesText(event);

String eventRowDatesText(EventModel event, {DateTime? now}) {
  final end = event.endDate;
  final start = listDateText(event.startDate, now: now);
  if (end == null || _sameDay(end, event.startDate)) return start;
  return '$start — ${listDateText(end, now: now)}';
}

typedef EventSection = ({String label, List<EventModel> events});

List<EventSection> eventSections(List<EventModel> events, DateTime today) {
  final day = DateTime(today.year, today.month, today.day);
  bool upcoming(EventModel e) {
    final last = e.endDate ?? e.startDate;
    return !DateTime(last.year, last.month, last.day).isBefore(day);
  }

  final next = events.where(upcoming).toList()
    ..sort((a, b) => a.startDate.compareTo(b.startDate));
  final past = events.where((e) => !upcoming(e)).toList()
    ..sort((a, b) => b.startDate.compareTo(a.startDate));
  return [
    (label: 'Próximos', events: next),
    (label: 'Anteriores', events: past),
  ];
}

class _EventRow extends StatelessWidget {
  final EventModel event;
  final LocationModel? location;
  final VoidCallback? onEdit;

  const _EventRow({
    required this.event,
    required this.location,
    required this.onEdit,
  });

  void _showDetail(BuildContext context) {
    final loc = location;
    final notes = event.notes;
    showAppSheet<void>(
      context,
      builder: (sheetContext) => RecordDetailSheet(
        title: 'Evento',
        subtitle: _eventDates(event),
        onEdit: onEdit,
        actions: [
          if (readAccess(context).canDeactivate(AppModule.eventos))
            activeToggleAction(
              isActive: event.isActive,
              noun: 'evento',
              article: 'el',
              activateMessage:
                  'El evento volverá a estar disponible para nuevos registros.',
              deactivateMessage:
                  'El evento no estará disponible para nuevos registros.',
              setActive: (value) => ProviderScope.containerOf(
                sheetContext,
                listen: false,
              ).read(eventProvider.notifier).setActive(event.id, value),
            ),
        ],
        children: [
          RecordHeadline(
            title: event.name,
            pill: StatusBadge.forState(isActive: event.isActive),
          ),
          AppSection(
            children: [
              AppValueRow(label: 'Fecha', value: _eventDates(event)),
              if (loc != null)
                AppValueRow(
                  label: 'Ubicación',
                  value: locationLabelWithZone(loc),
                ),
              if (notes != null && notes.isNotEmpty)
                AppValueRow(label: 'Notas', value: notes),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = location;
    return RecordRow(
      leading: RecordLeading(name: event.name),
      title: event.name,
      subtitle: [
        eventRowDatesText(event),
        if (loc != null) locationLabel(loc),
      ].join(' · '),
      badge: event.isActive ? null : StatusBadge.forState(isActive: false),
      onTap: () => _showDetail(context),
    );
  }
}

class _LocationRow extends StatelessWidget {
  final LocationModel location;
  final VoidCallback? onEdit;

  const _LocationRow({required this.location, required this.onEdit});

  void _showDetail(BuildContext context) {
    final zone = location.description;
    showAppSheet<void>(
      context,
      builder: (sheetContext) => RecordDetailSheet(
        title: 'Ubicación',
        onEdit: onEdit,
        actions: [
          if (readAccess(context).canDeactivate(AppModule.ubicaciones))
            activeToggleAction(
              isActive: location.isActive,
              noun: 'ubicación',
              article: 'la',
              activateMessage:
                  'La ubicación volverá a estar disponible para nuevos registros.',
              deactivateMessage:
                  'La ubicación no estará disponible para nuevos registros.',
              setActive: (value) => ProviderScope.containerOf(
                sheetContext,
                listen: false,
              ).read(locationProvider.notifier).setActive(location.id, value),
            ),
        ],
        children: [
          RecordHeadline(
            title: locationLabel(location),
            pill: StatusBadge.forState(
              isActive: location.isActive,
              activeLabel: 'Activa',
              inactiveLabel: 'Inactiva',
            ),
          ),
          AppSection(
            children: [
              AppValueRow(label: 'Ciudad', value: location.city),
              AppValueRow(label: 'País', value: location.country),
              if (zone != null && zone.isNotEmpty)
                AppValueRow(label: 'Descripción', value: zone),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final zone = location.description;
    return RecordRow(
      leading: RecordLeading(name: location.city),
      title: locationLabel(location),
      subtitle: zone == null || zone.isEmpty ? location.country : zone,
      badge: location.isActive
          ? null
          : StatusBadge.forState(isActive: false, inactiveLabel: 'Inactiva'),
      onTap: () => _showDetail(context),
    );
  }
}
