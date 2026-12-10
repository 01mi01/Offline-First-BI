import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../theme/app_theme.dart';
import '../widgets/app_style.dart';
import '../widgets/brand_assets.dart';
import '../widgets/theme_refresh.dart';

const String preparingDataMessage = 'Preparando datos…';

class PreparingDataApp extends StatelessWidget {
  const PreparingDataApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: lightTheme,
      darkTheme: darkTheme,
      home: const PreparingDataPage(),
    );
  }
}

class PreparingDataPage extends StatelessWidget {
  const PreparingDataPage({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    applyActivePalette(context, dark: dark);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: activeSystemOverlayStyle,
      child: Scaffold(
      backgroundColor: AppColors.splashBackground,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SvgPicture.asset(
              splashAsset,
              colorFilter: logoTint,
              width: AppSplash.imageWidth,
              fit: BoxFit.contain,
            ),
            const SizedBox(height: AppSpacing.s32),
            SizedBox(
              width: AppSplash.imageWidth,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppSmallRadius.r3),
                child: LinearProgressIndicator(
                  key: const ValueKey('preparing-data-progress'),
                  minHeight: AppStroke.accent,
                  color: AppColors.cyanDark,
                  backgroundColor: AppColors.track,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s16),
            Text(
              preparingDataMessage,
              style: AppText.rowSubtitle(
                context,
                color: AppColors.isDark ? AppColors.textPrimary : null,
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
