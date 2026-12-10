import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../theme/app_theme.dart';
import '../widgets/brand_assets.dart';

const Duration splashMinimumDuration = Duration(seconds: 2);

final Stopwatch launchClock = Stopwatch();

class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.splashBackground,
      body: Center(
        child: SvgPicture.asset(
          splashAsset,
          colorFilter: logoTint,
          width: AppSplash.imageWidth,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}

class SplashGate extends StatefulWidget {
  final bool loading;
  final Widget child;

  const SplashGate({super.key, required this.loading, required this.child});

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate>
    with SingleTickerProviderStateMixin {
  late final AnimationController _minimum = AnimationController(
    vsync: this,
    duration: splashMinimumDuration,
  );
  bool _firstFrameDeferred = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.deferFirstFrame();
    _firstFrameDeferred = true;
    _minimum.forward(
      from:
          launchClock.elapsedMicroseconds /
          splashMinimumDuration.inMicroseconds,
    );
    _minimum.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(_finishIfReady);
      }
    });
    _finishIfReady();
  }

  @override
  void didUpdateWidget(SplashGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    _finishIfReady();
  }

  void _finishIfReady() {
    if (_done || widget.loading || !_minimum.isCompleted) return;
    _done = true;
    _allowFirstFrame();
  }

  void _allowFirstFrame() {
    if (!_firstFrameDeferred) return;
    _firstFrameDeferred = false;
    WidgetsBinding.instance.allowFirstFrame();
  }

  @override
  void dispose() {
    _allowFirstFrame();
    _minimum.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _done ? widget.child : const SplashPage();
}
