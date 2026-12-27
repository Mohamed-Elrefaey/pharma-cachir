import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../database/tables.dart';

part 'shifts_dao.g.dart';

/// تقرير Z لإغلاق الوردية (قابل للطباعة)
class ShiftZReport {
  ShiftZReport({
    required this.shift,
    required this.salesTotalP,
    required this.invoiceCount,
    required this.returnsTotalP,
    required this.drawerPurchasesP,
    required this.discountsTotalP,
  });

  final Shift shift;
  final int salesTotalP;
  final int invoiceCount;
  final int returnsTotalP;

  /// مشتريات دُفعت من الدرج (إذون استلام «من الدرج»)
  final int drawerPurchasesP;
  final int discountsTotalP;

  /// المتوقع في الدرج = رأس المال + المبيعات − المرتجعات − مشتريات الدرج
  int get expectedCashP =>
      shift.openingCashP + salesTotalP - returnsTotalP - drawerPurchasesP;
}

@DriftAccessor(tables: [Shifts, Invoices, Returns, GoodsReceipts])
class ShiftsDao extends DatabaseAccessor<AppDatabase> with _$ShiftsDaoMixin {
  ShiftsDao(super.db);

  /// الوردية المفتوحة حاليًا إن وُجدت — تُستخدم لبوابة البيع ولكشف الانهيار
  Stream<Shift?> watchOpenShift() {
    return (select(shifts)
          ..where((s) => s.status.equalsValue(ShiftStatus.open)))
        .watchSingleOrNull();
  }

  Future<Shift?> currentOpenShift() {
    return (select(
      shifts,
    )..where((s) => s.status.equalsValue(ShiftStatus.open))).getSingleOrNull();
  }

  /// فتح وردية جديدة بترقيم يومي تلقائي (يبدأ من 1 كل يوم بتوقيت مصر)
  Future<Shift> openShift({
    required String cashierName,
    required int openingCashP,
    required DateTime nowUtc,
    required DateTime egyptNow,
  }) async {
    return transaction(() async {
      // بداية اليوم بتوقيت مصر محسوبة كإزاحة عن الآن (تتجاوز مشكلة DST)
      final sinceMidnight = Duration(
        hours: egyptNow.hour,
        minutes: egyptNow.minute,
        seconds: egyptNow.second,
        milliseconds: egyptNow.millisecond,
      );
      final todayStartUtc = nowUtc.subtract(sinceMidnight);

      final countExpr = shifts.id.count();
      final row =
          await (selectOnly(shifts)
                ..addColumns([countExpr])
                ..where(shifts.openedAt.isBiggerOrEqualValue(todayStartUtc)))
              .getSingle();
      final dailyNumber = (row.read(countExpr) ?? 0) + 1;

      final id = await into(shifts).insert(
        ShiftsCompanion.insert(
          dailyNumber: dailyNumber,
          cashierName: cashierName,
          openingCashP: openingCashP,
          status: ShiftStatus.open,
          openedAt: nowUtc,
        ),
      );
      return (select(shifts)..where((s) => s.id.equals(id))).getSingle();
    });
  }

  /// حساب بيانات تقرير Z لوردية معيّنة
  Future<ShiftZReport> buildZReport(int shiftId) async {
    final shift = await (select(
      shifts,
    )..where((s) => s.id.equals(shiftId))).getSingle();

    final salesSum = invoices.totalP.sum();
    final discountSum = invoices.discountP.sum();
    final invCount = invoices.id.count();
    final salesRow =
        await (selectOnly(invoices)
              ..addColumns([salesSum, discountSum, invCount])
              ..where(
                invoices.shiftId.equals(shiftId) &
                    invoices.status.equalsValue(InvoiceStatus.completed),
              ))
            .getSingle();

    final returnsSum = returns.totalP.sum();
    final returnsRow =
        await (selectOnly(returns)
              ..addColumns([returnsSum])
              ..where(returns.shiftId.equals(shiftId)))
            .getSingle();

    final drawerSum = goodsReceipts.totalCostP.sum();
    final drawerRow =
        await (selectOnly(goodsReceipts)
              ..addColumns([drawerSum])
              ..where(
                goodsReceipts.shiftId.equals(shiftId) &
                    goodsReceipts.fromDrawer.equals(true),
              ))
            .getSingle();

    return ShiftZReport(
      shift: shift,
      salesTotalP: salesRow.read(salesSum) ?? 0,
      discountsTotalP: salesRow.read(discountSum) ?? 0,
      invoiceCount: salesRow.read(invCount) ?? 0,
      returnsTotalP: returnsRow.read(returnsSum) ?? 0,
      drawerPurchasesP: drawerRow.read(drawerSum) ?? 0,
    );
  }

  /// إغلاق الوردية (يدوي أو استرداد بعد انهيار)
  Future<ShiftZReport> closeShift({
    required int shiftId,
    required DateTime nowUtc,
    ShiftCloseReason reason = ShiftCloseReason.manual,
  }) async {
    final report = await buildZReport(shiftId);
    await (update(shifts)..where((s) => s.id.equals(shiftId))).write(
      ShiftsCompanion(
        status: const Value(ShiftStatus.closed),
        closeReason: Value(reason),
        closedAt: Value(nowUtc),
      ),
    );
    return report;
  }
}
