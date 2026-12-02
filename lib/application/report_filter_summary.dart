import '../config/date_formatters.dart';
import '../models/category_model.dart';
import '../models/client_model.dart';
import '../models/event_model.dart';
import '../models/location_model.dart';
import '../models/product_model.dart';
import '../models/purchase_kind.dart';
import '../models/report_filters.dart';
import '../models/supplier_model.dart';
import 'event_options.dart';
import 'location_options.dart';

const String reportPeriodLabel = 'Período';
const String reportFiltersLabel = 'Filtros';
const String reportNoFiltersText = 'Sin otros filtros aplicados';
const String reportWholeHistoryText = 'Todo el historial hasta hoy';
const String reportMissingRecordText = 'Registro no disponible';

typedef ReportFilterLine = ({String label, String value});

class ReportFilterSummary {
  final String period;
  final List<ReportFilterLine> filters;

  const ReportFilterSummary({required this.period, required this.filters});

  bool get hasFilters => filters.isNotEmpty;

  List<ReportFilterLine> get lines => [
    (label: reportPeriodLabel, value: period),
    if (filters.isEmpty)
      (label: reportFiltersLabel, value: reportNoFiltersText)
    else
      ...filters,
  ];
}

String reportPeriodText(ReportFilters filters) {
  final start = filters.startDate;
  final end = filters.endDate ?? start;
  final String dates;
  if (start == null && end == null) {
    dates = reportWholeHistoryText;
  } else if (start == null) {
    dates = 'Hasta ${formatDate(end!)}';
  } else if (end == null || _sameDay(start, end)) {
    dates = formatDate(start);
  } else {
    dates = '${formatDate(start)} – ${formatDate(end)}';
  }
  final preset = filters.datePreset;
  return preset == null || start == null ? dates : '${preset.label} ($dates)';
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

ReportFilterSummary describeReportFilters(
  ReportFilters filters, {
  required bool sales,
  Iterable<CategoryModel> categories = const [],
  Iterable<ProductModel> products = const [],
  Iterable<ClientModel> clients = const [],
  Iterable<SupplierModel> suppliers = const [],
  Iterable<EventModel> events = const [],
  Iterable<LocationModel> locations = const [],
}) {
  String nameOf<T>(Iterable<T> items, int id, int Function(T) idOf,
      String Function(T) label) {
    for (final item in items) {
      if (idOf(item) == id) return label(item);
    }
    return reportMissingRecordText;
  }

  final lines = <ReportFilterLine>[];
  void add(String label, String? value) {
    if (value != null) lines.add((label: label, value: value));
  }

  final categoryId = filters.categoryId;
  final productId = filters.productId;
  final clientId = filters.clientId;
  final supplierId = filters.supplierId;
  final eventId = filters.eventId;
  final locationId = filters.locationId;

  if (sales) {
    add(
      'Categoría',
      categoryId == null
          ? null
          : nameOf(categories, categoryId, (c) => c.id, (c) => c.name),
    );
    add(
      'Tipo de precio',
      filters.priceType == null ? null : 'Precio ${filters.priceType}',
    );
  }
  add('País', filters.country);
  add('Ciudad', filters.city);
  if (!sales && filters.purchaseKind != PurchaseKind.all) {
    add('Tipo de operación', filters.purchaseKind.label);
  }
  if (sales) {
    add(
      'Cliente',
      clientId == null
          ? null
          : nameOf(clients, clientId, (c) => c.id, (c) => c.name),
    );
    add(
      'Producto',
      productId == null
          ? null
          : nameOf(products, productId, (p) => p.id, (p) => p.name),
    );
  } else {
    add(
      'Proveedor',
      supplierId == null
          ? null
          : nameOf(suppliers, supplierId, (s) => s.id, (s) => s.name),
    );
  }
  add(
    'Evento',
    eventId == null ? null : nameOf(events, eventId, (e) => e.id, eventLabel),
  );
  add(
    'Ubicación',
    locationId == null
        ? null
        : nameOf(locations, locationId, (l) => l.id, locationLabelWithZone),
  );

  return ReportFilterSummary(period: reportPeriodText(filters), filters: lines);
}
