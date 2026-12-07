import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offline_first_bi/application/database_provider.dart';
import 'package:offline_first_bi/data/db/app_database.dart';
import 'package:offline_first_bi/data/repositories/event_repository.dart';
import 'package:offline_first_bi/presentation/dialogs/event_dialog.dart';
import 'package:offline_first_bi/presentation/dialogs/sale_dialog.dart';
import 'package:offline_first_bi/presentation/widgets/searchable_picker.dart';
import 'package:offline_first_bi/theme/app_theme.dart';
import 'package:offline_first_bi/presentation/widgets/form_widgets.dart';

void main() {
  group('S1-HU13-01', () {
    late AppDatabase db;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      await db.select(db.modules).get();
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> openEventForm(WidgetTester tester) async {
      tester.view.physicalSize = const Size(900, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: lightTheme,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const EventDialog(),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    Future<void> pickDate(
      WidgetTester tester,
      Finder opener,
      DateTime date,
    ) async {
      await tester.ensureVisible(opener);
      await tester.tap(opener);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byIcon(Icons.edit_outlined),
        ),
      );
      await tester.pumpAndSettle();
      final text =
          '${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}/${date.year}';
      await tester.enterText(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        ),
        text,
      );
      await tester.pump();
      await tester.tap(find.text('Aceptar'));
      await tester.pumpAndSettle();
    }

    final start = find.byWidgetPredicate(
      (w) => w is AppDateField && w.label == 'Fecha de inicio',
    );
    final end = find.byWidgetPredicate(
      (w) => w is AppDateField && w.label == 'Fecha de fin (opcional)',
    );
    const endBeforeStartMessage =
        'La fecha de fin no puede ser anterior a la de inicio';

    Future<void> moveStartPastEnd(WidgetTester tester) async {
      await openEventForm(tester);
      await pickDate(tester, start, DateTime(2026, 3, 1));
      await pickDate(tester, end, DateTime(2026, 3, 10));
      await pickDate(tester, start, DateTime(2026, 3, 20));
    }

    testWidgets(
      'saving with the end date before the start is rejected and nothing is stored',
      (tester) async {
        await moveStartPastEnd(tester);
        await tester.enterText(find.byType(TextFormField).first, 'Feria');
        await tester.pump();

        expect(find.text(endBeforeStartMessage), findsOneWidget);

        final create = find.text('Crear');
        await tester.ensureVisible(create);
        await tester.tap(create);
        await tester.pumpAndSettle();

        expect(find.text(endBeforeStartMessage), findsOneWidget);
        expect(find.byType(EventDialog), findsOneWidget);
        expect(await db.select(db.events).get(), isEmpty);
      },
    );
  });

  group('S1-HU13-02', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    void bigScreen(WidgetTester tester) {
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
    }

    Future<void> pumpApp(WidgetTester tester, Widget home) async {
      bigScreen(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(theme: lightTheme, home: home),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> openSheet(WidgetTester tester, Widget sheet) async {
      await pumpApp(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                builder: (_) => sheet,
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    group('deactivating an event', () {
      Future<void> seedEvents() async {
        final repository = EventRepository(db);
        await repository.save(
          name: 'Feria de Arte',
          startDate: DateTime(2024, 3, 5),
        );
        await repository.save(
          name: 'Exposición de Arte',
          startDate: DateTime(2024, 4, 5),
        );
      }

      testWidgets(
        'an inactive event is hidden from the event pickers of sales and purchases',
        (tester) async {
          await seedEvents();
          final repository = EventRepository(db);
          final expo = (await repository.getAll()).firstWhere(
            (e) => e.name == 'Exposición de Arte',
          );
          await repository.save(
            id: expo.id,
            name: 'Exposición de Arte',
            startDate: expo.startDate,
            isActive: false,
          );

          await openSheet(tester, const SaleDialog());
          await tester.tap(find.text('Más detalles'));
          await tester.pumpAndSettle();
          final field = find.byType(SearchablePickerField<int>).at(2);
          await tester.ensureVisible(field);
          await tester.tap(
            find.descendant(of: field, matching: find.byType(TextField)),
          );
          await tester.pumpAndSettle();
          await tester.enterText(
            find.descendant(of: field, matching: find.byType(TextField)),
            'feria',
          );
          await tester.pumpAndSettle();
          expect(
            find.descendant(
              of: field,
              matching: find.text('Feria de Arte (2024)'),
            ),
            findsOneWidget,
          );
          await tester.enterText(
            find.descendant(of: field, matching: find.byType(TextField)),
            'exposicion',
          );
          await tester.pumpAndSettle();
          expect(
            find.descendant(
              of: field,
              matching: find.text('Exposición de Arte (2024)'),
            ),
            findsNothing,
          );
          expect(find.text('No se encontraron resultados.'), findsOneWidget);
        },
      );
    });
  });
}
