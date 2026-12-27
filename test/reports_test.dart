import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharma_pos/data/daos/sales_dao.dart';
import 'package:pharma_pos/data/daos/suppliers_dao.dart';
import 'package:pharma_pos/data/database/app_database.dart';
import 'package:pharma_pos/data/database/tables.dart';

void main() {
  late AppDatabase db;
  final now = DateTime.utc(2026, 7, 15, 10);

  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<int> product(String n) => db.productsDao.createProduct(
    ProductsCompanion.insert(
      nameAr: n,
      barcode: 'B$n',
      productType: ProductType.withBarcode,
      salePriceP: 1000,
      createdAt: now,
      updatedAt: now,
    ),
    initialQty: 100,
    now: now,
  );

  Future<int> shift() async => (await db.shiftsDao.openShift(
    cashierName: 'ك',
    openingCashP: 0,
    nowUtc: now,
    egyptNow: DateTime(2026, 7, 15, 13),
  )).id;

  test('ملخص المبيعات والبحث برقم الروشتة', () async {
    final sh = await shift();
    final p = await product('دواء');
    await db.salesDao.checkout(
      shiftId: sh,
      cashierName: 'ك',
      lines: [
        SaleLineInput(
          productId: p,
          productName: 'دواء',
          unitPriceP: 1000,
          quantity: 3,
        ),
      ],
      discountP: 200,
      prescriptionNumber: 'RX-77',
      nowUtc: now,
    );

    final summary = await db.reportsDao
        .watchSalesSummary(
          now.subtract(const Duration(hours: 1)),
          now.add(const Duration(hours: 1)),
        )
        .first;
    expect(summary.count, 1);
    expect(summary.totalP, 2800); // 3000 - 200
    expect(summary.discountP, 200);

    final byRx = await db.reportsDao.searchByPrescription('RX-77');
    expect(byRx.length, 1);
    expect(byRx.first.prescriptionNumber, 'RX-77');
  });

  test('تقرير الفترة يحسب المبيعات والمرتجعات والتالف', () async {
    final sh = await shift();
    final p = await product('دواء');
    final inv = await db.salesDao.checkout(
      shiftId: sh,
      cashierName: 'ك',
      lines: [
        SaleLineInput(
          productId: p,
          productName: 'دواء',
          unitPriceP: 1000,
          quantity: 10,
        ),
      ],
      nowUtc: now,
    );
    final lines = await db.salesDao.invoiceLinesOf(inv.id);
    await db.salesDao.createReturn(
      invoiceId: inv.id,
      shiftId: sh,
      cashierName: 'ك',
      items: [
        ReturnLineInput(
          invoiceLineId: lines.first.id,
          productId: p,
          productName: 'دواء',
          unitPriceP: 1000,
          quantity: 2,
        ),
      ],
      nowUtc: now,
    );
    // تالف 5 قطع
    await db.inventoryDao.adjustToQuantity(
      productId: p,
      newQuantity: 83, // 100 - 10 بيع - ... نضبط مباشرة
      movementType: StockMovementType.damage,
      now: now,
    );

    final from = now.subtract(const Duration(hours: 1));
    final to = now.add(const Duration(hours: 1));
    final report = await db.reportsDao.periodReport(from, to);
    expect(report.salesP, 10000);
    expect(report.salesCount, 1);
    expect(report.returnsP, 2000);
    expect(report.damageQty, greaterThan(0));
  });

  test('إجمالي ديون الموردين', () async {
    final s1 = await db.suppliersDao.addSupplier(
      SuppliersCompanion.insert(name: 'أ', createdAt: now),
    );
    final s2 = await db.suppliersDao.addSupplier(
      SuppliersCompanion.insert(name: 'ب', createdAt: now),
    );
    final p = await product('دواء');
    await db.suppliersDao.receiveGoods(
      supplierId: s1,
      items: [ReceiveItemInput(productId: p, quantity: 1, unitCostP: 10000)],
      nowUtc: now,
    );
    await db.suppliersDao.receiveGoods(
      supplierId: s2,
      items: [ReceiveItemInput(productId: p, quantity: 1, unitCostP: 10000)],
      nowUtc: now,
    );
    final total = await db.reportsDao.watchSupplierDebtTotal().first;
    expect(total, 20000); // 100ج + 100ج
  });
}
