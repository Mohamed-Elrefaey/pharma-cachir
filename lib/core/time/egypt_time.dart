/// تحويل أي لحظة UTC إلى توقيت مصر (UTC+2، و+3 في التوقيت الصيفي)
/// بغضّ النظر عن إعدادات المنطقة الزمنية للجهاز — متطلب EXP-05.
///
/// قاعدة التوقيت الصيفي المصري (المعمول بها منذ 2023):
/// يبدأ آخر جمعة في أبريل (00:00) وينتهي نهاية آخر خميس في أكتوبر.
abstract final class EgyptTime {
  static DateTime fromUtc(DateTime utc) {
    assert(utc.isUtc);
    final offsetHours = _isDst(utc) ? 3 : 2;
    final local = utc.add(Duration(hours: offsetHours));
    // نعيدها كـ DateTime "محلي منطقي" بدون علم UTC
    return DateTime(
      local.year,
      local.month,
      local.day,
      local.hour,
      local.minute,
      local.second,
      local.millisecond,
    );
  }

  /// بداية اليوم (منتصف الليل بتوقيت مصر) كلحظة — تُستخدم لحسابات
  /// الصلاحية والترقيم اليومي
  static DateTime startOfDay(DateTime egyptDateTime) =>
      DateTime(egyptDateTime.year, egyptDateTime.month, egyptDateTime.day);

  /// عدد الأيام الكاملة المتبقية حتى تاريخ الصلاحية (سالب = منتهي)
  static int daysUntil(DateTime egyptNow, DateTime expiryDate) {
    final today = startOfDay(egyptNow);
    final expiry = startOfDay(expiryDate);
    return expiry.difference(today).inDays;
  }

  static bool _isDst(DateTime utc) {
    final year = utc.year;
    // آخر جمعة في أبريل، الساعة 00:00 بتوقيت مصر القياسي (UTC+2) = 22:00 UTC اليوم السابق
    final dstStartLocal = _lastWeekdayOfMonth(year, 4, DateTime.friday);
    final dstStartUtc = DateTime.utc(
      year,
      4,
      dstStartLocal,
      0,
    ).subtract(const Duration(hours: 2));
    // نهاية آخر خميس في أكتوبر (أي 24:00) بتوقيت صيفي (UTC+3) = 21:00 UTC
    final dstEndLocal = _lastWeekdayOfMonth(year, 10, DateTime.thursday);
    final dstEndUtc = DateTime.utc(
      year,
      10,
      dstEndLocal,
      24,
    ).subtract(const Duration(hours: 3));
    return !utc.isBefore(dstStartUtc) && utc.isBefore(dstEndUtc);
  }

  /// رقم اليوم لآخر (جمعة/خميس/...) في شهر معيّن
  static int _lastWeekdayOfMonth(int year, int month, int weekday) {
    final lastDay = DateTime.utc(year, month + 1, 0);
    final diff = (lastDay.weekday - weekday + 7) % 7;
    return lastDay.day - diff;
  }
}
