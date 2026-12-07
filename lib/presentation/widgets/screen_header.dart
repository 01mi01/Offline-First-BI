import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'app_sheet.dart' show SheetActionBar;
import 'app_style.dart';
import 'sync_refresh.dart';

TextStyle? screenTitleStyle(BuildContext context) =>
    Theme.of(context).textTheme.headlineSmall?.copyWith(
      fontWeight: FontWeight.bold,
      height: AppHeader.titleLineHeight,
      color: AppColors.textPrimary,
    );

class ScreenTopBar extends StatelessWidget {
  final bool? showBack;
  final List<Widget> actions;
  final VoidCallback? onBack;
  final String? title;
  final ValueListenable<double>? titleOpacity;

  const ScreenTopBar({
    super.key,
    this.showBack,
    this.actions = const [],
    this.onBack,
    this.title,
    this.titleOpacity,
  });

  @override
  Widget build(BuildContext context) {
    final back =
        showBack ?? ModalRoute.of(context)?.canPop ?? Navigator.canPop(context);
    final compact = title;
    final opacity = titleOpacity;

    return Container(
      color: AppColors.background,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: AppHeader.rowHeight,
          child: Stack(
            children: [
              if (compact != null && opacity != null)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ValueListenableBuilder<double>(
                      valueListenable: opacity,
                      builder: (context, value, child) => value <= 0
                          ? const SizedBox.shrink()
                          : Opacity(opacity: value, child: child),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppHeader.compactTitleInset,
                        ),
                        child: Center(
                          child: Text(
                            compact,
                            key: const ValueKey('compact-title'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: AppText.navTitle(context),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Row(
                children: [
                  if (back) _BackButton(onTap: onBack),
                  const Spacer(),
                  IconButtonTheme(
                    data: IconButtonThemeData(
                      style: IconButton.styleFrom(
                        iconSize: AppHeader.iconSize,
                        minimumSize: const Size(
                          AppMetrics.minTap,
                          AppMetrics.minTap,
                        ),
                      ),
                    ),
                    child: Row(children: actions),
                  ),
                  const SizedBox(width: AppHeader.actionsEndPadding),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ScreenTitle extends StatelessWidget {
  final String title;
  final double horizontal;

  const ScreenTitle(
    this.title, {
    super.key,
    this.horizontal = AppHeader.sidePadding,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        horizontal,
        AppHeader.titleTopPadding,
        horizontal,
        AppHeader.titleBottomPadding,
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: screenTitleStyle(context),
        ),
      ),
    );
  }
}

class ScreenScaffold extends StatefulWidget {
  final String title;
  final List<Widget> actions;
  final bool? showBack;
  final Widget? body;
  final List<Widget>? slivers;
  final Widget? bottom;
  final Widget? floatingActionButton;
  final Widget? bottomBar;
  final VoidCallback? onBack;
  final bool syncRefresh;

  const ScreenScaffold({
    super.key,
    required this.title,
    required Widget this.body,
    this.actions = const [],
    this.showBack,
    this.bottom,
    this.bottomBar,
    this.onBack,
  }) : slivers = null,
       floatingActionButton = null,
       syncRefresh = false;

  const ScreenScaffold.slivers({
    super.key,
    required this.title,
    required List<Widget> this.slivers,
    this.actions = const [],
    this.floatingActionButton,
    this.bottomBar,
    this.syncRefresh = false,
  }) : body = null,
       bottom = null,
       showBack = null,
       onBack = null;

  @override
  State<ScreenScaffold> createState() => _ScreenScaffoldState();
}

double compactTitleOpacity(double offset, double titleExtent) {
  if (titleExtent <= 0) return offset > 0 ? 1 : 0;
  final start = titleExtent * 0.5;
  return ((offset - start) / (titleExtent - start)).clamp(0.0, 1.0);
}

class _ScreenScaffoldState extends State<ScreenScaffold> {
  final ScrollController _outer = ScrollController();
  final ValueNotifier<double> _compact = ValueNotifier(0);
  final GlobalKey _titleKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _outer.addListener(_onScroll);
  }

  @override
  void dispose() {
    _outer.removeListener(_onScroll);
    _outer.dispose();
    _compact.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_outer.hasClients) return;
    final extent =
        _titleKey.currentContext?.size?.height ??
        AppHeader.fallbackTitleExtent;
    _compact.value = compactTitleOpacity(_outer.offset, extent);
  }

  @override
  Widget build(BuildContext context) {
    final title = ScreenTitle(widget.title, key: _titleKey);
    final slivers = widget.slivers;
    final scroll = slivers == null
        ? null
        : CustomScrollView(
            controller: _outer,
            slivers: [SliverToBoxAdapter(child: title), ...slivers],
          );
    final content = scroll != null
        ? widget.syncRefresh
              ? SyncRefresh(child: scroll)
              : scroll
        : NestedScrollView(
            controller: _outer,
            headerSliverBuilder: (context, _) => [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [title, ?widget.bottom],
                ),
              ),
            ],
            body: widget.body!,
          );

    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: widget.floatingActionButton,
      body: Column(
        children: [
          ScreenTopBar(
            showBack: widget.showBack,
            actions: widget.actions,
            onBack: widget.onBack,
            title: widget.title,
            titleOpacity: _compact,
          ),
          Expanded(child: content),
          if (widget.bottomBar != null &&
              MediaQuery.viewInsetsOf(context).bottom == 0)
            SheetActionBar(child: widget.bottomBar!),
        ],
      ),
    );
  }
}

class AppListBody extends StatefulWidget {
  final Widget? filter;
  final Widget? floatingActionButton;
  final Widget child;
  final bool refresh;

  const AppListBody({
    super.key,
    this.filter,
    this.floatingActionButton,
    required this.child,
    this.refresh = true,
  });

  @override
  State<AppListBody> createState() => _AppListBodyState();
}

class _AppListBodyState extends State<AppListBody> {
  bool _scrolled = false;

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 ||
        notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final scrolled =
        notification.metrics.pixels >
        notification.metrics.minScrollExtent + AppStroke.hairline;
    if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final filter = widget.filter;
    final list = NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: widget.child,
    );
    return Scaffold(
      backgroundColor: AppColors.background,
      floatingActionButton: widget.floatingActionButton,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (filter != null)
            DecoratedBox(
              key: const ValueKey('list-pinned-header'),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    width: AppStroke.hairline,
                    color: _scrolled
                        ? AppColors.separator
                        : Colors.transparent,
                  ),
                ),
              ),
              child: filter,
            ),
          Expanded(
            child: widget.refresh ? SyncRefresh(child: list) : list,
          ),
        ],
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  final VoidCallback? onTap;

  const _BackButton({this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap ?? () => Navigator.maybePop(context),
      child: SizedBox(
        height: AppHeader.rowHeight,
        child: Padding(
          padding: const EdgeInsets.only(
            left: AppHeader.backStartPadding,
            right: AppSpacing.s8,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.chevron_left_rounded,
                size: AppHeader.backIconSize,
                color: AppColors.cyanDark,
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppHeader.backLabelMaxWidth,
                ),
                child: Text(
                  'Atrás',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.link(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
