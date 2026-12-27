import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../database/tables.dart';

part 'reports_dao.g.dart';

class SalesSummary {
  SalesSummary({
    required this.totalP,
    required this.count,
    required this.discountP,
  });
  final int totalP;
  final int count;
  final int discountP;
}

/// نقطة في السلسلة الزمنية للرسم البياني
class SalesPoint {
  SalesPoint(this.label, this.totalP);
  final String label;
  final int totalP;
}

/// أرقام تقرير فترة محددة (RPT-02)
class PeriodReport {
  PeriodReport({
    required this.salesP,
    required this.salesCount,
    required this.discountsP,
    required this.returnsP,
    required this.damageQty,
  });
  final int salesP;
  final int salesCount;
  final int discountsP;
  final int returnsP;
  final int damageQty;
}

@DriftAccessor(
  tables: [
    Invoices,
    InvoiceLines,
    Returns,
    StockMovements,
    Suppliers,
    Products,
  ],
)
class ReportsDao extends DatabaseAccessor<AppDatabase> with _$ReportsDaoMixin {
  ReportsDao(super.db);

  /// ملخص مبيعات لفترة (بث حي — RPT-06)
  Stream<SalesSummary> watchSalesSummary(DateTime fromUtc, DateTime toUtc) {
    final total = invoices.totalP.sum();
    final discount = invoices.discountP.sum();
    final count = invoices.id.count();
    final q = selectOnly(invoices)
      ..addColumns([total, discount, count])
      ..where(
        invoices.status.equalsValue(InvoiceStatus.completed) &
            invoices.createdAt.isBetweenValues(fromUtc, toUtc),
      );
    return q.watchSingle().map(
      (row) => SalesSummary(
        totalP: row.read(total) ?? 0,
        discountP: row.read(discount) ?? 0,
        count: row.read(count) ?? 0,
      ),
    );
  }

  /// إجمالي الديون المستحقة على الصيدلية لكل الموردين
  Stream<int> watchSupplierDebtTotal() {
    final sum = suppliers.creditBalanceP.sum();
    final q = selectOnly(suppliers)..addColumns([sum]);
    return q.watchSingle().map((row) => row.read(sum) ?? 0);
  }

  /// آخر المعاملات (فواتير مكتملة)
  Stream<List<Invoice>> watchRecentInvoices({int limit = 8}) {
    return (select(invoices)
          ..where((i) => i.status.equalsValue(InvoiceStatus.completed))
          ..orderBy([(i) => OrderingTerm.desc(i.createdAt)])
          ..limit(limit))
        .watch();
  }

  /// فواتير الفترة الخام — تُجمّع في Dart لبناء سلسلة الرسم البياني
  Stream<List<Invoice>> watchInvoicesInRange(DateTime fromUtc, DateTime toUtc) {
    return (select(invoices)..where(
          (i) =>
              i.status.equalsValue(InvoiceStatus.completed) &
              i.createdAt.isBetweenValues(fromUtc, toUtc),
        ))
        .watch();
  }

  /// البحث في الفواتير برقم الروشتة (RPT-05)
  Future<List<Invoice>> searchByPrescription(String term) {
    return (select(invoices)
          ..where((i) => i.prescriptionNumber.like('%$term%'))
          ..orderBy([(i) => OrderingTerm.desc(i.createdAt)])
          ..limit(50))
        .get();
  }

  /// تقرير فترة شامل (RPT-02)
  Future<PeriodReport> periodReport(DateTime fromUtc, DateTime toUtc) async {
    final total = invoices.totalP.sum();
    final discount = invoices.discountP.sum();
    final count = invoices.id.count();
    final salesRow =
        await (selectOnly(invoices)
              ..addColumns([total, discount, count])
              ..where(
                invoices.status.equalsValue(InvoiceStatus.completed) &
                    invoices.createdAt.isBetweenValues(fromUtc, toUtc),
              ))
            .getSingle();

    final retSum = returns.totalP.sum();
    final retRow =
        await (selectOnly(returns)
              ..addColumns([retSum])
              ..where(returns.createdAt.isBetweenValues(fromUtc, toUtc)))
            .getSingle();

    // التالف: مجموع القيم السالبة لحركات النوع damage
    final dmgSum = stockMovements.quantityChange.sum();
    final dmgRow =
        await (selectOnly(stockMovements)
              ..addColumns([dmgSum])
              ..where(
                stockMovements.movementType.equalsValue(
                      StockMovementType.damage,
                    ) &
                    stockMovements.createdAt.isBetweenValues(fromUtc, toUtc),
              ))
            .getSingle();

    return PeriodReport(
      salesP: salesRow.read(total) ?? 0,
      salesCount: salesRow.read(count) ?? 0,
      discountsP: salesRow.read(discount) ?? 0,
      returnsP: retRow.read(retSum) ?? 0,
      damageQty: -(dmgRow.read(dmgSum) ?? 0),
    );
  }
}
