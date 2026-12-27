import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharma_pos/data/daos/sales_dao.dart';
import 'package:pharma_pos/data/database/app_database.dart';
import 'package:pharma_pos/data/database/tables.dart';

void main() {
  late AppDatabase db;
  final nowUtc = DateTime.utc(2026, 7, 15, 1);
  final egyptNow = DateTime(2026, 7, 15, 4);

  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  Future<int> product(String name, {int stock = 100, int price = 1000}) {
    return db.productsDao.createProduct(
      ProductsCompanion.insert(
        nameAr: name,
        barcode: 'B$name',
        productType: ProductType.withBarcode,
        salePriceP: price,
        createdAt: nowUtc,
        updatedAt: nowUtc,
      ),
      initialQty: stock,
      now: nowUtc,
    );
  }

  Future<int> openShift() async {
    final shift = await db.shiftsDao.openShift(
      cashierName: 'أحمد',
      openingCashP: 10000,
      nowUtc: nowUtc,
      egyptNow: egyptNow,
    );
    return shift.id;
  }

  Future<int> stockOf(int id) async {
    final b = await (db.select(
      db.stockBalances,
    )..where((s) => s.productId.equals(id))).getSingle();
    return b.quantity;
  }

  test('الترقيم اليومي للورديات يبدأ من 1 ويتصاعد', () async {
    final s1 = await db.shiftsDao.openShift(
      cashierName: 'أ',
      openingCashP: 0,
      nowUtc: nowUtc,
      egyptNow: egyptNow,
    );
    await db.shiftsDao.closeShift(
      shiftId: s1.id,
      nowUtc: nowUtc.add(const Duration(hours: 1)),
    );
    final s2 = await db.shiftsDao.openShift(
      cashierName: 'ب',
      openingCashP: 0,
      nowUtc: nowUtc.add(const Duration(hours: 2)),
      egyptNow: egyptNow.add(const Duration(hours: 2)),
    );
    expect(s1.dailyNumber, 1);
    expect(s2.dailyNumber, 2);
  });

  test('الدفع ينشئ فاتورة برقم تسلسلي متصاعد ويخصم المخزون', () async {
    final shiftId = await openShift();
    final p = await product('دواء', stock: 20, price: 1500);

    final inv1 = await db.salesDao.checkout(
      shiftId: shiftId,
      cashierName: 'أحمد',
      lines: [
        SaleLineInput(
          productId: p,
          productName: 'دواء',
          unitPriceP: 1500,
          quantity: 3,
        ),
      ],
      nowUtc: nowUtc,
    );
    final inv2 = await db.salesDao.checkout(
      shiftId: shiftId,
      cashierName: 'أحمد',
      lines: [
        SaleLineInput(
          productId: p,
          productName: 'دواء',
          unitPriceP: 1500,
          quantity: 2,
        ),
      ],
      nowUtc: nowUtc,
    );

    expect(inv1.shiftSerial, 1);
    expect(inv2.shiftSerial, 2);
    expect(inv1.totalP, 4500);
    expect(await stockOf(p), 15); // 20 - 3 - 2

    // باركود فريد لكل فاتورة
    expect(inv1.barcode == inv2.barcode, isFalse);

    // دفعة نقدية مسجّلة
    final pay = await (db.select(
      db.payments,
    )..where((x) => x.invoiceId.equals(inv1.id))).getSingle();
    expect(pay.amountP, 4500);
  });

  test('الخصم بالجنيه يُطبَّق على الإجمالي', () async {
    final shiftId = await openShift();
    final p = await product('دواء', price: 1000);
    final inv = await db.salesDao.checkout(
      shiftId: shiftId,
      cashierName: 'أحمد',
      lines: [
        SaleLineInput(
          productId: p,
          productName: 'دواء',
          unitPriceP: 1000,
          quantity: 5,
        ),
      ],
      discountP: 700,
      nowUtc: nowUtc,
    );
    expect(inv.subtotalP, 5000);
    expect(inv.discountP, 700);
    expect(inv.totalP, 4300);
  });

  test('البيع بالسالب مسموح عند تجاوز المتاح', () async {
    final shiftId = await openShift();
    final p = await product('نادر', stock: 2, price: 1000);
    await db.salesDao.checkout(
      shiftId: shiftId,
      cashierName: 'أحمد',
      lines: [
        SaleLineInput(
          productId: p,
          productName: 'نادر',
          unitPriceP: 1000,
          quantity: 5,
        ),
      ],
      nowUtc: nowUtc,
    );
    expect(await stockOf(p), -3);
  });

  test('رقم الروشتة يُحفظ ويُبحث به', () async {
    final shiftId = await openShift();
    final p = await product('دواء');
    await db.salesDao.checkout(
      shiftId: shiftId,
      cashierName: 'أحمد',
      lines: [
        SaleLineInput(
          productId: p,
          productName: 'دواء',
          unitPriceP: 1000,
          quantity: 1,
        ),
      ],
      prescriptionNumber: 'RX-555',
      nowUtc: nowUtc,
    );
    final found = await db.salesDao.findInvoice(prescription: 'RX-555');
    expect(found, isNotNull);
    expect(found!.prescriptionNumber, 'RX-555');
  });

  test('التعليق ثم الاستئناف يعيد البنود ولا يخصم المخزون', () async {
    final shiftId = await openShift();
    final p = await product('دواء', stock: 10);

    final heldId = await db.salesDao.holdInvoice(
      shiftId: shiftId,
      cashierName: 'أحمد',
      lines: [
        SaleLineInput(
          productId: p,
          productName: 'دواء',
          unitPriceP: 1000,
          quantity: 4,
        ),
      ],
      nowUtc: nowUtc,
    );
    expect(await stockOf(p), 10); // لا خصم عند التعليق

    final held = await db.salesDao.watchHeldInvoices().first;
    expect(held.length, 1);

    final lines = await db.salesDao.loadAndRemoveHeld(heldId);
    expect(lines.single.quantity, 4);
    // اختفت من المعلّقة بعد الاستئناف
    expect((await db.salesDao.watchHeldInvoices().first).isEmpty, isTrue);
  });

  test('المرتجع ينشئ مستندًا ويعيد الكمية للمخزون', () async {
    final shiftId = await openShift();
    final p = await product('دواء', stock: 10, price: 1000);
    final inv = await db.salesDao.checkout(
      shiftId: shiftId,
      cashierName: 'أحمد',
      lines: [
        SaleLineInput(
          productId: p,
          productName: 'دواء',
          unitPriceP: 1000,
          quantity: 6,
        ),
      ],
      nowUtc: nowUtc,
    );
    expect(await stockOf(p), 4);

    final lines = await db.salesDao.invoiceLinesOf(inv.id);
    await db.salesDao.createReturn(
      invoiceId: inv.id,
      shiftId: shiftId,
      cashierName: 'أحمد',
      items: [
        ReturnLineInput(
          invoiceLineId: lines.first.id,
          productId: p,
          productName: 'دواء',
          unitPriceP: 1000,
          quantity: 2,
        ),
      ],
      nowUtc: nowUtc,
    );
    expect(await stockOf(p), 6); // 4 + 2 مرتجع
  });

  test('تقرير Z: المبيعات والمرتجعات والمتوقع بالدرج', () async {
    final shiftId = await openShift(); // رأس مال 10000
    final p = await product('دواء', stock: 50, price: 1000);
    final inv = await db.salesDao.checkout(
      shiftId: shiftId,
      cashierName: 'أحمد',
      lines: [
        SaleLineInput(
          productId: p,
          productName: 'دواء',
          unitPriceP: 1000,
          quantity: 10,
        ),
      ],
      nowUtc: nowUtc,
    );
    final lines = await db.salesDao.invoiceLinesOf(inv.id);
    await db.salesDao.createReturn(
      invoiceId: inv.id,
      shiftId: shiftId,
      cashierName: 'أحمد',
      items: [
        ReturnLineInput(
          invoiceLineId: lines.first.id,
          productId: p,
          productName: 'دواء',
          unitPriceP: 1000,
          quantity: 1,
        ),
      ],
      nowUtc: nowUtc,
    );

    final z = await db.shiftsDao.buildZReport(shiftId);
    expect(z.salesTotalP, 10000);
    expect(z.invoiceCount, 1);
    expect(z.returnsTotalP, 1000);
    // المتوقع = 10000 رأس مال + 10000 مبيعات - 1000 مرتجع - 0 درج
    expect(z.expectedCashP, 19000);
  });
}
