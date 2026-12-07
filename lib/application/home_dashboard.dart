import '../config/date_formatters.dart';
import '../config/rounding.dart';
import '../models/bi_models.dart';
import '../models/purchase_model.dart';
import '../models/sale_model.dart';
import 'date_range_filter.dart';

class HomeAccess {
  final bool sales;
  final bool purchases;
  final bool inventory;
  final bool materials;
  final bool clients;
  final bool suppliers;
  final bool events;
  final bool reports;
  final bool businessIntelligence;

  const HomeAccess({
    this.sales = false,
    this.purchases = false,
    this.inventory = false,
    this.materials = false,
    this.clients = false,
    this.suppliers = false,
    this.events = false,
    this.reports = false,
    this.businessIntelligence = false,
  });

  factory HomeAccess.from(List<String> readableModules) => HomeAccess(
    sales: readableModules.contains('ventas'),
    purchases: readableModules.contains('compras'),
    inventory: readableModules.contains('inventario'),
    materials: readableModules.contains('materiales'),
    clients: readableModules.contains('clientes'),
    suppliers: readableModules.contains('proveedores'),
    events: readableModules.contains('eventos'),
    reports: readableModules.contains('reportes'),
    businessIntelligence: readableModules.contains('business_intelligence'),
  );

  bool get salesFigures => sales && reports;

  bool get purchaseFigures => purchases && reports;

  bool get profit => salesFigures && purchaseFigures;

  bool get needsReport => salesFigures || purchaseFigures;

  bool get salesBreakdown => salesFigures && inventory;

  bool get drillDown => salesBreakdown && businessIntelligence;

  bool get recentSales => sales && clients;

  bool get recentPurchases => purchases && suppliers;

  bool get recentActivity => recentSales || recentPurchases;

  bool get overview => !needsReport && (inventory || materials || events);

  bool get usesPeriod => needsReport;

  bool get showsAnything =>
      needsReport || recentActivity || overview || shortcuts.isNotEmpty;

  List<HomeShortcut> get shortcuts => [
    if (inventory) HomeShortcut.products,
    if (sales) HomeShortcut.sales,
    if (reports) HomeShortcut.reports,
    if (businessIntelligence) HomeShortcut.businessIntelligence,
  ];
}

class HomeOverview {
  final int? activeProducts;
  final int? lowStockProducts;
  final int? activeMaterials;
  final int? upcomingEvents;

  const HomeOverview({
    this.activeProducts,
    this.lowStockProducts,
    this.activeMaterials,
    this.upcomingEvents,
  });

  bool get isEmpty =>
      activeProducts == null &&
      lowStockProducts == null &&
      activeMaterials == null &&
      upcomingEvents == null;
}

enum HomeShortcut {
  products('Productos'),
  sales('Ventas'),
  reports('Reportes'),
  businessIntelligence('BI');

  final String label;
  const HomeShortcut(this.label);
}

enum HomePeriod {
  today('Hoy', 'de hoy', 'hoy'),
  week('Esta semana', 'de la semana', 'esta semana'),
  month('Este mes', 'del mes', 'este mes'),
  year('Este año', 'del año', 'este año');

  final String label;
  final String ofLabel;
  final String duringLabel;
  const HomePeriod(this.label, this.ofLabel, this.duringLabel);

  DateTime start(DateTime today) =>
      DatePreset.values.byName(name).start(today);

  ({DateTime start, DateTime end}) previous(DateTime today) =>
      DatePreset.values.byName(name).previous(today);

  String get previousDuringLabel => switch (this) {
    HomePeriod.today => 'ayer',
    HomePeriod.week => 'la semana anterior',
    HomePeriod.month => 'el mes anterior',
    HomePeriod.year => 'el año anterior',
  };

  String get comparisonLabel => switch (this) {
    HomePeriod.today => 'Hoy frente a ayer',
    HomePeriod.week => 'Esta semana frente a la anterior',
    HomePeriod.month => 'Este mes frente al anterior',
    HomePeriod.year => 'Este año frente al anterior',
  };
}

String marginText(double sales, double profit) {
  if (sales <= 0) return '—';
  final pct = profit / sales * 100;
  if (pct.isNaN || pct.isInfinite) return '—';
  return '${fixed2(pct)}%';
}

enum HomeBucket { hour, day, month }

class HomeProfitPoint {
  final DateTime start;
  final double sales;
  final double expenses;

  const HomeProfitPoint(this.start, this.sales, this.expenses);

  double get profit => round2(sales - expenses);
}

class HomeProfitSeries {
  final HomeBucket bucket;
  final List<HomeProfitPoint> points;

  const HomeProfitSeries(this.bucket, this.points);

  bool get hasMovement => points.any((p) => p.sales != 0 || p.expenses != 0);

  List<int> get axisIndexes {
    final n = points.length;
    const maxLabels = 6;
    if (n <= maxLabels) return [for (var i = 0; i < n; i++) i];
    final step = ((n - 1) / (maxLabels - 1)).ceil();
    return [for (var i = 0; i < n; i += step) i];
  }
}

typedef HomeAmount = ({DateTime date, double amount});

const _weekdays = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
const _months = [
  'ene', 'feb', 'mar', 'abr', 'may', 'jun',
  'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
];

String _hourLabel(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:00';

String homeAxisLabel(HomePeriod period, DateTime start) => switch (period) {
  HomePeriod.today => _hourLabel(start),
  HomePeriod.week => _weekdays[start.weekday - 1],
  HomePeriod.month =>
    '${start.day.toString().padLeft(2, '0')}/${start.month.toString().padLeft(2, '0')}',
  HomePeriod.year => _months[start.month - 1],
};

String homeBucketLabel(HomeBucket bucket, DateTime start) => switch (bucket) {
  HomeBucket.hour => _hourLabel(start),
  HomeBucket.day => '${_weekdays[start.weekday - 1]} ${formatDate(start)}',
  HomeBucket.month =>
    '${start.month.toString().padLeft(2, '0')}/${start.year}',
};

HomeProfitSeries buildProfitSeries({
  required HomePeriod period,
  required List<HomeAmount> sales,
  required List<HomeAmount> expenses,
  required DateTime now,
}) {
  final today = dateOnly(now);
  final from = period.start(today);
  final bucket = switch (period) {
    HomePeriod.today => HomeBucket.hour,
    HomePeriod.year => HomeBucket.month,
    _ => HomeBucket.day,
  };

  DateTime keyOf(DateTime d) => switch (bucket) {
    HomeBucket.hour => DateTime(d.year, d.month, d.day, d.hour),
    HomeBucket.day => DateTime(d.year, d.month, d.day),
    HomeBucket.month => DateTime(d.year, d.month),
  };
  DateTime next(DateTime d) => switch (bucket) {
    HomeBucket.hour => DateTime(d.year, d.month, d.day, d.hour + 1),
    HomeBucket.day => DateTime(d.year, d.month, d.day + 1),
    HomeBucket.month => DateTime(d.year, d.month + 1),
  };

  final last = keyOf(now);
  final salesByKey = <DateTime, double>{};
  final expensesByKey = <DateTime, double>{};
  void add(Map<DateTime, double> into, HomeAmount item) {
    var key = keyOf(item.date);
    if (key.isAfter(last)) key = last;
    into[key] = (into[key] ?? 0) + item.amount;
  }

  for (final s in sales) {
    add(salesByKey, s);
  }
  for (final e in expenses) {
    add(expensesByKey, e);
  }

  final points = <HomeProfitPoint>[];
  for (var cursor = keyOf(from); !cursor.isAfter(last); cursor = next(cursor)) {
    points.add(
      HomeProfitPoint(
        cursor,
        round2(salesByKey[cursor] ?? 0),
        round2(expensesByKey[cursor] ?? 0),
      ),
    );
  }
  return HomeProfitSeries(bucket, points);
}

enum HomeTrend { up, down, flat, none }

const List<String> _monthNames = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
  'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];

String homeVersusLabel(HomePeriod period, DateTime previousStart) =>
    switch (period) {
      HomePeriod.today => 'ayer',
      HomePeriod.week => 'semana anterior',
      HomePeriod.month => _monthNames[previousStart.month - 1],
      HomePeriod.year => '${previousStart.year}',
    };

String _signedMoney(double value) {
  final abs = round2(value.abs());
  final text = abs == abs.roundToDouble()
      ? abs.toStringAsFixed(0)
      : fixed2(abs);
  return '${value < 0 ? '-' : '+'}Bs. $text';
}

class HomeChange {
  final HomeTrend trend;

  final double? pct;

  final double? amount;

  final String? versus;

  const HomeChange._(this.trend, this.pct, {this.amount, this.versus});

  static const HomeChange none = HomeChange._(HomeTrend.none, null);

  factory HomeChange.of(double current, double previous, {String? versus}) {
    if (previous <= 0) {
      if (previous == 0 && current == 0) return none;
      final diff = round2(current - previous);
      final trend = diff > 0
          ? HomeTrend.up
          : diff < 0
          ? HomeTrend.down
          : HomeTrend.flat;
      return HomeChange._(trend, null, amount: diff, versus: versus);
    }
    final pct = BiPeriodComparison.changePct(current, previous);
    if (pct == null || pct.isNaN || pct.isInfinite) return none;
    if (pct > 0) return HomeChange._(HomeTrend.up, pct);
    if (pct < 0) return HomeChange._(HomeTrend.down, pct);
    return HomeChange._(HomeTrend.flat, 0);
  }

  String get label {
    final money = amount;
    if (money != null) {
      final text = money == 0 ? 'Bs. 0' : _signedMoney(money);
      final against = versus;
      return against == null ? text : '$text vs. $against';
    }
    final value = pct;
    if (value == null) return 'Sin datos previos';
    final text = fixed2(value.abs());
    return switch (trend) {
      HomeTrend.up => '+$text%',
      HomeTrend.down => '-$text%',
      _ => '$text%',
    };
  }
}

class HomeActivity {
  final SaleModel? sale;
  final PurchaseModel? purchase;
  final String title;
  final DateTime date;
  final double amount;
  final bool isCanceled;

  HomeActivity.sale({
    required SaleModel this.sale,
    required this.title,
  }) : purchase = null,
       date = sale.date,
       amount = sale.finalAmount,
       isCanceled = sale.isCanceled;

  HomeActivity.purchase({
    required PurchaseModel this.purchase,
    required this.title,
  }) : sale = null,
       date = purchase.date,
       amount = purchase.totalAmount,
       isCanceled = purchase.isCanceled;

  bool get isSale => sale != null;
}

List<HomeActivity> recentActivity({
  required List<SaleModel> sales,
  required List<PurchaseModel> purchases,
  required String Function(SaleModel) clientName,
  required String Function(PurchaseModel) supplierName,
  required DateTime now,
  bool includeSales = true,
  bool includePurchases = true,
  int limit = 5,
}) {
  final items = <HomeActivity>[
    if (includeSales)
      for (final s in sales)
        if (!isFutureDated(s.date, now: now))
          HomeActivity.sale(sale: s, title: clientName(s)),
    if (includePurchases)
      for (final p in purchases)
        if (!isFutureDated(p.date, now: now))
          HomeActivity.purchase(purchase: p, title: supplierName(p)),
  ];
  items.sort((a, b) {
    final byDate = b.date.compareTo(a.date);
    if (byDate != 0) return byDate;
    final aCreated = a.sale?.createdAt ?? a.purchase!.createdAt;
    final bCreated = b.sale?.createdAt ?? b.purchase!.createdAt;
    return bCreated.compareTo(aCreated);
  });
  return items.take(limit).toList();
}
