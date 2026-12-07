import 'package:flutter/material.dart';
import '../../config/app_clock.dart';
import '../../config/rounding.dart';
import 'record_list.dart';
import 'status_badge.dart';

String? _moreLabel(int count) => count > 1 ? '+${count - 1} más' : null;

String _two(int n) => n.toString().padLeft(2, '0');

String listDateText(DateTime date, {DateTime? now}) {
  final current = now ?? appNow();
  final day = '${_two(date.day)}/${_two(date.month)}';
  return date.year == current.year ? day : '$day/${_two(date.year % 100)}';
}

String _joinDetail(List<String> parts) =>
    parts.where((p) => p.isNotEmpty).join(' · ');

RecordRow saleRecordRow({
  required List<String> productNames,
  required String clientName,
  required DateTime date,
  required double amount,
  String? imagePath,
  bool canceled = false,
  VoidCallback? onTap,
}) {
  final hasProducts = productNames.isNotEmpty;
  final title = hasProducts ? productNames.first : clientName;
  return RecordRow(
    leading: RecordLeading(name: title, imagePath: imagePath),
    title: title,
    titleSuffix: _moreLabel(productNames.length),
    subtitle: _joinDetail([
      if (hasProducts) clientName,
      listDateText(date),
    ]),
    value: 'Bs. ${fixed2(amount)}',
    canceled: canceled,
    badge: canceled ? const StatusBadge.canceled() : null,
    onTap: onTap,
  );
}

RecordRow purchaseRecordRow({
  required List<String> materialNames,
  required String? description,
  required bool isMaterial,
  required String supplierName,
  required DateTime date,
  required double amount,
  bool canceled = false,
  VoidCallback? onTap,
}) {
  final text = description != null && description.isNotEmpty
      ? description
      : null;
  final String title;
  if (isMaterial && materialNames.isNotEmpty) {
    title = materialNames.first;
  } else {
    title = text ?? supplierName;
  }
  return RecordRow(
    leading: RecordLeading(name: title),
    title: title,
    titleSuffix: isMaterial ? _moreLabel(materialNames.length) : null,
    subtitle: _joinDetail([
      if (title != supplierName) supplierName,
      listDateText(date),
    ]),
    value: 'Bs. ${fixed2(amount)}',
    canceled: canceled,
    badge: canceled
        ? const StatusBadge.canceled()
        : isMaterial
        ? null
        : const StatusBadge.purchaseType(isMaterial: false),
    onTap: onTap,
  );
}
