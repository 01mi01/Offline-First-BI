import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';

const Duration kBiEntranceDuration = Duration(milliseconds: 700);

class BiEntrance extends StatefulWidget {
  final Widget Function(BuildContext context, double t) builder;

  const BiEntrance({super.key, required this.builder});

  @override
  State<BiEntrance> createState() => _BiEntranceState();
}

class _BiEntranceState extends State<BiEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: kBiEntranceDuration,
  );
  late final Animation<double> _progress = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _controller.value = 1;
    } else if (!_started) {
      _started = true;
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _progress,
      builder: (context, _) => widget.builder(context, _progress.value),
    );
  }
}

class BiRevealClip extends StatelessWidget {
  final double t;
  final Widget child;

  const BiRevealClip({super.key, required this.t, required this.child});

  @override
  Widget build(BuildContext context) {
    if (t >= 1) return child;
    return ClipRect(clipper: _RevealClipper(t), child: child);
  }
}

class _RevealClipper extends CustomClipper<Rect> {
  final double t;

  _RevealClipper(this.t);

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * t, size.height);

  @override
  bool shouldReclip(_RevealClipper oldClipper) => oldClipper.t != t;
}

class BiSweepClip extends StatelessWidget {
  final double t;
  final Widget child;

  const BiSweepClip({super.key, required this.t, required this.child});

  @override
  Widget build(BuildContext context) {
    if (t >= 1) return child;
    return ClipPath(clipper: _SweepClipper(t), child: child);
  }
}

class _SweepClipper extends CustomClipper<Path> {
  final double t;

  _SweepClipper(this.t);

  @override
  Path getClip(Size size) {
    final center = size.center(Offset.zero);
    return Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(
        Rect.fromCircle(center: center, radius: size.longestSide),
        0,
        2 * math.pi * t,
        false,
      )
      ..close();
  }

  @override
  bool shouldReclip(_SweepClipper oldClipper) => oldClipper.t != t;
}

class BiTip {
  final String title;
  final List<String> lines;
  final Color? color;

  const BiTip({required this.title, this.lines = const [], this.color});
}

class BiTooltipLayer extends StatefulWidget {
  final Widget child;

  final VoidCallback? onHidden;

  const BiTooltipLayer({super.key, required this.child, this.onHidden});

  @override
  State<BiTooltipLayer> createState() => BiTooltipLayerState();
}

class BiTooltipLayerState extends State<BiTooltipLayer> {
  static const Duration visibleFor = Duration(seconds: 4);

  Offset? _anchor;
  BiTip? _tip;
  Timer? _timer;

  void showLocal(Offset local, BiTip tip) {
    _timer?.cancel();
    _timer = Timer(visibleFor, hide);
    setState(() {
      _anchor = local;
      _tip = tip;
    });
  }

  void showGlobal(Offset global, BiTip tip) {
    final box = context.findRenderObject();
    if (box is! RenderBox) return;
    showLocal(box.globalToLocal(global), tip);
  }

  void hide({bool notify = true}) {
    _timer?.cancel();
    _timer = null;
    if (_tip == null || !mounted) return;
    setState(() {
      _tip = null;
      _anchor = null;
    });
    if (notify) widget.onHidden?.call();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tip = _tip;
    final anchor = _anchor;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        if (tip != null && anchor != null)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomSingleChildLayout(
                delegate: _BubbleLayout(anchor),
                child: _Bubble(tip: tip),
              ),
            ),
          ),
      ],
    );
  }
}

class _BubbleLayout extends SingleChildLayoutDelegate {
  final Offset anchor;

  _BubbleLayout(this.anchor);

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(maxWidth: constraints.maxWidth);

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final x = (anchor.dx - childSize.width / 2)
        .clamp(0.0, math.max(0.0, size.width - childSize.width))
        .toDouble();
    var y = anchor.dy - childSize.height - 12;
    if (y < 0) y = anchor.dy + 16;
    y = y.clamp(0.0, math.max(0.0, size.height - childSize.height)).toDouble();
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_BubbleLayout oldDelegate) =>
      oldDelegate.anchor != anchor;
}

class _Bubble extends StatelessWidget {
  final BiTip tip;

  const _Bubble({required this.tip});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey('bi-tooltip'),
        constraints: const BoxConstraints(maxWidth: AppExtent.e240),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.s10,
          vertical: AppSpacing.s8,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppMetrics.controlRadius),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: AppColors.shadowNeutral,
              blurRadius: AppSpacing.s8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (tip.color != null) ...[
                  Container(
                    width: AppSpacing.s10,
                    height: AppSpacing.s10,
                    decoration: BoxDecoration(
                      color: tip.color,
                      borderRadius: BorderRadius.circular(AppSpacing.s2),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.s6),
                ],
                Flexible(
                  child: Text(
                    tip.title,
                    style: theme.labelMedium?.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            for (final line in tip.lines.where((l) => l.isNotEmpty))
              Text(
                line,
                style: theme.labelMedium?.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class BiLegendItem {
  final String label;
  final Color color;
  final bool dashed;

  const BiLegendItem({
    required this.label,
    required this.color,
    this.dashed = false,
  });
}

Set<int> toggleSeries(Set<int> hidden, int index, int total) {
  final next = {...hidden};
  if (next.contains(index)) {
    next.remove(index);
  } else if (next.length < total - 1) {
    next.add(index);
  }
  return next;
}

class BiToggleLegend extends StatelessWidget {
  final List<BiLegendItem> items;
  final Set<int> hidden;
  final ValueChanged<int> onToggle;
  final String keyPrefix;

  const BiToggleLegend({
    super.key,
    required this.items,
    required this.hidden,
    required this.onToggle,
    this.keyPrefix = 'bi-legend',
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.s8,
      runSpacing: AppSpacing.s4,
      children: [
        for (var i = 0; i < items.length; i++)
          _LegendChip(
            key: ValueKey('$keyPrefix-$i'),
            item: items[i],
            visible: !hidden.contains(i),
            onTap: () => onToggle(i),
          ),
      ],
    );
  }
}

class _LegendChip extends StatelessWidget {
  final BiLegendItem item;
  final bool visible;
  final VoidCallback onTap;

  const _LegendChip({
    super.key,
    required this.item,
    required this.visible,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.textSecondary.withValues(alpha: AppOpacity.a70);
    return Semantics(
      button: true,
      toggled: visible,
      label: item.label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppMetrics.tileRadius),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.s32),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.s6,
              vertical: AppSpacing.s4,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (item.dashed)
                  SizedBox(
                    width: AppSpacing.s18,
                    height: AppSpacing.s12,
                    child: CustomPaint(
                      painter: _DashSwatchPainter(
                        color: visible ? item.color : muted,
                      ),
                    ),
                  )
                else
                  Container(
                    width: AppSpacing.s12,
                    height: AppSpacing.s12,
                    decoration: BoxDecoration(
                      color: visible ? item.color : Colors.transparent,
                      border: visible
                          ? null
                          : Border.all(color: muted, width: AppStroke.medium),
                      borderRadius: BorderRadius.circular(AppSmallRadius.r3),
                    ),
                  ),
                const SizedBox(width: AppSpacing.s6),
                Flexible(
                  child: Text(
                    item.label,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: visible ? AppColors.textSecondary : muted,
                      decoration: visible ? null : TextDecoration.lineThrough,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashSwatchPainter extends CustomPainter {
  final Color color;

  const _DashSwatchPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = AppStroke.medium
      ..strokeCap = StrokeCap.round;
    final y = size.height / 2;
    const dash = AppSpacing.s4;
    const gap = AppSpacing.s4;
    var x = AppStroke.medium / 2;
    while (x < size.width) {
      final end = (x + dash).clamp(0.0, size.width - AppStroke.medium / 2);
      canvas.drawLine(Offset(x, y), Offset(end, y), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(_DashSwatchPainter oldDelegate) =>
      oldDelegate.color != color;
}

const double kBiMoneyAxisReserved = AppExtent.e40;

typedef BiZoomChartBuilder =
    Widget Function(BuildContext context, double minX, double maxX);

class BiZoomableTimeChart extends StatefulWidget {
  final double maxX;
  final int count;
  final String Function(int index) labelOf;
  final BiZoomChartBuilder chartBuilder;
  final GlobalKey<BiTooltipLayerState>? tooltipKey;
  final VoidCallback? onTooltipHidden;
  final double height;

  const BiZoomableTimeChart({
    super.key,
    required this.maxX,
    required this.count,
    required this.labelOf,
    required this.chartBuilder,
    this.tooltipKey,
    this.onTooltipHidden,
    this.height = 220,
  });

  static const double minVisibleSpan = 2;

  @override
  State<BiZoomableTimeChart> createState() => _BiZoomableTimeChartState();
}

class _BiZoomableTimeChartState extends State<BiZoomableTimeChart> {
  late double _min = 0;
  late double _max = widget.maxX;

  final Map<int, Offset> _pointers = {};
  double _plotWidth = 1;

  double _pinchStartDistance = 1;
  double _pinchStartSpan = 1;
  double _pinchFocalValue = 0;

  Offset _dragOrigin = Offset.zero;
  double _dragStartMin = 0;
  bool? _dragIsHorizontal;

  bool get _zoomable => widget.maxX >= BiZoomableTimeChart.minVisibleSpan + 1;

  bool get _zoomed => _min > 0.0001 || _max < widget.maxX - 0.0001;

  @override
  void didUpdateWidget(BiZoomableTimeChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.maxX != widget.maxX) {
      _min = 0;
      _max = widget.maxX;
    }
  }

  void _setWindow(double min, double span) {
    final full = widget.maxX;
    final width = span.clamp(
      math.min(BiZoomableTimeChart.minVisibleSpan, full),
      full,
    );
    final lo = min.clamp(0.0, full - width);
    if ((lo - _min).abs() < 1e-9 && (lo + width - _max).abs() < 1e-9) return;
    widget.tooltipKey?.currentState?.hide();
    setState(() {
      _min = lo;
      _max = lo + width;
    });
  }

  void reset() => _setWindow(0, widget.maxX);

  double _fraction(double dx) =>
      ((dx - kBiMoneyAxisReserved) / _plotWidth).clamp(0.0, 1.0);

  void _beginPinch() {
    final points = _pointers.values.toList();
    _pinchStartDistance = math.max(1, (points[0] - points[1]).distance);
    _pinchStartSpan = _max - _min;
    final focal = (points[0].dx + points[1].dx) / 2;
    _pinchFocalValue = _min + _fraction(focal) * _pinchStartSpan;
  }

  void _rebaseDrag() {
    final point = _pointers.values.first;
    _dragOrigin = point;
    _dragStartMin = _min;
    _dragIsHorizontal = true;
  }

  void _onDown(PointerDownEvent e) {
    _pointers[e.pointer] = e.localPosition;
    if (!_zoomable) return;
    if (_pointers.length == 2) {
      _beginPinch();
    } else if (_pointers.length == 1) {
      _dragOrigin = e.localPosition;
      _dragStartMin = _min;
      _dragIsHorizontal = null;
    }
  }

  void _onMove(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.localPosition;
    if (!_zoomable) return;
    if (_pointers.length == 2) {
      final points = _pointers.values.toList();
      final distance = math.max(1.0, (points[0] - points[1]).distance);
      final span = _pinchStartSpan * _pinchStartDistance / distance;
      final focal = (points[0].dx + points[1].dx) / 2;
      final clamped = span
          .clamp(
            math.min(BiZoomableTimeChart.minVisibleSpan, widget.maxX),
            widget.maxX,
          )
          .toDouble();
      _setWindow(_pinchFocalValue - _fraction(focal) * clamped, clamped);
    } else if (_pointers.length == 1 && _zoomed) {
      final delta = e.localPosition - _dragOrigin;
      _dragIsHorizontal ??= (delta.dx.abs() > 8 || delta.dy.abs() > 8)
          ? delta.dx.abs() > delta.dy.abs()
          : null;
      if (_dragIsHorizontal == true) {
        final span = _max - _min;
        _setWindow(_dragStartMin - delta.dx / _plotWidth * span, span);
      }
    }
  }

  void _onUp(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (!_zoomable) return;
    if (_pointers.length == 1) {
      _rebaseDrag();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: widget.height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              _plotWidth = math.max(
                1,
                constraints.maxWidth -
                    kBiMoneyAxisReserved -
                    AppSpacing.s8,
              );
              return Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: _onDown,
                onPointerMove: _onMove,
                onPointerUp: _onUp,
                onPointerCancel: _onUp,
                child: Padding(
                  padding: EdgeInsets.only(right: AppSpacing.s8),
                  child: BiTooltipLayer(
                    key: widget.tooltipKey,
                    onHidden: widget.onTooltipHidden,
                    child: BiEntrance(
                      key: const ValueKey('bi-entrance-lines'),
                      builder: (context, t) => BiRevealClip(
                        t: t,
                        child: widget.chartBuilder(context, _min, _max),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        _TimeAxisLabels(
          min: _min,
          max: _max,
          count: widget.count,
          labelOf: widget.labelOf,
          plotWidthOf: (width) =>
              math.max(1, width - kBiMoneyAxisReserved - AppSpacing.s8),
        ),
        if (_zoomed)
          SizedBox(
            height: AppMetrics.presetHeight,
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('bi-zoom-reset'),
                onPressed: reset,
                icon: const Icon(Icons.zoom_out_map_rounded, size: AppIconSize.s16),
                label: const Text('Restablecer vista'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.cyanDark,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s8,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _TimeAxisLabels extends StatelessWidget {
  final double min;
  final double max;
  final int count;
  final String Function(int index) labelOf;
  final double Function(double width) plotWidthOf;

  const _TimeAxisLabels({
    required this.min,
    required this.max,
    required this.count,
    required this.labelOf,
    required this.plotWidthOf,
  });

  static const double _labelWidth = AppSpacing.s48;

  @override
  Widget build(BuildContext context) {
    final visibleCount = ((max - min) + 1).round();
    final every = math.max(1, (visibleCount / 5).ceil());
    final first = (min - 1e-6).ceil();
    final last = math.min((max + 1e-6).floor(), count - 1);

    return SizedBox(
      height: AppSpacing.s24,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final plot = plotWidthOf(constraints.maxWidth);
          final span = max - min;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              for (var i = math.max(0, first); i <= last; i++)
                if (i % every == 0)
                  Positioned(
                    left:
                        kBiMoneyAxisReserved +
                        (i - min) / (span <= 0 ? 1 : span) * plot -
                        _labelWidth / 2,
                    top: AppSpacing.s6,
                    width: _labelWidth,
                    child: Text(
                      labelOf(i),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      style: chartAxisStyle,
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
