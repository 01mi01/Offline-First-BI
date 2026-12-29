import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'config/app_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'application/auth_provider.dart';
import 'application/database_provider.dart';
import 'application/image_storage_provider.dart';
import 'application/sync_provider.dart';
import 'application/theme_provider.dart';
import 'theme/app_theme.dart';
import 'presentation/pages/login_page.dart';
import 'presentation/pages/splash_page.dart';
import 'presentation/widgets/connection_pill.dart';
import 'presentation/widgets/day_change_watcher.dart';
import 'presentation/widgets/inactivity_watcher.dart';
import 'presentation/widgets/theme_refresh.dart';
import 'presentation/navigation/main_navigation_page.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() async {
  launchClock.start();
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es', null);

  final container = ProviderContainer();
  try {
    final database = container.read(databaseProvider);
    await database.sensitiveData.runAsSystem(
      () => container.read(imageStorageProvider).migrateLegacyImages(database),
    );
  } catch (_) {}
  await container.read(themeChoiceStoreProvider).load();
  runApp(UncontrolledProviderScope(container: container, child: const MyApp()));
  unawaited(container.read(syncControllerProvider.notifier).start());
}

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authProvider);
    final themeMode = ref.watch(themeModeProvider);
    final dark =
        themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);
    applyActivePalette(context, dark: dark);

    return MaterialApp(
      title: 'Empiric',
      debugShowCheckedModeBanner: false,
      navigatorKey: appNavigatorKey,
      navigatorObservers: [connectionPillObserver],
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      themeAnimationDuration: Duration.zero,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: activeSystemOverlayStyle,
        child: InactivityWatcher(
          navigatorKey: appNavigatorKey,
          child: DayChangeWatcher(
            child: ConnectionPillOverlay(
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
      ),
      locale: appLocale,
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: SplashGate(
        loading: authState.isLoading,
        child: authState.isLoading
            ? const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              )
            : authState.user != null
                ? const MainNavigationPage()
                : const LoginPage(),
      ),
    );
  }
}