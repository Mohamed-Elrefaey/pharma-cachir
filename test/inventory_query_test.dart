import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharma_cachir/data/daos/inventory_dao.dart';
import 'package:pharma_cachir/data/database/app_database.dart';
import 'package:pharma_cachir/data/database/tables.dart';

void main() {
  late AppDatabase db;
  final nowUtc = DateTime.utc(2026, 7, 15);
  // توقيت مصر المنطقي المقابل (صيفي +3)
  final egyptNow = DateTime(2026, 7, 15, 3);

  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<int> product(String name,
      {int stock = 0, int lowThreshold = 10, int cost = 500}) {
    return db.productsDao.createProduct(
      ProductsCompanion.insert(
        nameAr: name,
        barcode: 'B$name',
        productType: ProductType.withBarcode,
        salePriceP: 1000,
        costPriceP: Value(cost),
        lowStockThreshold: Value(lowThreshold),
        createdAt: nowUtc,
        updatedAt: nowUtc,
      ),
      initialQty: stock,
      now: nowUtc,
    );
  }

  test('فلتر «منخفض» يعرض المنتجات عند/تحت الحد فقط (وأكبر من صفر)', () async {
    await product('كتير', stock: 50, lowThreshold: 10);
    await product('منخفض', stock: 8, lowThreshold: 10);
    await product('نافد', stock: 0, lowThreshold: 10);

    final rows = await db.inventoryDao
        .watchInventory(filter: InventoryFilter.low, egyptNow: egyptNow)
        .first;
    expect(rows.map((r) => r.product.nameAr), ['منخفض']);
  });

  test('فلتر «نفد» يعرض ما رصيده صفر أو أقل', () async {
    await product('متوفر', stock: 5);
    await product('نافد', stock: 0);
    final id = await product('سالب', stock: 0);
    await db.inventoryDao.consumeStockFifo(
      productId: id,
      quantity: 3,
      movementType: StockMovementType.sale,
      now: nowUtc,
    );

    final rows = await db.inventoryDao
        .watchInventory(filter: InventoryFilter.out, egyptNow: egyptNow)
        .first;
    expect(rows.map((r) => r.product.nameAr).toSet(), {'نافد', 'سالب'});
  });

  test('فلتر «قارب الانتهاء» يعتمد دفعات خلال 30 يومًا', () async {
    final near = await product('قريب', stock: 0);
    final far = await product('بعيد', stock: 0);
    await db.inventoryDao.addStock(
      productId: near,
      quantity: 5,
      movementType: StockMovementType.goodsReceipt,
      now: nowUtc,
      expiryDate: DateTime.utc(2026, 8, 1), // خلال ~17 يومًا
    );
    await db.inventoryDao.addStock(
      productId: far,
      quantity: 5,
      movementType: StockMovementType.goodsReceipt,
      now: nowUtc,
      expiryDate: DateTime.utc(2027, 1, 1), // بعيد
    );

    final rows = await db.inventoryDao
        .watchInventory(filter: InventoryFilter.expiring, egyptNow: egyptNow)
        .first;
    expect(rows.map((r) => r.product.nameAr), ['قريب']);
    expect(rows.first.expiringSoonQty, 5);
  });

  test('ملخص المخزون: العدد وقيمة التكلفة الإجمالية', () async {
    await product('أ', stock: 10, cost: 500); // 5000
    await product('ب', stock: 4, cost: 250); // 1000

    final summary = await db.inventoryDao.watchSummary().first;
    expect(summary.totalProducts, 2);
    expect(summary.stockValueP, 6000);
  });

  test('تبويب الصلاحية يصنّف الدفعات في المجموعات الصحيحة', () async {
    final p = await product('دواء', stock: 0);
    // منتهية
    await db.inventoryDao.addStock(
        productId: p,
        quantity: 1,
        movementType: StockMovementType.goodsReceipt,
        now: nowUtc,
        expiryDate: DateTime.utc(2026, 7, 1));
    // خلال 7 أيام
    await db.inventoryDao.addStock(
        productId: p,
        quantity: 2,
        movementType: StockMovementType.goodsReceipt,
        now: nowUtc,
        expiryDate: DateTime.utc(2026, 7, 20));
    // خلال 30 يومًا
    await db.inventoryDao.addStock(
        productId: p,
        quantity: 3,
        movementType: StockMovementType.goodsReceipt,
        now: nowUtc,
        expiryDate: DateTime.utc(2026, 8, 10));

    final rows = await db.inventoryDao.watchExpiryBatches(egyptNow).first;
    final byBucket = {for (final r in rows) r.bucket: r.quantity};
    expect(byBucket[ExpiryBucket.expired], 1);
    expect(byBucket[ExpiryBucket.within7], 2);
    expect(byBucket[ExpiryBucket.within30], 3);
  });
}
