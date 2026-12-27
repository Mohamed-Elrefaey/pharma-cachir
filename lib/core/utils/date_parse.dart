/// تحليل تواريخ الصلاحية بالتنسيقات المقبولة في الاستيراد (XLS-04):
/// yyyy-mm-dd و yyyy/mm/dd و dd/mm/yyyy. يعيد تاريخًا UTC عند منتصف الليل.
abstract final class DateParse {
  static DateTime? flexible(String input) {
    final s = input.trim();
    if (s.isEmpty) return null;

    // yyyy-mm-dd أو yyyy/mm/dd
    final iso = RegExp(r'^(\d{4})[-/](\d{1,2})[-/](\d{1,2})$').firstMatch(s);
    if (iso != null) {
      return _build(
        int.parse(iso.group(1)!),
        int.parse(iso.group(2)!),
        int.parse(iso.group(3)!),
      );
    }

    // dd/mm/yyyy أو dd-mm-yyyy
    final dmy = RegExp(r'^(\d{1,2})[-/](\d{1,2})[-/](\d{4})$').firstMatch(s);
    if (dmy != null) {
      return _build(
        int.parse(dmy.group(3)!),
        int.parse(dmy.group(2)!),
        int.parse(dmy.group(1)!),
      );
    }

    return null;
  }

  static DateTime? _build(int y, int m, int d) {
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    return DateTime.utc(y, m, d);
  }

  /// صيغة التصدير القياسية yyyy-mm-dd
  static String format(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
