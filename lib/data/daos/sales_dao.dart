import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../database/tables.dart';

part 'sales_dao.g.dart';

/// سطر في الفاتورة قيد الإنشاء — لقطة السعر تُثبَّت وقت البيع
class SaleLineInput {
  SaleLineInput({
    required this.productId,
    required this.productName,
    required this.unitPriceP,
    required this.quantity,
  });

  final int productId;
  final String productName;
  final int unitPriceP;
  final int quantity;

  int get totalP => unitPriceP * quantity;
}

class ReturnLineInput {
  ReturnLineInput({
    this.invoiceLineId,
    required this.productId,
    required this.productName,
    required this.unitPriceP,
    required this.quantity,
  });

  final int? invoiceLineId;
  final int productId;
  final String productName;
  final int unitPriceP;
  final int quantity;

  int get totalP => unitPriceP * quantity;
}

@DriftAccessor(tables: [Invoices, InvoiceLines, Payments, Returns, ReturnItems])
class SalesDao extends DatabaseAccessor<AppDatabase> with _$SalesDaoMixin {
  SalesDao(super.db);

  /// إتمام البيع كمعاملة ذرّية: فاتورة + بنود + دفع + خصم FIFO للمخزون.
  /// يعيد الفاتورة المنشأة. الخصم مقيّد بقيمة الفاتورة قبل الاستدعاء.
  Future<Invoice> checkout({
    required int shiftId,
    required String cashierName,
    required List<SaleLineInput> lines,
    int discountP = 0,
    String? prescriptionNumber,
    required DateTime nowUtc,
  }) {
    assert(lines.isNotEmpty);
    return transaction(() async {
      final subtotalP = lines.fold<int>(0, (s, l) => s + l.totalP);
      final total = (subtotalP - discountP).clamp(0, subtotalP);

      // رقم تسلسلي داخل الوردية = عدد الفواتير المكتملة + 1
      final serialExpr = invoices.id.count();
      final serialRow =
          await (selectOnly(invoices)
                ..addColumns([serialExpr])
                ..where(
                  invoices.shiftId.equals(shiftId) &
                      invoices.status.equalsValue(InvoiceStatus.completed),
                ))
              .getSingle();
      final shiftSerial = (serialRow.read(serialExpr) ?? 0) + 1;

      final barcode = await _nextInvoiceBarcode();

      final invoiceId = await into(invoices).insert(
        InvoicesCompanion.insert(
          shiftId: shiftId,
          shiftSerial: shiftSerial,
          barcode: barcode,
          prescriptionNumber: Value(prescriptionNumber),
          subtotalP: subtotalP,
          discountP: Value(discountP),
          totalP: total,
          status: InvoiceStatus.completed,
          cashierName: cashierName,
          createdAt: nowUtc,
        ),
      );

      for (final line in lines) {
        await into(invoiceLines).insert(
          InvoiceLinesCompanion.insert(
            invoiceId: invoiceId,
            productId: line.productId,
            productName: line.productName,
            unitPriceP: line.unitPriceP,
            quantity: line.quantity,
            totalP: line.totalP,
          ),
        );
        // خصم المخزون بمبدأ FIFO ضمن نفس المعاملة
        await db.inventoryDao.consumeStockFifo(
          productId: line.productId,
          quantity: line.quantity,
          movementType: StockMovementType.sale,
          now: nowUtc,
          referenceType: 'invoice',
          referenceId: invoiceId,
          userName: cashierName,
        );
      }

      await into(payments).insert(
        PaymentsCompanion.insert(
          invoiceId: invoiceId,
          method: PaymentMethod.cash,
          amountP: total,
          createdAt: nowUtc,
        ),
      );

      return (select(
        invoices,
      )..where((i) => i.id.equals(invoiceId))).getSingle();
    });
  }

  /// تعليق الفاتورة الحالية (F8): تُحفظ ببنودها دون خصم مخزون ولا دفع
  Future<int> holdInvoice({
    required int shiftId,
    required String cashierName,
    required List<SaleLineInput> lines,
    int discountP = 0,
    String? prescriptionNumber,
    required DateTime nowUtc,
  }) {
    assert(lines.isNotEmpty);
    return transaction(() async {
      final subtotalP = lines.fold<int>(0, (s, l) => s + l.totalP);
      final invoiceId = await into(invoices).insert(
        InvoicesCompanion.insert(
          shiftId: shiftId,
          shiftSerial: 0, // يُسنَد رقم حقيقي عند الإتمام لاحقًا
          barcode: 'HOLD-${nowUtc.microsecondsSinceEpoch}',
          prescriptionNumber: Value(prescriptionNumber),
          subtotalP: subtotalP,
          discountP: Value(discountP),
          totalP: (subtotalP - discountP).clamp(0, subtotalP),
          status: InvoiceStatus.held,
          cashierName: cashierName,
          createdAt: nowUtc,
        ),
      );
      for (final line in lines) {
        await into(invoiceLines).insert(
          InvoiceLinesCompanion.insert(
            invoiceId: invoiceId,
            productId: line.productId,
            productName: line.productName,
            unitPriceP: line.unitPriceP,
            quantity: line.quantity,
            totalP: line.totalP,
          ),
        );
      }
      return invoiceId;
    });
  }

  Stream<List<Invoice>> watchHeldInvoices() {
    return (select(invoices)
          ..where((i) => i.status.equalsValue(InvoiceStatus.held))
          ..orderBy([(i) => OrderingTerm.desc(i.createdAt)]))
        .watch();
  }

  /// استئناف فاتورة معلّقة: تُقرأ بنودها ثم تُحذف لتُستكمل في السلة
  Future<List<SaleLineInput>> loadAndRemoveHeld(int invoiceId) {
    return transaction(() async {
      final lines = await (select(
        invoiceLines,
      )..where((l) => l.invoiceId.equals(invoiceId))).get();
      final result = lines
          .map(
            (l) => SaleLineInput(
              productId: l.productId,
              productName: l.productName,
              unitPriceP: l.unitPriceP,
              quantity: l.quantity,
            ),
          )
          .toList();
      await (delete(
        invoiceLines,
      )..where((l) => l.invoiceId.equals(invoiceId))).go();
      await (delete(invoices)..where((i) => i.id.equals(invoiceId))).go();
      return result;
    });
  }

  /// البحث عن فاتورة لإرجاعها (بالباركود أو رقم الروشتة)
  Future<Invoice?> findInvoice({String? barcode, String? prescription}) {
    final q = select(invoices)
      ..where((i) => i.status.equalsValue(InvoiceStatus.completed));
    if (barcode != null && barcode.isNotEmpty) {
      q.where((i) => i.barcode.equals(barcode));
    } else if (prescription != null && prescription.isNotEmpty) {
      q.where((i) => i.prescriptionNumber.equals(prescription));
    } else {
      return Future.value(null);
    }
    q.orderBy([(i) => OrderingTerm.desc(i.createdAt)]);
    q.limit(1);
    return q.getSingleOrNull();
  }

  Future<List<InvoiceLine>> invoiceLinesOf(int invoiceId) {
    return (select(
      invoiceLines,
    )..where((l) => l.invoiceId.equals(invoiceId))).get();
  }

  /// مرتجع كامل/جزئي مرتبط بفاتورة: يُنشئ مستند مرتجع ويعيد الكميات للمخزون
  Future<Return> createReturn({
    required int invoiceId,
    required int shiftId,
    required String cashierName,
    required List<ReturnLineInput> items,
    required DateTime nowUtc,
  }) {
    assert(items.isNotEmpty);
    return transaction(() async {
      final totalP = items.fold<int>(0, (s, i) => s + i.totalP);
      final returnId = await into(returns).insert(
        ReturnsCompanion.insert(
          invoiceId: invoiceId,
          shiftId: shiftId,
          totalP: totalP,
          cashierName: cashierName,
          createdAt: nowUtc,
        ),
      );
      for (final item in items) {
        await into(returnItems).insert(
          ReturnItemsCompanion.insert(
            returnId: returnId,
            invoiceLineId: Value(item.invoiceLineId),
            productId: item.productId,
            productName: item.productName,
            unitPriceP: item.unitPriceP,
            quantity: item.quantity,
            totalP: item.totalP,
          ),
        );
        await db.inventoryDao.addStock(
          productId: item.productId,
          quantity: item.quantity,
          movementType: StockMovementType.saleReturn,
          now: nowUtc,
          referenceType: 'return',
          referenceId: returnId,
          userName: cashierName,
        );
      }
      return (select(returns)..where((r) => r.id.equals(returnId))).getSingle();
    });
  }

  Future<String> _nextInvoiceBarcode() async {
    final n = await db.nextCounterValue('invoice_barcode');
    // باركود فريد رقمي: بادئة 21 + رقم متسلسل مصفّر
    return '21${n.toString().padLeft(9, '0')}';
  }
}
