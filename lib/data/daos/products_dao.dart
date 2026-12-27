import 'package:drift/drift.dart';

import '../database/app_database.dart';
import '../database/tables.dart';

part 'products_dao.g.dart';

/// نتيجة صف المنتج مع رصيده — تُستخدم في الجداول
class ProductWithStock {
  ProductWithStock({required this.product, required this.stock});

  final Product product;
  final int stock;
}

@DriftAccessor(
  tables: [
    Products,
    StockBalances,
    ProductBatches,
    StockMovements,
    PriceHistory,
    BarcodeCounters,
  ],
)
class ProductsDao extends DatabaseAccessor<AppDatabase>
    with _$ProductsDaoMixin {
  ProductsDao(super.db);

  /// بحث/تصفح المنتجات بنوع محدد (بباركود/بدون) مع ترقيم صفحات
  Stream<List<ProductWithStock>> watchProducts({
    required ProductType type,
    String query = '',
    int limit = 50,
    int offset = 0,
  }) {
    final q = select(products).join([
      leftOuterJoin(
        stockBalances,
        stockBalances.productId.equalsExp(products.id),
      ),
    ])..where(products.productType.equalsValue(type) & products.isActive);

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
        return ProductWithStock(
          product: row.readTable(products),
          stock: row.readTableOrNull(stockBalances)?.quantity ?? 0,
        );
      }).toList();
    });
  }

  Future<int> countProducts({
    required ProductType type,
    String query = '',
  }) async {
    final count = products.id.count();
    final q = selectOnly(products)
      ..addColumns([count])
      ..where(products.productType.equalsValue(type) & products.isActive);
    if (query.trim().isNotEmpty) {
      final like = '%${query.trim()}%';
      q.where(
        products.nameAr.like(like) |
            products.nameEn.like(like) |
            products.barcode.like(like),
      );
    }
    final row = await q.getSingle();
    return row.read(count) ?? 0;
  }

  /// بحث للبيع في شاشة الكاشير — كل الأنواع، مرتّب بالاسم
  Stream<List<ProductWithStock>> watchForSale({
    String query = '',
    int limit = 100,
  }) {
    final q = select(products).join([
      leftOuterJoin(
        stockBalances,
        stockBalances.productId.equalsExp(products.id),
      ),
    ])..where(products.isActive);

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
      ..limit(limit);

    return q.watch().map(
      (rows) => rows
          .map(
            (row) => ProductWithStock(
              product: row.readTable(products),
              stock: row.readTableOrNull(stockBalances)?.quantity ?? 0,
            ),
          )
          .toList(),
    );
  }

  Future<Product?> findById(int id) {
    return (select(products)..where((p) => p.id.equals(id))).getSingleOrNull();
  }

  /// كل المنتجات النشطة من نوع محدد مع رصيدها — للتصدير
  Future<List<ProductWithStock>> allByType(ProductType type) async {
    final rows =
        await (select(products).join([
                leftOuterJoin(
                  stockBalances,
                  stockBalances.productId.equalsExp(products.id),
                ),
              ])
              ..where(
                products.productType.equalsValue(type) & products.isActive,
              )
              ..orderBy([OrderingTerm.asc(products.nameAr)]))
            .get();
    return rows
        .map(
          (row) => ProductWithStock(
            product: row.readTable(products),
            stock: row.readTableOrNull(stockBalances)?.quantity ?? 0,
          ),
        )
        .toList();
  }

  /// أقرب تاريخ صلاحية لمنتج (للتصدير) — null إن لم توجد دفعات
  Future<DateTime?> nearestExpiryOf(int productId) async {
    final b =
        await (select(productBatches)
              ..where((x) => x.productId.equals(productId))
              ..orderBy([(x) => OrderingTerm.asc(x.expiryDate)])
              ..limit(1))
            .getSingleOrNull();
    return b?.expiryDate;
  }

  Future<Product?> findByBarcode(String barcode) {
    return (select(
      products,
    )..where((p) => p.barcode.equals(barcode))).getSingleOrNull();
  }

  Future<List<String>> distinctCategories() async {
    final q = selectOnly(products, distinct: true)
      ..addColumns([products.category])
      ..where(products.category.isNotNull());
    final rows = await q.get();
    return rows
        .map((r) => r.read(products.category))
        .whereType<String>()
        .toList()
      ..sort();
  }

  /// إنشاء منتج جديد مع كميته الأولية كحركة مخزون + دفعة صلاحية اختيارية
  Future<int> createProduct(
    ProductsCompanion companion, {
    int initialQty = 0,
    DateTime? initialExpiry,
    required DateTime now,
    String userName = 'المدير',
  }) {
    return transaction(() async {
      final id = await into(products).insert(companion);
      await into(stockBalances).insert(
        StockBalancesCompanion.insert(
          productId: Value(id),
          quantity: Value(initialQty),
        ),
      );
      if (initialQty != 0) {
        await into(stockMovements).insert(
          StockMovementsCompanion.insert(
            productId: id,
            movementType: StockMovementType.initial,
            quantityChange: initialQty,
            createdAt: now,
            userName: Value(userName),
          ),
        );
        if (initialExpiry != null) {
          await into(productBatches).insert(
            ProductBatchesCompanion.insert(
              productId: id,
              expiryDate: initialExpiry,
              quantity: initialQty,
              createdAt: now,
            ),
          );
        }
      }
      return id;
    });
  }

  /// تعديل سعر البيع مع تسجيله في سجل الأسعار
  Future<void> updateSalePrice(
    int productId,
    int newPriceP, {
    required DateTime now,
    String userName = 'المدير',
  }) {
    return transaction(() async {
      final product = await (select(
        products,
      )..where((p) => p.id.equals(productId))).getSingle();
      if (product.salePriceP == newPriceP) return;
      await into(priceHistory).insert(
        PriceHistoryCompanion.insert(
          productId: productId,
          oldPriceP: product.salePriceP,
          newPriceP: newPriceP,
          userName: Value(userName),
          changedAt: now,
        ),
      );
      await (update(products)..where((p) => p.id.equals(productId))).write(
        ProductsCompanion(salePriceP: Value(newPriceP), updatedAt: Value(now)),
      );
    });
  }
}
