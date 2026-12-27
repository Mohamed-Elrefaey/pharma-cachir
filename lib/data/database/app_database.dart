import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../core/security/pin_hasher.dart';
import '../daos/inventory_dao.dart';
import '../daos/products_dao.dart';
import '../daos/reports_dao.dart';
import '../daos/sales_dao.dart';
import '../daos/shifts_dao.dart';
import '../daos/suppliers_dao.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// مفاتيح الإعدادات المعتمدة في جدول app_settings
abstract final class SettingKeys {
  static const pharmacyName = 'pharmacy_name';
  static const pharmacyAddress = 'pharmacy_address';
  static const pharmacyPhone = 'pharmacy_phone';
  static const commercialRegister = 'commercial_register';
  static const logoPath = 'logo_path';

  /// إزاحة الساعة اليدوية بالمللي ثانية عن ساعة الجهاز
  static const clockOffsetMs = 'clock_offset_ms';

  /// '1' مفعّل / '0' متوقف — تحذيرات نقص الكمية عند البيع
  static const lowStockWarnings = 'low_stock_warnings';

  static const invoicePrinter = 'invoice_printer';
  static const labelPrinter = 'label_printer';

  /// نسبة عرض قسم الفاتورة في شاشة الكاشير + حالة طي قسم المنتجات
  static const cashierSplitRatio = 'cashier_split_ratio';
  static const cashierProductsCollapsed = 'cashier_products_collapsed';
}

@DriftDatabase(
  tables: [
    Products,
    StockBalances,
    ProductBatches,
    StockMovements,
    Invoices,
    InvoiceLines,
    Payments,
    Returns,
    ReturnItems,
    Shifts,
    Suppliers,
    SupplierPayments,
    PurchaseOrders,
    PoItems,
    GoodsReceipts,
    GrItems,
    Stocktakes,
    StocktakeItems,
    PriceHistory,
    Users,
    AppSettings,
    AuditLog,
    BarcodeCounters,
  ],
  daos: [
    ProductsDao,
    InventoryDao,
    SalesDao,
    ShiftsDao,
    SuppliersDao,
    ReportsDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _seed();
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// البذور الأولية عند أول تشغيل
  Future<void> _seed() async {
    await into(users).insert(
      UsersCompanion.insert(
        name: 'المدير',
        role: UserRole.owner,
        pinHash: Value(PinHasher.hash('1234')),
      ),
    );

    final defaults = <String, String>{
      SettingKeys.pharmacyName: 'صيدليتي',
      SettingKeys.pharmacyAddress: '',
      SettingKeys.pharmacyPhone: '',
      SettingKeys.commercialRegister: '',
      SettingKeys.clockOffsetMs: '0',
      SettingKeys.lowStockWarnings: '1',
      SettingKeys.cashierSplitRatio: '0.42',
      SettingKeys.cashierProductsCollapsed: '0',
    };
    for (final e in defaults.entries) {
      await into(
        appSettings,
      ).insert(AppSettingsCompanion.insert(key: e.key, value: e.value));
    }

    // عدّاد الأكواد الداخلية (بادئة 200)
    await into(barcodeCounters).insert(
      BarcodeCountersCompanion.insert(counterKey: 'internal_product_code'),
    );
    // عدّاد باركود الفواتير
    await into(
      barcodeCounters,
    ).insert(BarcodeCountersCompanion.insert(counterKey: 'invoice_barcode'));
  }

  // -------------------------------------------------------------------------
  // الإعدادات
  // -------------------------------------------------------------------------

  Future<String?> getSetting(String key) async {
    final row = await (select(
      appSettings,
    )..where((s) => s.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Stream<String?> watchSetting(String key) {
    return (select(appSettings)..where((s) => s.key.equals(key)))
        .watchSingleOrNull()
        .map((row) => row?.value);
  }

  Future<void> setSetting(String key, String value) {
    return into(appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(key: key, value: value),
    );
  }

  // -------------------------------------------------------------------------
  // العدّادات — تُستدعى داخل معاملة لضمان عدم تكرار الأكواد
  // -------------------------------------------------------------------------

  Future<int> nextCounterValue(String counterKey) async {
    return transaction(() async {
      final row = await (select(
        barcodeCounters,
      )..where((c) => c.counterKey.equals(counterKey))).getSingleOrNull();
      final current = row?.nextValue ?? 1;
      await into(barcodeCounters).insertOnConflictUpdate(
        BarcodeCountersCompanion(
          counterKey: Value(counterKey),
          nextValue: Value(current + 1),
        ),
      );
      return current;
    });
  }

  // -------------------------------------------------------------------------
  // المستخدمون
  // -------------------------------------------------------------------------

  Future<bool> verifyOwnerPin(String pin) async {
    final owner =
        await (select(users)
              ..where((u) => u.role.equalsValue(UserRole.owner) & u.isActive))
            .getSingleOrNull();
    if (owner?.pinHash == null) return false;
    return owner!.pinHash == PinHasher.hash(pin);
  }

  Future<void> changeOwnerPin(String newPin) async {
    await (update(users)..where((u) => u.role.equalsValue(UserRole.owner)))
        .write(UsersCompanion(pinHash: Value(PinHasher.hash(newPin))));
  }

  // -------------------------------------------------------------------------
  // النسخ الاحتياطي وإعادة الضبط
  // -------------------------------------------------------------------------

  /// مسار ملف قاعدة البيانات الحيّة (main)
  Future<String?> databaseFilePath() async {
    final rows = await customSelect('PRAGMA database_list').get();
    for (final row in rows) {
      if (row.data['name'] == 'main') return row.data['file'] as String?;
    }
    return null;
  }

  /// نسخة احتياطية نظيفة دون تعطيل الملف الحيّ (VACUUM INTO)
  Future<void> backupTo(String path) async {
    await customStatement("VACUUM INTO ?", [path]);
  }

  /// إعادة ضبط شاملة — حذف كل البيانات وإعادة البذور (بتأكيد مزدوج في الواجهة)
  Future<void> resetAllData() async {
    await transaction(() async {
      // الحذف بترتيب يحترم المفاتيح الأجنبية
      final tables = <TableInfo>[
        returnItems,
        returns,
        payments,
        invoiceLines,
        invoices,
        grItems,
        goodsReceipts,
        poItems,
        purchaseOrders,
        supplierPayments,
        stocktakeItems,
        stocktakes,
        priceHistory,
        stockMovements,
        productBatches,
        stockBalances,
        products,
        suppliers,
        shifts,
        auditLog,
      ];
      for (final table in tables) {
        await delete(table).go();
      }
      await delete(barcodeCounters).go();
      await into(barcodeCounters).insert(
        BarcodeCountersCompanion.insert(counterKey: 'internal_product_code'),
      );
      await into(
        barcodeCounters,
      ).insert(BarcodeCountersCompanion.insert(counterKey: 'invoice_barcode'));
    });
  }

  static QueryExecutor _openConnection() {
    // قاعدة البيانات تعمل على Isolate خلفي للحفاظ على سلاسة الواجهة
    return driftDatabase(
      name: 'pharma_pos',
      native: const DriftNativeOptions(shareAcrossIsolates: true),
    );
  }
}
