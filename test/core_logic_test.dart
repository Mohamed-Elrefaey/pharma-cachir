import 'package:flutter_test/flutter_test.dart';
import 'package:pharma_cachir/core/services/internal_code_generator.dart';
import 'package:pharma_cachir/core/time/egypt_time.dart';
import 'package:pharma_cachir/core/utils/money.dart';

void main() {
  group('Money', () {
    test('تنسيق القروش إلى جنيه', () {
      expect(Money.format(12345), '123.45 ج.م');
      expect(Money.format(0), '0.00 ج.م');
      expect(Money.format(100000000), '1,000,000.00 ج.م');
    });

    test('تحويل الإدخال النصي إلى قروش', () {
      expect(Money.parseToPiasters('12.5'), 1250);
      expect(Money.parseToPiasters('12,5'), 1250);
      expect(Money.parseToPiasters('١٢٫٥'), 1250);
      expect(Money.parseToPiasters('100'), 10000);
      expect(Money.parseToPiasters('abc'), isNull);
      expect(Money.parseToPiasters('-5'), isNull);
      expect(Money.parseToPiasters(''), isNull);
    });
  });

  group('InternalCodeGenerator', () {
    test('رقم تحقق EAN-13 صحيح', () {
      // مثال معياري معروف: 590123412345 → رقم تحقق 7
      expect(InternalCodeGenerator.ean13CheckDigit('590123412345'), 7);
      // 200000000001 → مجموع = 2*1+0+0*1+... يُحسب يدويًا
      final check = InternalCodeGenerator.ean13CheckDigit('200000000001');
      final full = '200000000001$check';
      expect(InternalCodeGenerator.isInternal(full), isTrue);
      expect(full.length, 13);
    });

    test('تمييز الأكواد الداخلية عن GTIN الخارجي', () {
      expect(InternalCodeGenerator.isInternal('2000000000017'), isTrue);
      expect(InternalCodeGenerator.isInternal('6224000000000'), isFalse);
      expect(InternalCodeGenerator.isInternal('200123'), isFalse);
    });
  });

  group('EgyptTime', () {
    test('التوقيت الشتوي UTC+2', () {
      // 15 يناير 12:00 UTC → 14:00 بتوقيت مصر
      final egypt = EgyptTime.fromUtc(DateTime.utc(2026, 1, 15, 12));
      expect(egypt.hour, 14);
    });

    test('التوقيت الصيفي UTC+3', () {
      // 15 يوليو 12:00 UTC → 15:00 بتوقيت مصر (صيفي)
      final egypt = EgyptTime.fromUtc(DateTime.utc(2026, 7, 15, 12));
      expect(egypt.hour, 15);
    });

    test('حدود التوقيت الصيفي 2026: يبدأ آخر جمعة في أبريل', () {
      // آخر جمعة في أبريل 2026 هي 24 أبريل
      final before = EgyptTime.fromUtc(DateTime.utc(2026, 4, 23, 12));
      final after = EgyptTime.fromUtc(DateTime.utc(2026, 4, 24, 12));
      expect(before.hour, 14); // شتوي +2
      expect(after.hour, 15); // صيفي +3
    });

    test('الأيام المتبقية حتى الصلاحية', () {
      final now = DateTime(2026, 7, 15, 18, 30);
      expect(EgyptTime.daysUntil(now, DateTime(2026, 7, 20)), 5);
      expect(EgyptTime.daysUntil(now, DateTime(2026, 7, 15)), 0);
      expect(EgyptTime.daysUntil(now, DateTime(2026, 7, 10)), -5);
    });
  });
}
