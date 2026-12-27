import 'dart:math';

import 'package:drift/drift.dart';

import '../../core/services/internal_code_generator.dart';
import '../../core/time/egypt_time.dart';
import '../daos/sales_dao.dart';
import '../daos/suppliers_dao.dart';
import '../database/app_database.dart';
import '../database/tables.dart';

/// بيانات وهمية للتجربة: موردون، منتجات، طلبيات، استلام، ورديات ومبيعات
/// لآخر 14 يومًا. تمر كلها عبر الـ DAOs لتبقى الأرصدة والحركات متسقة.
abstract final class DemoDataSeeder {
  static Future<void> seed(AppDatabase db, {required DateTime nowUtc}) async {
    final rnd = Random(42);
    final start = nowUtc.subtract(const Duration(days: 15));

    // ---------------------------------------------------------------- موردون
    const supplierData = [
      ('شركة ابن سينا فارما', '01001234567', 'القاهرة - مدينة نصر'),
      ('المتحدة للصيادلة', '01112345678', 'الجيزة - الدقي'),
      ('فارما أوفرسيز', '01223456789', 'الإسكندرية - سموحة'),
      ('رامكو فارم', '01098765432', 'القاهرة - المعادي'),
    ];
    final supplierIds = <int>[];
    for (final s in supplierData) {
      supplierIds.add(
        await db.suppliersDao.addSupplier(
          SuppliersCompanion.insert(
            name: s.$1,
            phone: Value(s.$2),
            address: Value(s.$3),
            createdAt: start,
          ),
        ),
      );
    }

    // --------------------------------------------------------------- منتجات
    // (اسم عربي، اسم إنجليزي، فئة، شركة، تكلفة ج، بيع ج، كمية، شهور صلاحية)
    const productData = [
      (
        'بانادول أدفانس 500 مجم',
        'Panadol Advance',
        'مسكنات',
        'GSK',
        38,
        45,
        120,
        18,
      ),
      ('بانادول إكسترا', 'Panadol Extra', 'مسكنات', 'GSK', 42, 50, 90, 20),
      ('كتافلام 50 مجم', 'Cataflam 50mg', 'مسكنات', 'Novartis', 52, 62, 60, 14),
      ('بروفين 400 مجم', 'Brufen 400mg', 'مسكنات', 'Abbott', 30, 36, 80, 16),
      ('أوجمنتين 1 جم', 'Augmentin 1g', 'مضادات حيوية', 'GSK', 95, 112, 40, 12),
      (
        'زيثروماكس 500 مجم',
        'Zithromax 500mg',
        'مضادات حيوية',
        'Pfizer',
        120,
        140,
        25,
        10,
      ),
      (
        'فلاجيل 500 مجم',
        'Flagyl 500mg',
        'مضادات حيوية',
        'Sanofi',
        22,
        27,
        50,
        24,
      ),
      ('كونكور 5 مجم', 'Concor 5mg', 'قلب وضغط', 'Merck', 60, 72, 45, 20),
      ('نورفاسك 5 مجم', 'Norvasc 5mg', 'قلب وضغط', 'Pfizer', 85, 98, 30, 18),
      ('جلوكوفاج 850 مجم', 'Glucophage 850mg', 'سكر', 'Merck', 28, 34, 70, 22),
      ('أماريل 2 مجم', 'Amaryl 2mg', 'سكر', 'Sanofi', 70, 82, 8, 15),
      (
        'نيكسيوم 40 مجم',
        'Nexium 40mg',
        'جهاز هضمي',
        'AstraZeneca',
        150,
        175,
        20,
        12,
      ),
      ('موتيليوم', 'Motilium', 'جهاز هضمي', 'Janssen', 35, 42, 5, 2),
      ('كلاريتين 10 مجم', 'Claritine 10mg', 'حساسية', 'Bayer', 40, 48, 55, 20),
      ('تلفاست 180 مجم', 'Telfast 180mg', 'حساسية', 'Sanofi', 75, 88, 3, 1),
      ('سنترم فيتامينات', 'Centrum', 'فيتامينات', 'Pfizer', 220, 260, 15, 24),
      (
        'فيتامين سي 1000 فوار',
        'Vitamin C 1000',
        'فيتامينات',
        'Bayer',
        55,
        65,
        60,
        18,
      ),
      (
        'أوتريفين بخاخ أطفال',
        'Otrivin Kids',
        'برد وأنفلونزا',
        'GSK',
        32,
        38,
        40,
        20,
      ),
      ('كومتركس', 'Comtrex', 'برد وأنفلونزا', 'BMS', 24, 29, 100, 16),
      ('بيبانثين كريم', 'Bepanthen', 'عناية بالبشرة', 'Bayer', 65, 78, 25, 24),
    ];
    final products = <({int id, String name, int priceP, int costP})>[];
    for (var i = 0; i < productData.length; i++) {
      final p = productData[i];
      final body = '6221${(100000000 + i * 7919).toString().substring(1)}';
      final barcode =
          body + InternalCodeGenerator.ean13CheckDigit(body).toString();
      final id = await db.productsDao.createProduct(
        ProductsCompanion.insert(
          nameAr: p.$1,
          nameEn: Value(p.$2),
          barcode: barcode,
          productType: ProductType.withBarcode,
          category: Value(p.$3),
          manufacturer: Value(p.$4),
          costPriceP: Value(p.$5 * 100),
          salePriceP: p.$6 * 100,
          defaultSupplierId: Value(supplierIds[i % supplierIds.length]),
          piecesPerCarton: const Value(20),
          createdAt: start,
          updatedAt: start,
        ),
        initialQty: p.$7,
        initialExpiry: start.add(Duration(days: p.$8 * 30)),
        now: start,
      );
      products.add((id: id, name: p.$1, priceP: p.$6 * 100, costP: p.$5 * 100));
    }

    // منتجات بدون باركود (أكواد داخلية بادئة 200)
    const looseData = [
      ('شريط بلاستر جروح', 'مستلزمات', 2, 5, 200),
      ('قطن طبي 50 جم', 'مستلزمات', 8, 12, 60),
      ('سرنجة 5 مل', 'مستلزمات', 2, 4, 300),
      ('كمامة طبية', 'مستلزمات', 1, 3, 500),
      ('شاش معقم', 'مستلزمات', 5, 8, 4),
    ];
    for (final p in looseData) {
      final id = await db.productsDao.createProduct(
        ProductsCompanion.insert(
          nameAr: p.$1,
          barcode: await InternalCodeGenerator.next(db),
          productType: ProductType.withoutBarcode,
          category: Value(p.$2),
          costPriceP: Value(p.$3 * 100),
          salePriceP: p.$4 * 100,
          lowStockThreshold: const Value(20),
          createdAt: start,
          updatedAt: start,
        ),
        initialQty: p.$5,
        now: start,
      );
      products.add((id: id, name: p.$1, priceP: p.$4 * 100, costP: p.$3 * 100));
    }

    // ------------------------------------------------ طلبيات شراء واستلام
    final poTime = start.add(const Duration(days: 1));
    final receivedPo = await db.suppliersDao.createPurchaseOrder(
      supplierId: supplierIds[0],
      items: [
        for (final p in products.take(4))
          PoItemInput(
            productId: p.id,
            quantityOrdered: 40,
            expectedCostP: p.costP,
          ),
      ],
      notes: 'طلبية تجريبية مستلمة بالكامل',
      nowUtc: poTime,
    );
    final receivedItems = await db.suppliersDao.poItemsOf(receivedPo);
    await db.suppliersDao.receiveGoods(
      purchaseOrderId: receivedPo,
      supplierId: supplierIds[0],
      items: [
        for (final v in receivedItems)
          ReceiveItemInput(
            poItemId: v.item.id,
            productId: v.item.productId,
            quantity: v.item.quantityOrdered,
            unitCostP: v.item.expectedCostP,
            expiryDate: poTime.add(const Duration(days: 540)),
          ),
      ],
      userName: 'المدير',
      nowUtc: poTime.add(const Duration(hours: 3)),
    );

    final partialPo = await db.suppliersDao.createPurchaseOrder(
      supplierId: supplierIds[1],
      items: [
        for (final p in products.skip(4).take(3))
          PoItemInput(
            productId: p.id,
            quantityOrdered: 30,
            expectedCostP: p.costP,
          ),
      ],
      notes: 'طلبية تجريبية مستلمة جزئيًا',
      nowUtc: poTime,
    );
    final partialItems = await db.suppliersDao.poItemsOf(partialPo);
    await db.suppliersDao.receiveGoods(
      purchaseOrderId: partialPo,
      supplierId: supplierIds[1],
      items: [
        ReceiveItemInput(
          poItemId: partialItems.first.item.id,
          productId: partialItems.first.item.productId,
          quantity: 15,
          unitCostP: partialItems.first.item.expectedCostP,
          expiryDate: poTime.add(const Duration(days: 365)),
        ),
      ],
      userName: 'المدير',
      nowUtc: poTime.add(const Duration(hours: 5)),
    );

    await db.suppliersDao.createPurchaseOrder(
      supplierId: supplierIds[2],
      items: [
        for (final p in products.skip(10).take(3))
          PoItemInput(
            productId: p.id,
            quantityOrdered: 24,
            expectedCostP: p.costP,
          ),
      ],
      notes: 'طلبية تجريبية قيد الانتظار',
      nowUtc: nowUtc.subtract(const Duration(days: 1)),
    );

    await db.suppliersDao.recordPayment(
      supplierId: supplierIds[0],
      amountP: 3000 * 100,
      note: 'دفعة تجريبية',
      nowUtc: poTime.add(const Duration(days: 3)),
    );

    // --------------------------------------------- ورديات ومبيعات (14 يوم)
    const cashiers = ['أحمد', 'منى', 'كريم'];
    for (var day = 13; day >= 1; day--) {
      final openUtc = nowUtc.subtract(Duration(days: day, hours: 4));
      final shift = await db.shiftsDao.openShift(
        cashierName: cashiers[day % cashiers.length],
        openingCashP: 500 * 100,
        nowUtc: openUtc,
        egyptNow: EgyptTime.fromUtc(openUtc),
      );
      final invoiceCount = 6 + rnd.nextInt(8);
      Invoice? lastInvoice;
      for (var n = 0; n < invoiceCount; n++) {
        final t = openUtc.add(Duration(minutes: 15 + n * 25 + rnd.nextInt(10)));
        final picked = <int>{};
        final lineCount = 1 + rnd.nextInt(3);
        while (picked.length < lineCount) {
          picked.add(rnd.nextInt(products.length));
        }
        final lines = [
          for (final i in picked)
            SaleLineInput(
              productId: products[i].id,
              productName: products[i].name,
              unitPriceP: products[i].priceP,
              quantity: 1 + rnd.nextInt(2),
            ),
        ];
        final subtotal = lines.fold<int>(0, (s, l) => s + l.totalP);
        lastInvoice = await db.salesDao.checkout(
          shiftId: shift.id,
          cashierName: shift.cashierName,
          lines: lines,
          discountP: rnd.nextInt(5) == 0 ? (subtotal * 0.05).round() : 0,
          prescriptionNumber: rnd.nextInt(4) == 0
              ? 'RX-${1000 + day * 10 + n}'
              : null,
          nowUtc: t,
        );
      }

      // مرتجع واحد كل 3 أيام تقريبًا
      if (day % 3 == 0 && lastInvoice != null) {
        final line = (await db.salesDao.invoiceLinesOf(lastInvoice.id)).first;
        await db.salesDao.createReturn(
          invoiceId: lastInvoice.id,
          shiftId: shift.id,
          cashierName: shift.cashierName,
          items: [
            ReturnLineInput(
              invoiceLineId: line.id,
              productId: line.productId,
              productName: line.productName,
              unitPriceP: line.unitPriceP,
              quantity: 1,
            ),
          ],
          nowUtc: openUtc.add(const Duration(hours: 5)),
        );
      }

      await db.shiftsDao.closeShift(
        shiftId: shift.id,
        nowUtc: openUtc.add(const Duration(hours: 8)),
      );
    }
  }
}
