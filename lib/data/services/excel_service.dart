import 'package:drift/drift.dart';
import 'package:excel/excel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/time/app_clock.dart';
import '../../core/utils/date_parse.dart';
import '../../core/utils/money.dart';
import '../../core/services/internal_code_generator.dart';
import '../database/app_database.dart';
import '../database/tables.dart';

class ImportResult {
  ImportResult({this.added = 0, this.updated = 0, this.skipped = 0});
  int added;
  int updated;
  int skipped;

  @override
  String toString() => 'أُضيف: $added — حُدّث: $updated — تخطّي: $skipped';
}

/// تصدير/استيراد المنتجات إلى/من إكسل بشيتين (XLS-01..04)
class ExcelService {
  ExcelService(this.db);

  final AppDatabase db;

  static const _sheetBarcode = 'المنتجات بباركود';
  static const _sheetNoBarcode = 'المنتجات بدون باركود';

  static const _headers = [
    'الصنف',
    'الاسم بالإنجليزية',
    'الباركود/الكود',
    'المجموعة',
    'الشركة المصنّعة',
    'المورد',
    'سعر الشراء',
    'سعر البيع',
    'الكمية',
    'حد الطلب المنخفض',
    'عدد القطع في الكرتونة',
    'تاريخ الصلاحية',
  ];

  // -------------------------------------------------------------------------
  // التصدير
  // -------------------------------------------------------------------------

  Future<Uint8List> export() async {
    final excel = Excel.createExcel();
    // حذف الشيت الافتراضي
    final defaultSheet = excel.getDefaultSheet();
    if (defaultSheet != null) excel.delete(defaultSheet);

    final supplierNames = await _supplierNamesById();

    await _fillSheet(
      excel[_sheetBarcode],
      ProductType.withBarcode,
      supplierNames,
    );
    await _fillSheet(
      excel[_sheetNoBarcode],
      ProductType.withoutBarcode,
      supplierNames,
    );

    final bytes = excel.save();
    return Uint8List.fromList(bytes ?? []);
  }

  Future<void> _fillSheet(
    Sheet sheet,
    ProductType type,
    Map<int, String> supplierNames,
  ) async {
    sheet.appendRow(_headers.map((h) => TextCellValue(h)).toList());

    final rows = await db.productsDao.allByType(type);
    for (final row in rows) {
      final p = row.product;
      final expiry = await db.productsDao.nearestExpiryOf(p.id);
      sheet.appendRow([
        TextCellValue(p.nameAr),
        TextCellValue(p.nameEn ?? ''),
        TextCellValue(p.barcode),
        TextCellValue(p.category ?? ''),
        TextCellValue(p.manufacturer ?? ''),
        TextCellValue(
          p.defaultSupplierId != null
              ? (supplierNames[p.defaultSupplierId] ?? '')
              : '',
        ),
        TextCellValue(Money.formatBare(p.costPriceP)),
        TextCellValue(Money.formatBare(p.salePriceP)),
        IntCellValue(row.stock),
        IntCellValue(p.lowStockThreshold),
        p.piecesPerCarton != null
            ? IntCellValue(p.piecesPerCarton!)
            : TextCellValue(''),
        TextCellValue(expiry != null ? DateParse.format(expiry) : ''),
      ]);
    }
  }

  // -------------------------------------------------------------------------
  // الاستيراد
  // -------------------------------------------------------------------------

  Future<ImportResult> import(
    Uint8List bytes, {
    required DateTime nowUtc,
  }) async {
    final excel = Excel.decodeBytes(bytes);
    final result = ImportResult();
    final supplierIds = await _supplierIdsByName();

    for (final entry in excel.tables.entries) {
      final type = entry.key == _sheetNoBarcode
          ? ProductType.withoutBarcode
          : ProductType.withBarcode;
      final rows = entry.value.rows;
      for (var i = 1; i < rows.length; i++) {
        // تخطّي الترويسة (i=0)
        await _importRow(rows[i], type, supplierIds, nowUtc, result);
      }
    }
    return result;
  }

  Future<void> _importRow(
    List<Data?> row,
    ProductType type,
    Map<String, int> supplierIds,
    DateTime nowUtc,
    ImportResult result,
  ) async {
    final nameAr = _str(row, 0);
    var code = _str(row, 2);

    // صف فارغ
    if (nameAr.isEmpty && code.isEmpty) return;
    if (nameAr.isEmpty) {
      result.skipped++;
      return;
    }

    final nameEn = _str(row, 1);
    final category = _str(row, 3);
    final manufacturer = _str(row, 4);
    final supplierName = _str(row, 5);
    final costP = Money.parseToPiasters(_str(row, 6)) ?? 0;
    final saleP = Money.parseToPiasters(_str(row, 7));
    final qty = int.tryParse(_str(row, 8)) ?? 0;
    final lowThreshold = int.tryParse(_str(row, 9)) ?? 10;
    final pieces = int.tryParse(_str(row, 10));
    final expiry = DateParse.flexible(_str(row, 11));

    if (saleP == null) {
      result.skipped++;
      return;
    }

    // كود داخلي مولّد للمنتجات بدون باركود عند غياب الكود
    if (code.isEmpty) {
      if (type == ProductType.withBarcode) {
        result.skipped++;
        return;
      }
      code = await InternalCodeGenerator.next(db);
    }

    final supplierId = supplierName.isEmpty ? null : supplierIds[supplierName];

    final existing = await db.productsDao.findByBarcode(code);

    if (existing == null) {
      // منتج جديد — الكمية الأولية والدفعة عبر مسار الإنشاء (بلا تكرار)
      await db.productsDao.createProduct(
        ProductsCompanion.insert(
          nameAr: nameAr,
          nameEn: Value(nameEn.isEmpty ? null : nameEn),
          barcode: code,
          productType: type,
          costPriceP: Value(costP),
          salePriceP: saleP,
          category: Value(category.isEmpty ? null : category),
          manufacturer: Value(manufacturer.isEmpty ? null : manufacturer),
          defaultSupplierId: Value(supplierId),
          lowStockThreshold: Value(lowThreshold),
          piecesPerCarton: Value(pieces),
          createdAt: nowUtc,
          updatedAt: nowUtc,
        ),
        initialQty: qty,
        initialExpiry: expiry,
        now: nowUtc,
      );
      result.added++;
    } else {
      // موجود — تحديث الحقول فقط؛ لا نضيف دفعات لتفادي التكرار عند إعادة الاستيراد
      await db.productsDao.updateSalePrice(existing.id, saleP, now: nowUtc);
      await (db.update(
        db.products,
      )..where((p) => p.id.equals(existing.id))).write(
        ProductsCompanion(
          nameAr: Value(nameAr),
          nameEn: Value(nameEn.isEmpty ? null : nameEn),
          costPriceP: Value(costP),
          category: Value(category.isEmpty ? null : category),
          manufacturer: Value(manufacturer.isEmpty ? null : manufacturer),
          defaultSupplierId: Value(supplierId),
          lowStockThreshold: Value(lowThreshold),
          piecesPerCarton: Value(pieces),
          updatedAt: Value(nowUtc),
        ),
      );
      // ضبط الرصيد إلى القيمة الواردة (idempotent — لا حركة إن تطابق)
      await db.inventoryDao.adjustToQuantity(
        productId: existing.id,
        newQuantity: qty,
        movementType: StockMovementType.manualAdjustment,
        now: nowUtc,
        note: 'استيراد إكسل',
      );
      result.updated++;
    }
  }

  // -------------------------------------------------------------------------

  String _str(List<Data?> row, int i) {
    if (i >= row.length) return '';
    final value = row[i]?.value;
    if (value == null) return '';
    if (value is TextCellValue) {
      return value.value.text?.trim() ?? '';
    }
    if (value is IntCellValue) return value.value.toString();
    if (value is DoubleCellValue) {
      final d = value.value;
      return d == d.roundToDouble() ? d.toInt().toString() : d.toString();
    }
    if (value is DateCellValue) {
      return DateParse.format(DateTime.utc(value.year, value.month, value.day));
    }
    return value.toString().trim();
  }

  Future<Map<int, String>> _supplierNamesById() async {
    final list = await db.select(db.suppliers).get();
    return {for (final s in list) s.id: s.name};
  }

  Future<Map<String, int>> _supplierIdsByName() async {
    final list = await db.select(db.suppliers).get();
    return {for (final s in list) s.name: s.id};
  }
}

final excelServiceProvider = Provider<ExcelService>((ref) {
  return ExcelService(ref.watch(databaseProvider));
});
