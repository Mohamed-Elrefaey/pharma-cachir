import '../../data/database/app_database.dart';

/// توليد الأكواد الداخلية للمنتجات بدون باركود.
///
/// الصيغة: EAN-13 صالح يبدأ بالبادئة 200 (نطاق الاستخدام الداخلي في GS1)
/// 200 + 9 أرقام تسلسلية + رقم تحقق → يُقرأ بأي قارئ باركود عادي.
abstract final class InternalCodeGenerator {
  static const String prefix = '200';
  static const String counterKey = 'internal_product_code';

  static Future<String> next(AppDatabase db) async {
    final serial = await db.nextCounterValue(counterKey);
    final body = '$prefix${serial.toString().padLeft(9, '0')}';
    return body + ean13CheckDigit(body).toString();
  }

  /// رقم التحقق القياسي لـ EAN-13 (على أول 12 رقمًا)
  static int ean13CheckDigit(String twelveDigits) {
    assert(twelveDigits.length == 12);
    var sum = 0;
    for (var i = 0; i < 12; i++) {
      final digit = int.parse(twelveDigits[i]);
      sum += (i.isEven) ? digit : digit * 3;
    }
    return (10 - (sum % 10)) % 10;
  }

  /// هل هذا الكود كود داخلي مولّد من النظام؟
  static bool isInternal(String barcode) =>
      barcode.length == 13 && barcode.startsWith(prefix);
}
