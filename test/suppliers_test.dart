import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharma_pos/data/daos/suppliers_dao.dart';
import 'package:pharma_pos/data/database/app_database.dart';
import 'package:pharma_pos/data/database/tables.dart';

void main() {
  late AppDatabase db;
  final now = DateTime.utc(2026, 7, 15);

  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<int> product(String name) {
    return db.productsDao.createProduct(
      ProductsCompanion.insert(
        nameAr: name,
        barcode: 'B$name',
        productType: ProductType.withBarcode,
        salePriceP: 1000,
        createdAt: now,
        updatedAt: now,
      ),
      now: now,
    );
  }

  Future<int> supplier(String name) {
    return db.suppliersDao.addSupplier(
      SuppliersCompanion.insert(name: name, createdAt: now),
    );
  }

  Future<int> creditOf(int id) async {
    final s = await (db.select(
      db.suppliers,
    )..where((x) => x.id.equals(id))).getSingle();
    return s.creditBalanceP;
  }

  Future<int> stockOf(int id) async {
    final b = await (db.select(
      db.stockBalances,
    )..where((s) => s.productId.equals(id))).getSingle();
    return b.quantity;
  }

  test(
    'استلام طلبية جزئيًا يغيّر الحالة إلى «مستلمة جزئيًا» ويحدّث المخزون بالمستلم فقط',
    () async {
      final sup = await supplier('مورد أ');
      final p1 = await product('دواء1');
      final p2 = await product('دواء2');

      final poId = await db.suppliersDao.createPurchaseOrder(
        supplierId: sup,
        items: [
          PoItemInput(productId: p1, quantityOrdered: 10),
          PoItemInput(productId: p2, quantityOrdered: 5),
        ],
        nowUtc: now,
      );

      final poItemViews = await db.suppliersDao.poItemsOf(poId);
      final item1 = poItemViews.firstWhere((v) => v.item.productId == p1);

      // استلام 4 من أصل 10 للصنف الأول فقط
      await db.suppliersDao.receiveGoods(
        purchaseOrderId: poId,
        items: [
          ReceiveItemInput(poItemId: item1.item.id, productId: p1, quantity: 4),
        ],
        nowUtc: now,
      );

      final po = await (db.select(
        db.purchaseOrders,
      )..where((p) => p.id.equals(poId))).getSingle();
      expect(po.status, PurchaseOrderStatus.partiallyReceived);
      expect(await stockOf(p1), 4);
      expect(await stockOf(p2), 0);

      // إكمال الاستلام → مستلمة بالكامل
      final refreshed = await db.suppliersDao.poItemsOf(poId);
      await db.suppliersDao.receiveGoods(
        purchaseOrderId: poId,
        items: [
          ReceiveItemInput(
            poItemId: refreshed
                .firstWhere((v) => v.item.productId == p1)
                .item
                .id,
            productId: p1,
            quantity: 6,
          ),
          ReceiveItemInput(
            poItemId: refreshed
                .firstWhere((v) => v.item.productId == p2)
                .item
                .id,
            productId: p2,
            quantity: 5,
          ),
        ],
        nowUtc: now,
      );
      final po2 = await (db.select(
        db.purchaseOrders,
      )..where((p) => p.id.equals(poId))).getSingle();
      expect(po2.status, PurchaseOrderStatus.received);
      expect(await stockOf(p1), 10);
    },
  );

  test('استلام بتكلفة 500 يضيف 500 لرصيد الآجل للمورد (معيار #4)', () async {
    final sup = await supplier('مورد ب');
    final p = await product('دواء');
    await db.suppliersDao.receiveGoods(
      supplierId: sup,
      items: [
        ReceiveItemInput(productId: p, quantity: 5, unitCostP: 10000), // 5×100ج
      ],
      nowUtc: now,
    );
    expect(await creditOf(sup), 50000); // 500 ج.م
  });

  test('تسجيل دفعة 200 يخصم من الرصيد ويُسجّل في الحركات (معيار #5)', () async {
    final sup = await supplier('مورد ج');
    final p = await product('دواء');
    await db.suppliersDao.receiveGoods(
      supplierId: sup,
      items: [ReceiveItemInput(productId: p, quantity: 1, unitCostP: 50000)],
      nowUtc: now,
    );
    expect(await creditOf(sup), 50000);

    await db.suppliersDao.recordPayment(
      supplierId: sup,
      amountP: 20000,
      nowUtc: now,
    ); // 200 ج.م
    expect(await creditOf(sup), 30000);

    final payments = await db.suppliersDao.watchPayments(sup).first;
    expect(payments.length, 1);
    expect(payments.first.amountP, 20000);
  });

  test('الاستلام يسجّل دفعة صلاحية عند تمرير تاريخ', () async {
    final sup = await supplier('مورد د');
    final p = await product('دواء');
    await db.suppliersDao.receiveGoods(
      supplierId: sup,
      items: [
        ReceiveItemInput(
          productId: p,
          quantity: 8,
          unitCostP: 1000,
          expiryDate: DateTime.utc(2027, 1, 1),
        ),
      ],
      nowUtc: now,
    );
    final batches = await (db.select(
      db.productBatches,
    )..where((b) => b.productId.equals(p))).get();
    expect(batches.length, 1);
    expect(batches.first.quantity, 8);
  });

  test('حذف مورد عليه دين مرفوض', () async {
    final sup = await supplier('مورد هـ');
    final p = await product('دواء');
    await db.suppliersDao.receiveGoods(
      supplierId: sup,
      items: [ReceiveItemInput(productId: p, quantity: 1, unitCostP: 1000)],
      nowUtc: now,
    );
    expect(await db.suppliersDao.deleteSupplier(sup), isFalse);
  });
}
