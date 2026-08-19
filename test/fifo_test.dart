import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharma_cachir/data/database/app_database.dart';
import 'package:pharma_cachir/data/database/tables.dart';

void main() {
  late AppDatabase db;
  final now = DateTime.utc(2026, 7, 15);

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() => db.close());

  Future<int> makeProduct({int stock = 0}) async {
    return db.productsDao.createProduct(
      ProductsCompanion.insert(
        nameAr: 'دواء اختبار',
        barcode: 'B${DateTime.now().microsecondsSinceEpoch}',
        productType: ProductType.withBarcode,
        salePriceP: 1000,
        createdAt: now,
        updatedAt: now,
      ),
      initialQty: stock,
      now: now,
    );
  }

  test('FIFO يخصم من الدفعة الأقرب انتهاءً أولًا وتختفي عند نفادها', () async {
    final id = await makeProduct();
    // دفعتان: الأولى تنتهي أقرب (10 قطع)، الثانية أبعد (10 قطع)
    await db.inventoryDao.addStock(
      productId: id,
      quantity: 10,
      movementType: StockMovementType.goodsReceipt,
      now: now,
      expiryDate: DateTime.utc(2026, 8, 1),
    );
    await db.inventoryDao.addStock(
      productId: id,
      quantity: 10,
      movementType: StockMovementType.goodsReceipt,
      now: now,
      expiryDate: DateTime.utc(2026, 12, 1),
    );

    // نبيع 12 → تُستهلك الدفعة الأقرب كاملة (10) + 2 من الأبعد
    await db.inventoryDao.consumeStockFifo(
      productId: id,
      quantity: 12,
      movementType: StockMovementType.sale,
      now: now,
    );

    final batches = await (db.select(db.productBatches)
          ..where((b) => b.productId.equals(id))
          ..orderBy([(b) => OrderingTerm.asc(b.expiryDate)]))
        .get();

    // الدفعة الأقرب اختفت، بقيت واحدة بها 8
    expect(batches.length, 1);
    expect(batches.first.expiryDate.toUtc(), DateTime.utc(2026, 12, 1));
    expect(batches.first.quantity, 8);

    final balance = await (db.select(db.stockBalances)
          ..where((b) => b.productId.equals(id)))
        .getSingle();
    expect(balance.quantity, 8);
  });

  test('البيع بالسالب: خصم يتجاوز المتاح يجعل الرصيد سالبًا', () async {
    final id = await makeProduct(stock: 3);
    await db.inventoryDao.consumeStockFifo(
      productId: id,
      quantity: 5,
      movementType: StockMovementType.sale,
      now: now,
    );
    final balance = await (db.select(db.stockBalances)
          ..where((b) => b.productId.equals(id)))
        .getSingle();
    expect(balance.quantity, -2);
  });

  test('المرتجع يعيد الكمية للمخزون', () async {
    final id = await makeProduct(stock: 10);
    await db.inventoryDao.consumeStockFifo(
      productId: id,
      quantity: 4,
      movementType: StockMovementType.sale,
      now: now,
    );
    await db.inventoryDao.addStock(
      productId: id,
      quantity: 4,
      movementType: StockMovementType.saleReturn,
      now: now,
    );
    final balance = await (db.select(db.stockBalances)
          ..where((b) => b.productId.equals(id)))
        .getSingle();
    expect(balance.quantity, 10);
  });

  test('تالف الدفعة يخصمها من الرصيد ويحذفها', () async {
    final id = await makeProduct();
    await db.inventoryDao.addStock(
      productId: id,
      quantity: 15,
      movementType: StockMovementType.goodsReceipt,
      now: now,
      expiryDate: DateTime.utc(2026, 8, 1),
    );
    final batch = await (db.select(db.productBatches)
          ..where((b) => b.productId.equals(id)))
        .getSingle();

    await db.inventoryDao.writeOffBatch(batchId: batch.id, now: now);

    final batches = await (db.select(db.productBatches)
          ..where((b) => b.productId.equals(id)))
        .get();
    expect(batches, isEmpty);
    final balance = await (db.select(db.stockBalances)
          ..where((b) => b.productId.equals(id)))
        .getSingle();
    expect(balance.quantity, 0);
  });

  test('تعديل السعر يسجّل في سجل الأسعار', () async {
    final id = await makeProduct();
    await db.productsDao.updateSalePrice(id, 1500, now: now);
    await db.productsDao.updateSalePrice(id, 2000, now: now);

    final history = await (db.select(db.priceHistory)
          ..where((h) => h.productId.equals(id)))
        .get();
    expect(history.length, 2);
    expect(history.first.oldPriceP, 1000);
    expect(history.first.newPriceP, 1500);
    expect(history.last.newPriceP, 2000);
  });
}
