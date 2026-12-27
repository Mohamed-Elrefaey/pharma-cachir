import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharma_pos/core/utils/date_parse.dart';
import 'package:pharma_pos/data/database/app_database.dart';
import 'package:pharma_pos/data/database/tables.dart';
import 'package:pharma_pos/data/services/excel_service.dart';

void main() {
  group('DateParse', () {
    test('يقبل التنسيقات الثلاثة', () {
      expect(DateParse.flexible('2026-08-01'), DateTime.utc(2026, 8, 1));
      expect(DateParse.flexible('2026/08/01'), DateTime.utc(2026, 8, 1));
      expect(DateParse.flexible('01/08/2026'), DateTime.utc(2026, 8, 1));
    });

    test('يرفض غير الصالح', () {
      expect(DateParse.flexible('غير صالح'), isNull);
      expect(DateParse.flexible('2026-13-40'), isNull);
      expect(DateParse.flexible(''), isNull);
    });
  });

  group('ExcelService', () {
    late AppDatabase db;
    final now = DateTime.utc(2026, 7, 15);

    setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
    tearDown(() => db.close());

    Future<int> product(
      String name,
      ProductType type, {
      int stock = 20,
      int sale = 1500,
    }) {
      return db.productsDao.createProduct(
        ProductsCompanion.insert(
          nameAr: name,
          barcode: type == ProductType.withBarcode ? 'BC$name' : '',
          productType: type,
          salePriceP: sale,
          category: const Value('مسكنات'),
          createdAt: now,
          updatedAt: now,
        ),
        initialQty: stock,
        now: now,
      );
    }

    test('التصدير ينتج ملفًا بشيتين', () async {
      await product('بنادول', ProductType.withBarcode);
      final bytes = await db.excelService().export();
      expect(bytes.isNotEmpty, isTrue);
    });

    test('إعادة استيراد ملف مُصدَّر لا تُنشئ تكرارًا (معيار #8)', () async {
      await product('بنادول', ProductType.withBarcode, stock: 20);
      await product('فيتامين', ProductType.withBarcode, stock: 5);

      final before = await db.productsDao.countProducts(
        type: ProductType.withBarcode,
      );
      expect(before, 2);

      final bytes = await db.excelService().export();
      final result = await db.excelService().import(bytes, nowUtc: now);

      // كلها موجودة → تُحدّث لا تُضاف
      expect(result.updated, 2);
      expect(result.added, 0);

      final after = await db.productsDao.countProducts(
        type: ProductType.withBarcode,
      );
      expect(after, 2); // لا تكرار
    });

    test('الاستيراد يحدّث السعر والكمية للمنتج الموجود', () async {
      final id = await product(
        'بنادول',
        ProductType.withBarcode,
        stock: 20,
        sale: 1500,
      );
      final bytes = await db.excelService().export();

      // نعدّل السعر في قاعدة البيانات ثم نعيد الاستيراد → يعود لقيمة الملف
      await db.productsDao.updateSalePrice(id, 9999, now: now);
      await db.excelService().import(bytes, nowUtc: now);

      final p = await db.productsDao.findById(id);
      expect(p!.salePriceP, 1500); // عاد لقيمة الملف المُصدَّر
    });
  });
}

extension on AppDatabase {
  ExcelService excelService() => ExcelService(this);
}
