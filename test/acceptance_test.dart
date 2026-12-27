import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pharma_pos/data/database/app_database.dart';
import 'package:pharma_pos/data/database/tables.dart';
import 'package:pharma_pos/features/cashier/cart_controller.dart';

void main() {
  // معيار القبول #1: إضافة الصنف للفاتورة (سلوك السلة الذي يبنيه المسح)
  group('السلة (معيار #1)', () {
    late ProviderContainer container;

    setUp(() => container = ProviderContainer());
    tearDown(() => container.dispose());

    test('إضافة منتج تُنشئ سطرًا، وتكرارها يزيد الكمية', () {
      final ctrl = container.read(cartControllerProvider.notifier);
      ctrl.addProduct(productId: 1, nameAr: 'دواء', unitPriceP: 1000);
      ctrl.addProduct(productId: 1, nameAr: 'دواء', unitPriceP: 1000);
      ctrl.addProduct(productId: 2, nameAr: 'آخر', unitPriceP: 500);

      final state = container.read(cartControllerProvider);
      expect(state.lines.length, 2);
      expect(state.qtyOf(1), 2);
      expect(state.subtotalP, 2500); // 2×1000 + 1×500
    });

    test('الخصم مقيّد بقيمة الفاتورة', () {
      final ctrl = container.read(cartControllerProvider.notifier);
      ctrl.addProduct(productId: 1, nameAr: 'دواء', unitPriceP: 1000);
      ctrl.setDiscount(5000); // أكبر من الإجمالي
      final state = container.read(cartControllerProvider);
      expect(state.effectiveDiscountP, 1000); // مقيّد بالقيمة
      expect(state.totalP, 0);
    });

    test('toSaleLines يعكس محتوى السلة', () {
      final ctrl = container.read(cartControllerProvider.notifier);
      ctrl.addProduct(
        productId: 7,
        nameAr: 'دواء',
        unitPriceP: 1200,
        quantity: 3,
      );
      final lines = ctrl.toSaleLines();
      expect(lines.single.productId, 7);
      expect(lines.single.quantity, 3);
      expect(lines.single.totalP, 3600);
    });
  });

  // معيار القبول #7: استرداد الوردية المتروكة مفتوحة بعد إغلاق قسري
  group('استرداد الوردية (معيار #7)', () {
    late AppDatabase db;
    final now = DateTime.utc(2026, 7, 15, 1);
    final egyptNow = DateTime(2026, 7, 15, 4);

    setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('وردية مفتوحة متروكة تُكتشف ثم تُغلق بسبب الاسترداد', () async {
      await db.shiftsDao.openShift(
        cashierName: 'أحمد',
        openingCashP: 10000,
        nowUtc: now,
        egyptNow: egyptNow,
      );

      // عند الإقلاع: يوجد وردية مفتوحة (محاكاة إغلاق قسري)
      final leftover = await db.shiftsDao.currentOpenShift();
      expect(leftover, isNotNull);

      // إغلاقها تلقائيًا بسبب الاسترداد مع تقريرها
      final report = await db.shiftsDao.closeShift(
        shiftId: leftover!.id,
        nowUtc: now.add(const Duration(hours: 8)),
        reason: ShiftCloseReason.crashRecovered,
      );
      expect(report.shift.id, leftover.id);

      // لم تعد هناك وردية مفتوحة
      expect(await db.shiftsDao.currentOpenShift(), isNull);

      final closed = await (db.select(
        db.shifts,
      )..where((s) => s.id.equals(leftover.id))).getSingle();
      expect(closed.status, ShiftStatus.closed);
      expect(closed.closeReason, ShiftCloseReason.crashRecovered);
    });
  });
}
