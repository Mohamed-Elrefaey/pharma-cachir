// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'products_dao.dart';

// ignore_for_file: type=lint
mixin _$ProductsDaoMixin on DatabaseAccessor<AppDatabase> {
  $SuppliersTable get suppliers => attachedDatabase.suppliers;
  $ProductsTable get products => attachedDatabase.products;
  $StockBalancesTable get stockBalances => attachedDatabase.stockBalances;
  $ProductBatchesTable get productBatches => attachedDatabase.productBatches;
  $StockMovementsTable get stockMovements => attachedDatabase.stockMovements;
  $PriceHistoryTable get priceHistory => attachedDatabase.priceHistory;
  $BarcodeCountersTable get barcodeCounters => attachedDatabase.barcodeCounters;
  ProductsDaoManager get managers => ProductsDaoManager(this);
}

class ProductsDaoManager {
  final _$ProductsDaoMixin _db;
  ProductsDaoManager(this._db);
  $$SuppliersTableTableManager get suppliers =>
      $$SuppliersTableTableManager(_db.attachedDatabase, _db.suppliers);
  $$ProductsTableTableManager get products =>
      $$ProductsTableTableManager(_db.attachedDatabase, _db.products);
  $$StockBalancesTableTableManager get stockBalances =>
      $$StockBalancesTableTableManager(_db.attachedDatabase, _db.stockBalances);
  $$ProductBatchesTableTableManager get productBatches =>
      $$ProductBatchesTableTableManager(
        _db.attachedDatabase,
        _db.productBatches,
      );
  $$StockMovementsTableTableManager get stockMovements =>
      $$StockMovementsTableTableManager(
        _db.attachedDatabase,
        _db.stockMovements,
      );
  $$PriceHistoryTableTableManager get priceHistory =>
      $$PriceHistoryTableTableManager(_db.attachedDatabase, _db.priceHistory);
  $$BarcodeCountersTableTableManager get barcodeCounters =>
      $$BarcodeCountersTableTableManager(
        _db.attachedDatabase,
        _db.barcodeCounters,
      );
}
