import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/models/bi_models.dart';
import 'package:offline_first_bi/models/report_filters.dart';
import 'package:offline_first_bi/presentation/pages/business_intelligence_page.dart';
import 'package:offline_first_bi/theme/app_theme.dart';
import 'helpers/bi_harness.dart';
import 'helpers/filter_helpers.dart';

void main() {
  group('S1-HU15-01', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    final h = BiHarness();
    setUp(h.setUp);
    tearDown(h.tearDown);

    DateTime day(int offset, [int hour = 12]) => h.day(offset, hour);
    final refresh = h.refresh;
    final newCategory = h.newCategory;
    final newProduct = h.newProduct;
    final newEvent = h.newEvent;
    final newMaterial = h.newMaterial;
    final sell = h.sell;
    final buyMaterial = h.buyMaterial;

    group('screen', () {
      Future<void> pumpPage(WidgetTester tester, {bool confirm = true}) async {
        tester.view.physicalSize = const Size(900, 8000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: h.container,
            child: MaterialApp(
              theme: lightTheme,
              home: const BusinessIntelligencePage(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (confirm) {
          await tester.ensureVisible(
            find.byKey(const ValueKey('bi-config-confirm')),
          );
          await tester.tap(find.byKey(const ValueKey('bi-config-confirm')));
          await tester.pumpAndSettle();
        }
      }

      testWidgets('shows the indicators with their data', (tester) async {
        final miniaturas = await newCategory('Miniaturas');
        final a = await newProduct('Tote bag negra', categoryId: miniaturas);
        await newProduct('Set de pines pequeños', stock: 0);
        final tela = await newMaterial('Tela negra');
        final feria = await newEvent('Feria de Arte', day(-2), null);
        await sell(day(0), a, 1, 100, eventId: feria);
        await buyMaterial(day(-1), tela, 2, 10);
        await refresh();

        await pumpPage(tester);

        expect(
          find.text('Business Intelligence', skipOffstage: false),
          findsOneWidget,
        );
        expect(find.text('Próximamente'), findsNothing);
        for (final title in [
          'Ventas por producto',
          'Ventas por categoría',
          'Compras por material',
          'Ventas por tipo de precio',
          'Evolución en el tiempo',
          'Ventas por evento',
          'Productos con bajo stock',
        ]) {
          expect(find.text(title), findsOneWidget, reason: title);
        }
        expect(find.text('Bs. 100.00'), findsWidgets);
        expect(find.text('Bs. 20.00'), findsWidgets);
        expect(find.text('Bs. 80.00'), findsOneWidget);
        expect(find.text('Agotado'), findsOneWidget);
        expect(find.text('Feria de Arte (${day(-2).year})'), findsOneWidget);
      });

      testWidgets(
        'the configuration step reuses the Reportes filters and presets',
        (tester) async {
          final p = await newProduct('Tote bag negra');
          await sell(day(0), p, 1, 100);
          await sell(day(-40), p, 1, 500);
          await refresh();
          await pumpPage(tester, confirm: false);

          expect(
            find.byKey(const ValueKey('bi-section-salesByProduct')),
            findsNothing,
          );
          expect(find.byKey(const ValueKey('bi-period')), findsNothing);
          expect(find.text('Bs. 600.00'), findsNothing);

          await openFilterPanel(tester);
          for (final preset in ['Hoy', 'Esta semana', 'Este mes', 'Este año']) {
            expect(find.text(preset), findsOneWidget);
          }
          for (final chip in [
            'Categoría',
            'Producto',
            'Tipo de precio',
            'Tipo de operación',
            'Evento',
            'Ubicación',
            'País',
            'Ciudad',
          ]) {
            expect(find.text(chip), findsOneWidget, reason: chip);
          }
          expect(find.text('Cliente'), findsNothing);
          expect(find.text('Proveedor'), findsNothing);

          await tester.tap(find.text('Hoy'));
          await tester.pumpAndSettle();
          await closeFilterSheet(tester);
          await tester.ensureVisible(
            find.byKey(const ValueKey('bi-config-confirm')),
          );
          await tester.tap(find.byKey(const ValueKey('bi-config-confirm')));
          await tester.pumpAndSettle();
          expect(find.text('Bs. 100.00'), findsWidgets);
          expect(find.text('Bs. 600.00'), findsNothing);
          expect(find.byKey(const ValueKey('bi-period')), findsOneWidget);

          await tester.tap(find.text('Atrás'));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('bi-config-confirm')),
            findsOneWidget,
          );
          await pickPreset(tester, 'Hoy');
          await tester.ensureVisible(
            find.byKey(const ValueKey('bi-config-confirm')),
          );
          await tester.tap(find.byKey(const ValueKey('bi-config-confirm')));
          await tester.pumpAndSettle();
          expect(find.text('Bs. 600.00'), findsWidgets);
        },
      );
    });
  });

  group('S1-HU15-02', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    group('indicators', () {
      final h = BiHarness();
      setUp(h.setUp);
      tearDown(h.tearDown);

      DateTime day(int offset, [int hour = 12]) => h.day(offset, hour);
      final refresh = h.refresh;
      final newProduct = h.newProduct;
      final sell = h.sell;
      final spend = h.spend;
      BiReport report([ReportFilters filters = const ReportFilters()]) =>
          h.report(filters);

      test('summary excludes canceled and future-dated records', () async {
        final p = await newProduct('Tote bag negra');
        await sell(day(0), p, 2, 100);
        await sell(day(-5), p, 1, 50);
        await sell(day(3), p, 1, 999);
        await sell(day(-1), p, 1, 777);
        await spend(day(-2), 30);
        await spend(day(4), 888);
        await h.cancelSaleOf(777);
        await refresh();

        final summary = report().summary;
        expect(summary.ingresos, 250);
        expect(summary.gastos, 30);
        expect(summary.balance, 220);
      });
    });
  });

  group('S1-HU15-03', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    final h = BiHarness();
    setUp(h.setUp);
    tearDown(h.tearDown);

    DateTime day(int offset, [int hour = 12]) => h.day(offset, hour);
    final refresh = h.refresh;
    final newProduct = h.newProduct;
    final sell = h.sell;
    BiReport report([ReportFilters filters = const ReportFilters()]) =>
        h.report(filters);

    group('indicators', () {
      test('price type filter leaves only that type', () async {
        final p = await newProduct('Tote bag negra');
        await sell(day(0), p, 1, 100, priceType: 'B');
        await sell(day(0), p, 2, 50, priceType: 'A');
        await refresh();

        final r = report(const ReportFilters(priceType: 'B'));
        expect(r.summary.ingresos, 100);
        expect(r.salesByPriceType.map((e) => e.label), ['Precio B']);
      });
    });
  });
}
