import 'package:flutter/services.dart';

class DecimalCommaFormatter extends TextInputFormatter {
  const DecimalCommaFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.text.contains(',')) return newValue;
    return newValue.copyWith(text: newValue.text.replaceAll(',', '.'));
  }
}

const TextInputFormatter decimalCommaFormatter = DecimalCommaFormatter();
