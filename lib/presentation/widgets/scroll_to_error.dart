import 'package:flutter/widgets.dart';
import '../../theme/app_theme.dart';
import 'form_style.dart';
import 'form_widgets.dart';

bool _showsError(Element element) {
  if (element.widget is FormErrorText) return true;
  if (element is StatefulElement) {
    final state = element.state;
    return state is FormFieldState && state.hasError;
  }
  return false;
}

Element? firstErrorElement(BuildContext root) {
  Element? found;
  void visit(Element element) {
    if (found != null) return;
    if (_showsError(element)) {
      found = element;
      return;
    }
    element.visitChildren(visit);
  }

  root.visitChildElements(visit);
  return found;
}

Element _withLabel(Element element, BuildContext root) {
  Element target = element;
  element.visitAncestorElements((ancestor) {
    if (identical(ancestor, root)) return false;
    if (ancestor.widget is LabeledField) {
      target = ancestor;
      return false;
    }
    return true;
  });
  return target;
}

void revealIfHidden(Element element) {
  final box = element.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return;
  final scrollable = Scrollable.maybeOf(element);
  if (scrollable == null) return;
  final viewport = scrollable.context.findRenderObject();
  if (viewport is! RenderBox || !viewport.hasSize) return;
  final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
  final bottom = top + box.size.height;
  final ScrollPositionAlignmentPolicy policy;
  if (top < 0 || box.size.height > viewport.size.height) {
    policy = ScrollPositionAlignmentPolicy.keepVisibleAtStart;
  } else if (bottom > viewport.size.height) {
    policy = ScrollPositionAlignmentPolicy.keepVisibleAtEnd;
  } else {
    return;
  }
  Scrollable.ensureVisible(
    element,
    duration: AppMotion.reveal,
    curve: Curves.easeOut,
    alignmentPolicy: policy,
  );
}

void scrollToFirstError(BuildContext root) {
  final element = firstErrorElement(root);
  if (element == null) return;
  revealIfHidden(_withLabel(element, root));
}
