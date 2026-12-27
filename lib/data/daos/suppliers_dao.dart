import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../database/tables.dart';

part 'suppliers_dao.g.dart';

/// صنف مطلوب في طلبية شراء جديدة
class PoItemInput {
  PoItemInput({
    required this.productId,
    required this.quantityOrdered,
    this.expectedCostP,
  });

  final int productId;
  final int quantityOrdered;
  final int? expectedCostP;
}

/// صنف مُستلَم فعليًا (من طلبية أو استلام مستقل)
class ReceiveItemInput {
  ReceiveItemInput({
    this.poItemId,
    required this.productId,
    required this.quantity,
    this.unitCostP,
    this.expiryDate,
  });

  final int? poItemId;
  final int productId;
  final int quantity;
  final int? unitCostP;
  final DateTime? expiryDate;
}

/// بند طلبية مع اسم المنتج والمتبقي — للعرض والاستلام
class PoItemView {
  PoItemView({required this.item, required this.productName});

  final PoItem item;
  final String productName;

  int get remaining => (item.quantityOrdered - item.quantityReceived).clamp(
    0,
    item.quantityOrdered,
  );
}

@DriftAccessor(
  tables: [
    Suppliers,
    SupplierPayments,
    PurchaseOrders,
    PoItems,
    GoodsReceipts,
    GrItems,
    Products,
  ],
)
class SuppliersDao extends DatabaseAccessor<AppDatabase>
    with _$SuppliersDaoMixin {
  SuppliersDao(super.db);

  // -------------------------------------------------------------------------
  // الموردون
  // -------------------------------------------------------------------------

  Stream<List<Supplier>> watchSuppliers({String query = ''}) {
    final q = select(suppliers);
    if (query.trim().isNotEmpty) {
      final like = '%${query.trim()}%';
      q.where((s) => s.name.like(like) | s.phone.like(like));
    }
    q.orderBy([(s) => OrderingTerm.asc(s.name)]);
    return q.watch();
  }

  Future<int> addSupplier(SuppliersCompanion companion) =>
      into(suppliers).insert(companion);

  Future<void> updateSupplier(int id, SuppliersCompanion companion) =>
      (update(suppliers)..where((s) => s.id.equals(id))).write(companion);

  /// الحذف مقيّد إن وُجدت طلبيات أو دين قائم (SUP-03)
  Future<bool> deleteSupplier(int id) async {
    final supplier = await (select(
      suppliers,
    )..where((s) => s.id.equals(id))).getSingle();
    if (supplier.creditBalanceP != 0) return false;
    final poCount =
        await (selectOnly(purchaseOrders)
              ..addColumns([purchaseOrders.id.count()])
              ..where(purchaseOrders.supplierId.equals(id)))
            .getSingle();
    if ((poCount.read(purchaseOrders.id.count()) ?? 0) > 0) return false;
    await (delete(suppliers)..where((s) => s.id.equals(id))).go();
    return true;
  }

  /// تسجيل دفعة للمورد → تُخصم من رصيد الآجل (SUP-04)
  Future<void> recordPayment({
    required int supplierId,
    required int amountP,
    String? note,
    required DateTime nowUtc,
  }) {
    return transaction(() async {
      await into(supplierPayments).insert(
        SupplierPaymentsCompanion.insert(
          supplierId: supplierId,
          amountP: amountP,
          note: Value(note),
          createdAt: nowUtc,
        ),
      );
      await _addCredit(supplierId, -amountP);
    });
  }

  Stream<List<SupplierPayment>> watchPayments(int supplierId) {
    return (select(supplierPayments)
          ..where((p) => p.supplierId.equals(supplierId))
          ..orderBy([(p) => OrderingTerm.desc(p.createdAt)]))
        .watch();
  }

  Future<void> _addCredit(int supplierId, int deltaP) async {
    final s = await (select(
      suppliers,
    )..where((x) => x.id.equals(supplierId))).getSingle();
    await (update(suppliers)..where((x) => x.id.equals(supplierId))).write(
      SuppliersCompanion(creditBalanceP: Value(s.creditBalanceP + deltaP)),
    );
  }

  // -------------------------------------------------------------------------
  // طلبيات الشراء
  // -------------------------------------------------------------------------

  Future<int> createPurchaseOrder({
    required int supplierId,
    required List<PoItemInput> items,
    String? notes,
    required DateTime nowUtc,
  }) {
    assert(items.isNotEmpty);
    return transaction(() async {
      final poId = await into(purchaseOrders).insert(
        PurchaseOrdersCompanion.insert(
          supplierId: supplierId,
          status: PurchaseOrderStatus.pending,
          notes: Value(notes),
          createdAt: nowUtc,
          updatedAt: nowUtc,
        ),
      );
      for (final item in items) {
        await into(poItems).insert(
          PoItemsCompanion.insert(
            purchaseOrderId: poId,
            productId: item.productId,
            quantityOrdered: item.quantityOrdered,
            expectedCostP: Value(item.expectedCostP),
          ),
        );
      }
      return poId;
    });
  }

  Stream<List<PurchaseOrder>> watchPurchaseOrders({
    PurchaseOrderStatus? status,
    int? supplierId,
  }) {
    final q = select(purchaseOrders);
    if (status != null) q.where((p) => p.status.equalsValue(status));
    if (supplierId != null) q.where((p) => p.supplierId.equals(supplierId));
    q.orderBy([(p) => OrderingTerm.desc(p.createdAt)]);
    return q.watch();
  }

  Future<List<PoItemView>> poItemsOf(int poId) async {
    final rows = await (select(poItems).join([
      innerJoin(products, products.id.equalsExp(poItems.productId)),
    ])..where(poItems.purchaseOrderId.equals(poId))).get();
    return rows
        .map(
          (r) => PoItemView(
            item: r.readTable(poItems),
            productName: r.readTable(products).nameAr,
          ),
        )
        .toList();
  }

  Future<void> cancelPurchaseOrder(int poId, DateTime nowUtc) {
    return (update(purchaseOrders)..where((p) => p.id.equals(poId))).write(
      PurchaseOrdersCompanion(
        status: const Value(PurchaseOrderStatus.canceled),
        updatedAt: Value(nowUtc),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // استلام البضاعة (الأهم) — يحدّث المخزون والدفعات والطلبية والآجل ذرّيًا
  // -------------------------------------------------------------------------

  Future<int> receiveGoods({
    int? purchaseOrderId,
    int? supplierId,
    required List<ReceiveItemInput> items,
    bool fromDrawer = false,
    int? shiftId,
    String? note,
    String? userName,
    required DateTime nowUtc,
  }) {
    assert(items.isNotEmpty);
    return transaction(() async {
      final totalCostP = items.fold<int>(
        0,
        (s, i) => s + (i.unitCostP ?? 0) * i.quantity,
      );

      final grId = await into(goodsReceipts).insert(
        GoodsReceiptsCompanion.insert(
          purchaseOrderId: Value(purchaseOrderId),
          supplierId: Value(supplierId),
          totalCostP: totalCostP,
          fromDrawer: Value(fromDrawer),
          shiftId: Value(shiftId),
          note: Value(note),
          userName: Value(userName),
          createdAt: nowUtc,
        ),
      );

      for (final item in items) {
        await into(grItems).insert(
          GrItemsCompanion.insert(
            goodsReceiptId: grId,
            poItemId: Value(item.poItemId),
            productId: item.productId,
            quantity: item.quantity,
            unitCostP: Value(item.unitCostP),
            expiryDate: Value(item.expiryDate),
          ),
        );
        // تحديث المخزون + دفعة صلاحية اختيارية
        await db.inventoryDao.addStock(
          productId: item.productId,
          quantity: item.quantity,
          movementType: StockMovementType.goodsReceipt,
          now: nowUtc,
          expiryDate: item.expiryDate,
          referenceType: 'goods_receipt',
          referenceId: grId,
          userName: userName,
        );
        // تحديث الكمية المستلمة على مستوى بند الطلبية
        if (item.poItemId != null) {
          final poItem = await (select(
            poItems,
          )..where((p) => p.id.equals(item.poItemId!))).getSingle();
          await (update(
            poItems,
          )..where((p) => p.id.equals(item.poItemId!))).write(
            PoItemsCompanion(
              quantityReceived: Value(poItem.quantityReceived + item.quantity),
            ),
          );
        }
      }

      // إعادة حساب حالة الطلبية
      if (purchaseOrderId != null) {
        await _recomputePoStatus(purchaseOrderId, nowUtc);
      }

      // قيمة الاستلام تُضاف لحساب الآجل للمورد (PO-05)
      final targetSupplier =
          supplierId ??
          (purchaseOrderId != null
              ? (await (select(
                      purchaseOrders,
                    )..where((p) => p.id.equals(purchaseOrderId))).getSingle())
                    .supplierId
              : null);
      if (targetSupplier != null && totalCostP > 0) {
        await _addCredit(targetSupplier, totalCostP);
      }

      return grId;
    });
  }

  Future<void> _recomputePoStatus(int poId, DateTime nowUtc) async {
    final rows = await (select(
      poItems,
    )..where((p) => p.purchaseOrderId.equals(poId))).get();
    final allReceived = rows.every(
      (r) => r.quantityReceived >= r.quantityOrdered,
    );
    final anyReceived = rows.any((r) => r.quantityReceived > 0);
    final status = allReceived
        ? PurchaseOrderStatus.received
        : anyReceived
        ? PurchaseOrderStatus.partiallyReceived
        : PurchaseOrderStatus.pending;
    await (update(purchaseOrders)..where((p) => p.id.equals(poId))).write(
      PurchaseOrdersCompanion(status: Value(status), updatedAt: Value(nowUtc)),
    );
  }
}
