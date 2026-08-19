// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'shifts_dao.dart';

// ignore_for_file: type=lint
mixin _$ShiftsDaoMixin on DatabaseAccessor<AppDatabase> {
  $ShiftsTable get shifts => attachedDatabase.shifts;
  $InvoicesTable get invoices => attachedDatabase.invoices;
  $ReturnsTable get returns => attachedDatabase.returns;
  $SuppliersTable get suppliers => attachedDatabase.suppliers;
  $PurchaseOrdersTable get purchaseOrders => attachedDatabase.purchaseOrders;
  $GoodsReceiptsTable get goodsReceipts => attachedDatabase.goodsReceipts;
  ShiftsDaoManager get managers => ShiftsDaoManager(this);
}

class ShiftsDaoManager {
  final _$ShiftsDaoMixin _db;
  ShiftsDaoManager(this._db);
  $$ShiftsTableTableManager get shifts =>
      $$ShiftsTableTableManager(_db.attachedDatabase, _db.shifts);
  $$InvoicesTableTableManager get invoices =>
      $$InvoicesTableTableManager(_db.attachedDatabase, _db.invoices);
  $$ReturnsTableTableManager get returns =>
      $$ReturnsTableTableManager(_db.attachedDatabase, _db.returns);
  $$SuppliersTableTableManager get suppliers =>
      $$SuppliersTableTableManager(_db.attachedDatabase, _db.suppliers);
  $$PurchaseOrdersTableTableManager get purchaseOrders =>
      $$PurchaseOrdersTableTableManager(
        _db.attachedDatabase,
        _db.purchaseOrders,
      );
  $$GoodsReceiptsTableTableManager get goodsReceipts =>
      $$GoodsReceiptsTableTableManager(_db.attachedDatabase, _db.goodsReceipts);
}
