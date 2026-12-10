import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'app_style.dart';
import 'form_sheet_route.dart';
import 'form_style.dart';
import 'form_widgets.dart';
import 'focus_utils.dart';
import 'status_badge.dart';

WidgetBuilder _sheetBuilder(
  MediaQueryData media,
  double maxHeight,
  WidgetBuilder builder,
  double? heightFactor,
) {
  return (ctx) {
    final inset = MediaQuery.of(ctx).viewInsets.bottom;
    final child = ColoredBox(
      color: AppColors.background,
      child: AppFormTheme(child: builder(ctx)),
    );
    if (heightFactor == null) {
      return Padding(
        padding: EdgeInsets.only(bottom: inset),
        child: child,
      );
    }
    final height = math.min(
      media.size.height * heightFactor,
      maxHeight - inset,
    );
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: SizedBox(height: height, child: child),
    );
  };
}

const _sheetShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.vertical(
    top: Radius.circular(AppMetrics.sheetRadius),
  ),
);

Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  double? heightFactor,
}) {
  dismissKeyboard();
  final media = MediaQuery.of(context);
  final maxHeight = media.size.height - media.padding.top - AppMetrics.sheetTopGap;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: AppColors.background,
    clipBehavior: Clip.antiAlias,
    constraints: BoxConstraints(maxHeight: maxHeight),
    shape: _sheetShape,
    builder: _sheetBuilder(media, maxHeight, builder, heightFactor),
  );
}

Future<T?> showFormSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  double? heightFactor,
}) {
  dismissKeyboard();
  final media = MediaQuery.of(context);
  final maxHeight = media.size.height - media.padding.top - AppMetrics.sheetTopGap;
  final navigator = Navigator.of(context);
  final localizations = MaterialLocalizations.of(context);
  return navigator.push(
    FormSheetRoute<T>(
      builder: _sheetBuilder(media, maxHeight, builder, heightFactor),
      capturedThemes: InheritedTheme.capture(from: context, to: navigator.context),
      barrierLabel: localizations.scrimLabel,
      barrierOnTapHint: localizations.scrimOnTapHint(localizations.bottomSheetLabel),
      backgroundColor: AppColors.background,
      clipBehavior: Clip.antiAlias,
      constraints: BoxConstraints(maxHeight: maxHeight),
      shape: _sheetShape,
      modalBarrierColor: Theme.of(context).bottomSheetTheme.modalBarrierColor,
      isScrollControlled: true,
      useSafeArea: true,
    ),
  );
}

class AppSheetScaffold extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Key? titleKey;
  final Widget child;
  final Widget? actions;
  final bool expand;
  final Widget? leading;
  final bool showClose;

  const AppSheetScaffold({
    super.key,
    required this.title,
    this.subtitle,
    this.titleKey,
    required this.child,
    this.actions,
    this.expand = true,
    this.leading,
    this.showClose = true,
  });

  @override
  Widget build(BuildContext context) {
    final footer = actions;
    final inline = footer is FormActions;
    final content = inline
        ? InlineFormFooter(footer: footer, fill: expand, child: child)
        : child;
    final body = expand
        ? Expanded(child: LargeBadges(child: content))
        : Flexible(child: LargeBadges(child: content));
    final lead = leading;
    return Column(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppMetrics.minTap + AppSpacing.s8,
          ),
          child: Stack(
            children: [
              Padding(
                padding: EdgeInsets.only(
                  top: AppSpacing.s8,
                  left: AppSheet.headerSideInset,
                  right: AppSheet.headerSideInset,
                  bottom: subtitle == null ? 0 : AppSpacing.s8,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: AppMetrics.minTap),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          key: titleKey,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.navTitle(context),
                        ),
                        if (subtitle case final detail?)
                          Text(
                            detail,
                            key: const ValueKey('sheet-subtitle'),
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.rowSubtitle(context),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (lead != null)
                Positioned(
                  left: AppSpacing.s4,
                  top: AppSpacing.s8,
                  child: lead,
                ),
              if (showClose)
                Positioned(
                  right: AppSpacing.s4,
                  top: AppSpacing.s8,
                  child: const SheetCloseButton(),
                ),
            ],
          ),
        ),
        body,
        if (footer != null && !inline) SheetActionBar(child: footer),
      ],
    );
  }
}

class InlineFormFooter extends InheritedWidget {
  final Widget footer;
  final bool fill;

  const InlineFormFooter({
    super.key,
    required this.footer,
    required this.fill,
    required super.child,
  });

  static InlineFormFooter? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<InlineFormFooter>();

  @override
  bool updateShouldNotify(InlineFormFooter oldWidget) =>
      footer != oldWidget.footer || fill != oldWidget.fill;
}

class SheetCloseButton extends StatelessWidget {
  const SheetCloseButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: const ValueKey('sheet-close'),
      tooltip: 'Cerrar',
      onPressed: () => Navigator.maybePop(context),
      style: IconButton.styleFrom(
        minimumSize: const Size(AppMetrics.minTap, AppMetrics.minTap),
      ),
      icon: Container(
        width: AppSheet.closeSize,
        height: AppSheet.closeSize,
        decoration: BoxDecoration(
          color: AppColors.track,
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.close_rounded,
          size: AppIconSize.s18,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}

class SheetActionBar extends StatelessWidget {
  final Widget child;

  const SheetActionBar({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.viewInsetsOf(context).bottom > 0) {
      return const SizedBox.shrink();
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.background,
        border: Border(top: BorderSide(color: AppColors.separator)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.s16,
          AppSpacing.s12,
          AppSpacing.s16,
          AppSpacing.s16 + MediaQuery.paddingOf(context).bottom,
        ),
        child: child,
      ),
    );
  }
}

class EditLock extends StatelessWidget {
  final bool locked;
  final Widget child;

  const EditLock({super.key, required this.locked, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!locked) return child;
    return ExcludeFocus(
      child: AbsorbPointer(
        child: Opacity(opacity: AppOpacity.a50, child: child),
      ),
    );
  }
}

bool _staysUnlocked(Widget child) =>
    child is AppToggleRow ||
    child is FormErrorText ||
    child is FormActions ||
    child is LockedFormNotice;

List<Widget> lockChildren(bool locked, List<Widget> children) => [
  for (final child in children)
    _staysUnlocked(child) ? child : EditLock(locked: locked, child: child),
];

class LockedFormNotice extends StatelessWidget {
  final String text;

  const LockedFormNotice(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.s4,
        bottom: AppSpacing.s16,
      ),
      child: InfoNote(text),
    );
  }
}

class FormSheet extends StatelessWidget {
  final String title;
  final GlobalKey<FormState>? formKey;
  final List<Widget> children;
  final Widget? actions;
  final bool locked;
  final String? lockedNotice;
  const FormSheet({
    super.key,
    required this.title,
    required this.children,
    this.formKey,
    this.actions,
    this.locked = false,
    this.lockedNotice,
  });

  @override
  Widget build(BuildContext context) {
    return AppSheetScaffold(
      title: title,
      expand: false,
      actions: actions,
      child: Form(
        key: formKey,
        child: FormScroll(
          children: [
            if (locked && lockedNotice != null) LockedFormNotice(lockedNotice!),
            for (final child in children)
              _staysUnlocked(child)
                  ? child
                  : EditLock(locked: locked, child: child),
          ],
        ),
      ),
    );
  }
}

class FormScroll extends StatelessWidget {
  final List<Widget> children;

  const FormScroll({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final scope = InlineFormFooter.of(context);
    final footer = scope?.footer;
    final padding = EdgeInsets.fromLTRB(
      AppSpacing.s16,
      AppSpacing.s8,
      AppSpacing.s16,
      (footer == null ? AppSpacing.s32 : AppSpacing.s16) +
          MediaQuery.paddingOf(context).bottom,
    );
    if (footer == null || scope?.fill != true) {
      return SingleChildScrollView(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...children,
            if (footer != null) ...[
              const SizedBox(height: AppSpacing.s24),
              KeyedSubtree(key: const ValueKey('form-footer'), child: footer),
            ],
          ],
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: math.max(0, constraints.maxHeight - padding.vertical),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: AppSpacing.s24),
                  KeyedSubtree(
                    key: const ValueKey('form-footer'),
                    child: footer,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
