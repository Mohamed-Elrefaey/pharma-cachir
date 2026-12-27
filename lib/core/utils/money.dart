import 'package:intl/intl.dart';

/// كل المبالغ تُخزَّن بالقروش (int). هذه الأدوات هي الطريقة الوحيدة
/// المعتمدة للتحويل من/إلى نص للعرض والإدخال.
abstract final class Money {
  static final NumberFormat _fmt = NumberFormat('#,##0.00', 'en');

  /// 12345 قرشًا → «123.45 ج.م»
  static String format(int piasters) => '${_fmt.format(piasters / 100)} ج.م';

  /// بدون رمز العملة — للجداول الكثيفة
  static String formatBare(int piasters) => _fmt.format(piasters / 100);

  /// يقبل «12.5» أو «12,5» أو أرقامًا عربية؛ null إذا كان الإدخال غير صالح
  static int? parseToPiasters(String input) {
    var s = _normalizeDigits(input.trim()).replaceAll(',', '.');
    if (s.isEmpty) return null;
    final value = double.tryParse(s);
    if (value == null || value.isNaN || value.isInfinite || value < 0) {
      return null;
    }
    return (value * 100).round();
  }

  static String _normalizeDigits(String s) {
    const eastern = '٠١٢٣٤٥٦٧٨٩';
    final buf = StringBuffer();
    for (final ch in s.split('')) {
      final idx = eastern.indexOf(ch);
      buf.write(
        idx >= 0
            ? idx.toString()
            : ch == '٫'
            ? '.'
            : ch,
      );
    }
    return buf.toString();
  }
}
