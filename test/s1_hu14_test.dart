import 'dart:io';
import 'package:drift/drift.dart' hide Column, isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:excel/excel.dart' as xl;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/application/category_provider.dart';
import 'package:offline_first_bi/application/client_provider.dart';
import 'package:offline_first_bi/application/database_provider.dart';
import 'package:offline_first_bi/application/event_provider.dart';
import 'package:offline_first_bi/application/location_provider.dart';
import 'package:offline_first_bi/application/module_permission_provider.dart';
import 'package:offline_first_bi/application/product_provider.dart';
import 'package:offline_first_bi/application/purchase_provider.dart';
import 'package:offline_first_bi/application/report_provider.dart';
import 'package:offline_first_bi/application/report_service.dart';
import 'package:offline_first_bi/application/sale_provider.dart';
import 'package:offline_first_bi/application/supplier_provider.dart';
import 'package:offline_first_bi/config/app_clock.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/models/report_filters.dart';
import 'package:offline_first_bi/models/sale_model.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';
import 'helpers/pdf_text.dart';
import 'package:offline_first_bi/models/product_model.dart';
import 'package:offline_first_bi/models/sale_item_model.dart';
import 'package:offline_first_bi/data/repositories/report_export_repository.dart';
import 'package:offline_first_bi/data/services/export_storage.dart';
import 'package:offline_first_bi/data/repositories/product_repository.dart';
import 'package:offline_first_bi/models/report_models.dart';
import 'package:offline_first_bi/presentation/pages/report_detail_page.dart';
import 'package:offline_first_bi/presentation/pages/reports_page.dart';
import 'helpers/user_management_helpers.dart';

class _FakePathProviderReports extends PathProviderPlatform {
  _FakePathProviderReports(this.tempPath);
  final String tempPath;
  @override
  Future<String?> getTemporaryPath() async => tempPath;
}

class _FakeShareReports extends SharePlatform {
  final List<List<XFile>> calls = [];
  @override
  Future<ShareResult> shareXFiles(
    List<XFile> files, {
    String? subject,
    String? text,
    Rect? sharePositionOrigin,
    List<String>? fileNameOverrides,
  }) async {
    calls.add(files);
    return const ShareResult('ok', ShareResultStatus.success);
  }
}

SaleModel _saleReports({
  required int id,
  int? clientId,
  int? locationId,
  int? eventId,
  required DateTime date,
  double totalAmount = 100,
  double discount = 0,
  double? finalAmount,
}) {
  return SaleModel(
    id: id,
    clientId: clientId,
    locationId: locationId,
    eventId: eventId,
    totalAmount: totalAmount,
    discount: discount,
    finalAmount: finalAmount ?? (totalAmount - discount),
    date: date,
    createdAt: date,
  );
}

SaleModel _saleReportService({
  required int id,
  int? clientId,
  int? locationId,
  int? eventId,
  required DateTime date,
  double totalAmount = 100,
  double discount = 0,
  double? finalAmount,
}) {
  return SaleModel(
    id: id,
    clientId: clientId,
    locationId: locationId,
    eventId: eventId,
    totalAmount: totalAmount,
    discount: discount,
    finalAmount: finalAmount ?? (totalAmount - discount),
    date: date,
    createdAt: date,
  );
}

SaleItemModel _item({
  required int saleId,
  required int productId,
  int quantity = 1,
  String priceType = 'A',
}) {
  return SaleItemModel(
    id: saleId * 10 + productId,
    saleId: saleId,
    productId: productId,
    productName: 'Producto $productId',
    quantity: quantity,
    unitPrice: 10,
    priceType: priceType,
    subtotal: 10.0 * quantity,
  );
}

ProductModel _product({required int id, int categoryId = 1}) {
  return ProductModel(
    id: id,
    categoryId: categoryId,
    name: 'Producto $id',
    priceA: 10,
    priceB: 10,
    stock: 100,
    isActive: true,
    createdAt: DateTime(2024, 1, 1),
  );
}

class _FakePathProviderExportStorage extends PathProviderPlatform {
  _FakePathProviderExportStorage(this.tempPath);
  final String tempPath;

  @override
  Future<String?> getTemporaryPath() async => tempPath;
}

class _FakeShareExportStorage extends SharePlatform {
  final List<List<XFile>> calls = [];

  @override
  Future<ShareResult> shareXFiles(
    List<XFile> files, {
    String? subject,
    String? text,
    Rect? sharePositionOrigin,
    List<String>? fileNameOverrides,
  }) async {
    calls.add(files);
    return const ShareResult('ok', ShareResultStatus.success);
  }
}

class _FakeStorage implements ExportStorage {
  _FakeStorage(this.permission);

  StoragePermission permission;
  final Map<String, List<int>> files = {};
  int permissionChecks = 0;

  @override
  Future<StoragePermission> ensurePermission() async {
    permissionChecks++;
    return permission;
  }

  @override
  Future<bool> exists(String fileName) async => files.containsKey(fileName);

  @override
  Future<String> save({
    required String sourcePath,
    required String fileName,
    required String mimeType,
  }) async {
    files[fileName] = await File(sourcePath).readAsBytes();
    return fileName;
  }

  @override
  Future<FolderOpenStep?> openFolder() async => FolderOpenStep.directory;
}

void main() {
  group('S1-HU14-01', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    late AppDatabase db;
    late ProviderContainer container;
    late Directory tempDir;
    late _FakeShareReports fakeShare;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      tempDir = Directory.systemTemp.createTempSync('reports_');
      PathProviderPlatform.instance = _FakePathProviderReports(tempDir.path);
      fakeShare = _FakeShareReports();
      SharePlatform.instance = fakeShare;

      await db
          .into(db.products)
          .insert(
            ProductsCompanion.insert(
              categoryId: 1,
              name: 'Tote bag negra',
              priceA: 100,
              priceB: 100,
              stock: const Value(100),
            ),
          );
      container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          readableModulesProvider.overrideWith(
            (ref) async => ['ventas', 'compras'],
          ),
        ],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    final service = ReportService();

    test('a canceled sale is left out of reports (it is no longer income)', () {
      final active = _saleReports(id: 1, date: DateTime(2024, 1, 5));
      final canceled = SaleModel(
        id: 2,
        totalAmount: 100,
        discount: 0,
        finalAmount: 100,
        date: DateTime(2024, 1, 6),
        createdAt: DateTime(2024, 1, 6),
        isCanceled: true,
        canceledAt: DateTime(2024, 1, 7),
      );

      final result = service.filterSales(
        sales: [active, canceled],
        products: const [],
        saleItemsMap: const {},
        filters: const ReportFilters(),
      );

      expect(result.map((s) => s.id), [1]);
    });
  });

  group('S1-HU14-02', () {
    final service = ReportService();

    group('filterSales', () {
      final s1 = _saleReportService(
        id: 1,
        clientId: 1,
        locationId: 10,
        eventId: 100,
        date: DateTime(2024, 1, 5),
      );
      final s2 = _saleReportService(
        id: 2,
        clientId: 2,
        locationId: 20,
        eventId: 200,
        date: DateTime(2024, 2, 10),
      );
      final s3 = _saleReportService(
        id: 3,
        clientId: 1,
        locationId: 10,
        eventId: 100,
        date: DateTime(2024, 3, 15),
      );
      final sales = [s1, s2, s3];

      final products = [
        _product(id: 1, categoryId: 1),
        _product(id: 2, categoryId: 2),
      ];

      final saleItemsMap = {
        1: [_item(saleId: 1, productId: 1)],
        2: [_item(saleId: 2, productId: 2)],
        3: [_item(saleId: 3, productId: 1), _item(saleId: 3, productId: 2)],
      };

      List<SaleModel> filter(ReportFilters filters) => service.filterSales(
        sales: sales,
        products: products,
        saleItemsMap: saleItemsMap,
        filters: filters,
      );

      group('all four filters combined', () {
        test('date + product + event + location (non-empty result)', () {
          final result = filter(
            ReportFilters(
              startDate: DateTime(2024, 1, 1),
              endDate: DateTime(2024, 1, 31),
              productId: 1,
              eventId: 100,
              locationId: 10,
            ),
          );
          expect(result, [s1]);
        });

        test('date + product + event + location (zero matching records)', () {
          final result = filter(
            ReportFilters(
              startDate: DateTime(2024, 1, 1),
              endDate: DateTime(2024, 12, 31),
              productId: 1,
              eventId: 200,
              locationId: 20,
            ),
          );
          expect(result, isEmpty);
        });
      });
    });
  });

  group('S1-HU14-03', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    final now = appNow();
    DateTime at(DateTime day, [int hour = 12]) =>
        DateTime(day.year, day.month, day.day, hour);
    final today = at(now);
    final lastMonth = DateTime(now.year, now.month - 1, 15, 12);
    final nextWeek = DateTime(now.year, now.month, now.day + 7, 12);

    late AppDatabase db;
    late ProviderContainer container;
    late Directory tempDir;
    late _FakeShareReports fakeShare;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      tempDir = Directory.systemTemp.createTempSync('reports_');
      PathProviderPlatform.instance = _FakePathProviderReports(tempDir.path);
      fakeShare = _FakeShareReports();
      SharePlatform.instance = fakeShare;

      await db
          .into(db.products)
          .insert(
            ProductsCompanion.insert(
              categoryId: 1,
              name: 'Tote bag negra',
              priceA: 100,
              priceB: 100,
              stock: const Value(100),
            ),
          );
      container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          readableModulesProvider.overrideWith(
            (ref) async => ['ventas', 'compras'],
          ),
        ],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    Future<void> refresh() async {
      await container.read(saleProvider.notifier).load();
      await container.read(purchaseProvider.notifier).load();
      await container.read(eventProvider.notifier).load();
      await container.read(productProvider.notifier).load();
      await container.read(categoryProvider.notifier).load();
      await container.read(clientProvider.notifier).load();
      await container.read(locationProvider.notifier).load();
      await container.read(supplierProvider.notifier).load();
      container.listen(saleItemsMapProvider, (_, _) {});
      container.invalidate(saleItemsMapProvider);
      await container.read(saleItemsMapProvider.future);
      container.invalidate(purchaseItemsMapProvider);
      container.listen(purchaseItemsMapProvider, (_, _) {});
      await container.read(purchaseItemsMapProvider.future);
    }

    Future<String?> sell(DateTime date, {double amount = 100, int? eventId}) =>
        container
            .read(saleProvider.notifier)
            .createSale(
              clientId: null,
              locationId: null,
              eventId: eventId,
              totalAmount: amount,
              discount: 0,
              finalAmount: amount,
              date: date,
              items: [
                {
                  'productId': 1,
                  'quantity': 1,
                  'unitPrice': amount,
                  'priceType': 'A',
                },
              ],
            );

    Future<String?> spend(DateTime date, {double amount = 40, int? eventId}) =>
        container
            .read(purchaseProvider.notifier)
            .createPurchase(
              supplierId: null,
              locationId: null,
              eventId: eventId,
              isMaterial: false,
              description: 'Participación en feria',
              totalAmount: amount,
              date: date,
              items: const [],
            );

    ReportFilters range(DateTime from, [DateTime? to]) => ReportFilters(
      startDate: DateTime(from.year, from.month, from.day),
      endDate: to == null ? null : DateTime(to.year, to.month, to.day),
    );

    final lastMonthStart = DateTime(now.year, now.month - 1, 1);
    final lastMonthEnd = DateTime(now.year, now.month, 0);
    final thisMonthStart = DateTime(now.year, now.month, 1);

    test(
      'PDF and Excel totals equal the on-screen figures for the same filters',
      () async {
        await sell(today, amount: 100);
        await sell(lastMonth, amount: 250);
        await sell(nextWeek, amount: 999);
        await spend(today, amount: 40);
        await spend(lastMonth, amount: 60);
        await spend(nextWeek, amount: 777);
        await refresh();

        Future<void> check(
          ReportFilters f,
          double wantIncome,
          double wantExpense,
        ) async {
          final saleRows = container.read(saleReportRowsProvider(f));
          final summary = container
              .read(reportServiceProvider)
              .summarizeSaleRows(container.read(saleReportRowsProvider(f)));
          final purchases = container.read(filteredPurchasesProvider(f));
          final purchaseRows = container.read(
            purchaseReportRowsProvider(purchases),
          );
          final pSummary = container.read(purchasesSummaryProvider(purchases));
          expect(summary.totalAmount, wantIncome);
          expect(pSummary.totalAmount, wantExpense);

          final repo = container.read(reportExportRepositoryProvider);
          fakeShare.calls.clear();

          await repo.exportSalesExcel(title: 'Ventas', rows: saleRows);
          var bytes = await File(
            fakeShare.calls.last.single.path,
          ).readAsBytes();
          var sheet = xl.Excel.decodeBytes(bytes).tables['Reporte']!;
          num total(xl.CellValue? v) => switch (v) {
            xl.IntCellValue i => i.value,
            xl.DoubleCellValue d => d.value,
            _ => 0,
          };
          expect(
            sheet.rows.skip(1).fold<num>(0, (s, r) => s + total(r[6]?.value)),
            wantIncome,
          );
          expect(sheet.rows.length - 1, summary.count);

          await repo.exportSalesPdf(
            title: 'Ventas',
            rows: saleRows,
            summary: summary,
          );
          var pdf = PdfText.extract(
            await File(fakeShare.calls.last.single.path).readAsBytes(),
          );
          expect(
            pdf.text,
            contains('Ingresos totales: Bs. ${wantIncome.toStringAsFixed(2)}'),
          );
          expect(pdf.text, contains('Total ventas: ${summary.count}'));

          await repo.exportPurchasesExcel(title: 'Compras', rows: purchaseRows);
          bytes = await File(fakeShare.calls.last.single.path).readAsBytes();
          sheet = xl.Excel.decodeBytes(bytes).tables['Reporte']!;
          expect(
            sheet.rows.skip(1).fold<num>(0, (s, r) => s + total(r[6]?.value)),
            wantExpense,
          );
          await repo.exportPurchasesPdf(
            title: 'Compras',
            rows: purchaseRows,
            summary: pSummary,
          );
          pdf = PdfText.extract(
            await File(fakeShare.calls.last.single.path).readAsBytes(),
          );
          expect(
            pdf.text,
            contains('Gasto total: Bs. ${wantExpense.toStringAsFixed(2)}'),
          );
        }

        await check(const ReportFilters(), 350, 100);
        await check(range(lastMonthStart, lastMonthEnd), 250, 60);
        await check(range(thisMonthStart, today), 100, 40);
        await check(range(today), 100, 40);
      },
    );
  });

  group('S1-HU14-03', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    late Directory tempDir;
    late _FakeShareExportStorage fakeShare;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('export_storage_test_');
      PathProviderPlatform.instance = _FakePathProviderExportStorage(
        tempDir.path,
      );
      fakeShare = _FakeShareExportStorage();
      SharePlatform.instance = fakeShare;
    });

    tearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    group('export saving', () {
      test('permission granted saves the file with its content', () async {
        final storage = _FakeStorage(StoragePermission.granted);
        final repo = ReportExportRepository(storage: storage);

        final outcome = await repo.exportSalesExcel(title: 'Ventas', rows: []);

        expect(outcome, isA<ExportSaved>());
        final saved = outcome as ExportSaved;
        expect(storage.files.keys, [saved.fileName]);
        expect(saved.fileName, endsWith('.xlsx'));
        expect(storage.files[saved.fileName], isNotEmpty);
        expect(saved.folder, exportFolderDisplay);
        expect(fakeShare.calls, isEmpty);
      });
    });
  });

  group('S1-HU14-04', () {
    late AppDatabase db;

    setUp(() async {
      db = newTestDatabase();
      await addStandardUsers(db);
      await ProductRepository(
        db,
      ).save(name: 'Pines grandes', priceA: 25, priceB: 20, stock: 3);
    });

    tearDown(() => db.close());

    Future<void> openReport(
      WidgetTester tester, {
      required List<SaleReportRow> rows,
      required ReportFilters filters,
    }) async {
      await pumpUserApp(tester, db);
      await loginAs(tester, adminName, adminPassword);
      Navigator.of(tester.element(find.byType(Navigator).first)).push(
        MaterialPageRoute(
          builder: (_) => ReportDetailPage(
            title: 'Reporte de Ventas',
            type: ReportType.sales,
            saleRows: rows,
            purchases: const [],
            filters: filters,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    ElevatedButton button(WidgetTester tester, Key key) =>
        tester.widget<ElevatedButton>(
          find.descendant(
            of: find.byKey(key),
            matching: find.byType(ElevatedButton),
          ),
        );

    testWidgets('both buttons are disabled without results', (tester) async {
      await openReport(tester, rows: const [], filters: const ReportFilters());
      expect(button(tester, exportPdfKey).onPressed, isNull);
      expect(button(tester, exportExcelKey).onPressed, isNull);
    });

    testWidgets(
      'the Reportes page keeps export disabled when nothing matches',
      (tester) async {
        await pumpUserApp(tester, db);
        await loginAs(tester, adminName, adminPassword);
        Navigator.of(
          tester.element(find.byType(Navigator).first),
        ).push(MaterialPageRoute(builder: (_) => const ReportsPage()));
        await tester.pumpAndSettle();
        final export = tester.widget<ElevatedButton>(
          find.byKey(const ValueKey('report-export')),
        );
        expect(export.onPressed, isNull);
      },
    );
  });
}
