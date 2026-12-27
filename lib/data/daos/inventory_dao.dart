import 'package:drift/drift.dart';

import '../../core/time/egypt_time.dart';
import '../database/app_database.dart';
import '../database/tables.dart';

part 'inventory_dao.g.dart';

/// حالة المخزون للفلترة والتلوين
enum StockStatus { ok, low, out }

/// فلاتر لوحة المخزون (INV-02)
enum InventoryFilter { all, low, out, expiring }

class InventoryRow {
  InventoryRow({
    required this.product,
    required this.stock,
    required this.nearestExpiry,
    required this.expiringSoonQty,
  });

  final Product product;
  final int stock;
  final DateTime? nearestExpiry;

  /// كمية الدفعات التي تنتهي خلال 30 يومًا
  final int expiringSoonQty;

  StockStatus get status {
    if (stock <= 0) return StockStatus.out;
    if (stock <= product.lowStockThreshold) return StockStatus.low;
    return StockStatus.ok;
  }
}

/// ملخص لوحة المخزون (INV-06)
class InventorySummary {
  InventorySummary({required this.totalProducts, required this.stockValueP});

  final int totalProducts;

  /// قيمة المخزون بالتكلفة (قروش)
  final int stockValueP;
}

/// مستوى إلحاح الصلاحية لتبويب «صلاحية» (EXP-04)
enum ExpiryBucket { expired, within7, within30 }

class ExpiryBatchRow {
  ExpiryBatchRow({
    required this.batchId,
    required this.product,
    required this.expiryDate,
    required this.quantity,
    required this.daysLeft,
    required this.bucket,
  });

  final int batchId;
  final Product product;
  final DateTime expiryDate;
  final int quantity;
  final int daysLeft;
  final ExpiryBucket bucket;
}

@DriftAccessor(
  tables: [Products, StockBalances, ProductBatches, StockMovements],
)
class InventoryDao extends DatabaseAccessor<AppDatabase>
    with _$InventoryDaoMixin {
  InventoryDao(super.db);

  /// خصم كمية من مخزون منتج بمبدأ FIFO (الأقرب انتهاءً أولًا).
  /// الدفعة المستهلكة بالكامل تُحذف. يُستدعى داخل معاملة البيع.
  ///
  /// [allowNegative] عند البيع بالسالب: نخصم الرصيد دون توفّر دفعات كافية.
  /// يعيد قائمة تواريخ الدفعات المستهلكة (للتدقيق إن لزم).
  Future<void> consumeStockFifo({
    required int productId,
    required int quantity,
    required StockMovementType movementType,
    required DateTime now,
    String? referenceType,
    int? referenceId,
    String? userName,
  }) async {
    assert(quantity > 0);

    // استهلاك الدفعات بترتيب الأقرب انتهاءً
    final batches =
        await (select(productBatches)
              ..where((b) => b.productId.equals(productId))
              ..orderBy([(b) => OrderingTerm.asc(b.expiryDate)]))
            .get();

    var remaining = quantity;
    for (final batch in batches) {
      if (remaining <= 0) break;
      if (batch.quantity <= remaining) {
        remaining -= batch.quantity;
        await (delete(
          productBatches,
        )..where((b) => b.id.equals(batch.id))).go();
      } else {
        await (update(
          productBatches,
        )..where((b) => b.id.equals(batch.id))).write(
          ProductBatchesCompanion(quantity: Value(batch.quantity - remaining)),
        );
        remaining = 0;
      }
    }
    // ما تبقّى (remaining > 0) يعني بيع بالسالب دون دفعات — نخصمه من الرصيد فقط

    await _applyBalanceDelta(productId, -quantity);
    await into(stockMovements).insert(
      StockMovementsCompanion.insert(
        productId: productId,
        movementType: movementType,
        quantityChange: -quantity,
        referenceType: Value(referenceType),
        referenceId: Value(referenceId),
        userName: Value(userName),
        createdAt: now,
      ),
    );
  }

  /// إضافة كمية للمخزون (استلام/مرتجع) مع دفعة صلاحية اختيارية
  Future<void> addStock({
    required int productId,
    required int quantity,
    required StockMovementType movementType,
    required DateTime now,
    DateTime? expiryDate,
    String? referenceType,
    int? referenceId,
    String? userName,
  }) async {
    assert(quantity > 0);
    if (expiryDate != null) {
      await into(productBatches).insert(
        ProductBatchesCompanion.insert(
          productId: productId,
          expiryDate: expiryDate,
          quantity: quantity,
          createdAt: now,
        ),
      );
    }
    await _applyBalanceDelta(productId, quantity);
    await into(stockMovements).insert(
      StockMovementsCompanion.insert(
        productId: productId,
        movementType: movementType,
        quantityChange: quantity,
        referenceType: Value(referenceType),
        referenceId: Value(referenceId),
        userName: Value(userName),
        createdAt: now,
      ),
    );
  }

  /// تسوية الرصيد إلى قيمة مطلقة (تعديل كمية/جرد) وتسجيل الفرق كحركة
  Future<void> adjustToQuantity({
    required int productId,
    required int newQuantity,
    required StockMovementType movementType,
    required DateTime now,
    String? note,
    String? userName,
  }) async {
    final balance = await (select(
      stockBalances,
    )..where((b) => b.productId.equals(productId))).getSingleOrNull();
    final current = balance?.quantity ?? 0;
    final delta = newQuantity - current;
    if (delta == 0) return;

    await into(stockBalances).insertOnConflictUpdate(
      StockBalancesCompanion(
        productId: Value(productId),
        quantity: Value(newQuantity),
      ),
    );
    await into(stockMovements).insert(
      StockMovementsCompanion.insert(
        productId: productId,
        movementType: movementType,
        quantityChange: delta,
        note: Value(note),
        userName: Value(userName),
        createdAt: now,
      ),
    );
  }

  /// خصم دفعة كاملة كتالف (من تبويب الصلاحية)
  Future<void> writeOffBatch({
    required int batchId,
    required DateTime now,
    String? userName,
  }) async {
    return transaction(() async {
      final batch = await (select(
        productBatches,
      )..where((b) => b.id.equals(batchId))).getSingleOrNull();
      if (batch == null) return;
      await (delete(productBatches)..where((b) => b.id.equals(batchId))).go();
      await _applyBalanceDelta(batch.productId, -batch.quantity);
      await into(stockMovements).insert(
        StockMovementsCompanion.insert(
          productId: batch.productId,
          movementType: StockMovementType.damage,
          quantityChange: -batch.quantity,
          note: const Value('تالف — دفعة صلاحية'),
          userName: Value(userName),
          createdAt: now,
        ),
      );
    });
  }

  // -------------------------------------------------------------------------
  // استعلامات لوحة المخزون
  // -------------------------------------------------------------------------

  /// لوحة المخزون مع الفلاتر والبحث والتلوين. [egyptNow] لحساب «قارب الانتهاء».
  Stream<List<InventoryRow>> watchInventory({
    required InventoryFilter filter,
    required DateTime egyptNow,
    String query = '',
    int limit = 50,
    int offset = 0,
  }) {
    // الحد الأقصى لـ«قارب الانتهاء» = بداية اليوم + 30 يومًا
    final cutoff30 = DateTime(
      egyptNow.year,
      egyptNow.month,
      egyptNow.day,
    ).add(const Duration(days: 30));

    final nearestExpiry = subqueryExpression<DateTime>(
      selectOnly(productBatches)
        ..addColumns([productBatches.expiryDate.min()])
        ..where(productBatches.productId.equalsExp(products.id)),
    );

    final soonQty = subqueryExpression<int>(
      selectOnly(productBatches)
        ..addColumns([productBatches.quantity.sum()])
        ..where(
          productBatches.productId.equalsExp(products.id) &
              productBatches.expiryDate.isSmallerOrEqualValue(cutoff30),
        ),
    );

    final q =
        select(products).join([
            leftOuterJoin(
              stockBalances,
              stockBalances.productId.equalsExp(products.id),
            ),
          ])
          ..addColumns([nearestExpiry, soonQty])
          ..where(products.isActive);

    final qty = stockBalances.quantity;
    switch (filter) {
      case InventoryFilter.low:
        q.where(
          qty.isBiggerThanValue(0) &
              qty.isSmallerOrEqual(products.lowStockThreshold),
        );
      case InventoryFilter.out:
        q.where(qty.isSmallerOrEqualValue(0) | qty.isNull());
      case InventoryFilter.expiring:
        q.where(soonQty.isBiggerThanValue(0));
      case InventoryFilter.all:
        break;
    }

    if (query.trim().isNotEmpty) {
      final like = '%${query.trim()}%';
      q.where(
        products.nameAr.like(like) |
            products.nameEn.like(like) |
            products.barcode.like(like),
      );
    }

    q
      ..orderBy([OrderingTerm.asc(products.nameAr)])
      ..limit(limit, offset: offset);

    return q.watch().map((rows) {
      return rows.map((row) {
        return InventoryRow(
          product: row.readTable(products),
          stock: row.readTableOrNull(stockBalances)?.quantity ?? 0,
          nearestExpiry: row.read(nearestExpiry),
          expiringSoonQty: row.read(soonQty) ?? 0,
        );
      }).toList();
    });
  }

  /// ملخص التذييل: إجمالي المنتجات النشطة + قيمة المخزون بالتكلفة
  Stream<InventorySummary> watchSummary() {
    final count = products.id.count();
    final value = (stockBalances.quantity * products.costPriceP).sum();
    final q =
        selectOnly(products).join([
            leftOuterJoin(
              stockBalances,
              stockBalances.productId.equalsExp(products.id),
            ),
          ])
          ..addColumns([count, value])
          ..where(products.isActive);
    return q.watchSingle().map(
      (row) => InventorySummary(
        totalProducts: row.read(count) ?? 0,
        stockValueP: row.read(value) ?? 0,
      ),
    );
  }

  /// تبويب «صلاحية»: كل الدفعات المنتهية أو خلال 30 يومًا، مجمّعة ومرتّبة (EXP-04)
  Stream<List<ExpiryBatchRow>> watchExpiryBatches(DateTime egyptNow) {
    final cutoff30 = DateTime(
      egyptNow.year,
      egyptNow.month,
      egyptNow.day,
    ).add(const Duration(days: 30));

    final q =
        select(productBatches).join([
            innerJoin(
              products,
              products.id.equalsExp(productBatches.productId),
            ),
          ])
          ..where(productBatches.expiryDate.isSmallerOrEqualValue(cutoff30))
          ..orderBy([OrderingTerm.asc(productBatches.expiryDate)]);

    return q.watch().map((rows) {
      return rows.map((row) {
        final batch = row.readTable(productBatches);
        final days = EgyptTime.daysUntil(egyptNow, batch.expiryDate);
        final bucket = days < 0
            ? ExpiryBucket.expired
            : days <= 7
            ? ExpiryBucket.within7
            : ExpiryBucket.within30;
        return ExpiryBatchRow(
          batchId: batch.id,
          product: row.readTable(products),
          expiryDate: batch.expiryDate,
          quantity: batch.quantity,
          daysLeft: days,
          bucket: bucket,
        );
      }).toList();
    });
  }

  Future<int> countInventory({
    required InventoryFilter filter,
    required DateTime egyptNow,
    String query = '',
  }) async {
    // عدّ مبسّط عبر جلب المعرفات المطابقة — كافٍ لأغراض ترقيم الصفحات
    final rows = await watchInventory(
      filter: filter,
      egyptNow: egyptNow,
      query: query,
      limit: 100000,
      offset: 0,
    ).first;
    return rows.length;
  }

  Future<void> _applyBalanceDelta(int productId, int delta) async {
    final balance = await (select(
      stockBalances,
    )..where((b) => b.productId.equals(productId))).getSingleOrNull();
    final current = balance?.quantity ?? 0;
    await into(stockBalances).insertOnConflictUpdate(
      StockBalancesCompanion(
        productId: Value(productId),
        quantity: Value(current + delta),
      ),
    );
  }

  /// الرصيد الحالي لمنتج (قد يكون سالبًا)
  Future<int> currentStock(int productId) async {
    final b = await (select(
      stockBalances,
    )..where((s) => s.productId.equals(productId))).getSingleOrNull();
    return b?.quantity ?? 0;
  }

  /// أقرب دفعة صلاحية (الأقرب انتهاءً) — للتحقق من منع بيع المنتهي
  Future<DateTime?> nearestValidExpiry(int productId) async {
    final batch =
        await (select(productBatches)
              ..where((b) => b.productId.equals(productId))
              ..orderBy([(b) => OrderingTerm.asc(b.expiryDate)])
              ..limit(1))
            .getSingleOrNull();
    return batch?.expiryDate;
  }
}
