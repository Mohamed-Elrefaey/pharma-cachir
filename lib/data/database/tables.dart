import 'package:drift/drift.dart';

/// كل الأسعار والمبالغ تُخزَّن بالقروش (int) لتفادي أخطاء الفاصلة العائمة.
/// كل التواريخ تُخزَّن UTC وتُعرض بتوقيت مصر عبر AppClock.

// ---------------------------------------------------------------------------
// المنتجات
// ---------------------------------------------------------------------------

enum ProductType { withBarcode, withoutBarcode }

@TableIndex(name: 'idx_products_barcode', columns: {#barcode}, unique: true)
@TableIndex(name: 'idx_products_name_ar', columns: {#nameAr})
@TableIndex(name: 'idx_products_category', columns: {#category})
class Products extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get nameAr => text().withLength(min: 1, max: 200)();
  TextColumn get nameEn => text().nullable()();

  /// GTIN خارجي أو كود داخلي مولّد (بادئة 200)
  TextColumn get barcode => text().withLength(min: 1, max: 32)();
  IntColumn get productType => intEnum<ProductType>()();

  IntColumn get costPriceP => integer().withDefault(const Constant(0))();
  IntColumn get salePriceP => integer()();

  TextColumn get category => text().nullable()();
  TextColumn get manufacturer => text().nullable()();
  IntColumn get defaultSupplierId =>
      integer().nullable().references(Suppliers, #id)();

  IntColumn get lowStockThreshold =>
      integer().withDefault(const Constant(10))();
  IntColumn get piecesPerCarton => integer().nullable()();

  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

// ---------------------------------------------------------------------------
// المخزون
// ---------------------------------------------------------------------------

/// رصيد موحّد لكل منتج — مكان واحد (الصيدلية). قد يكون سالبًا (بيع بالسالب).
class StockBalances extends Table {
  IntColumn get productId => integer().references(Products, #id)();
  IntColumn get quantity => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {productId};
}

@TableIndex(
  name: 'idx_batches_product_expiry',
  columns: {#productId, #expiryDate},
)
class ProductBatches extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get productId => integer().references(Products, #id)();
  DateTimeColumn get expiryDate => dateTime()();
  IntColumn get quantity => integer()();
  DateTimeColumn get createdAt => dateTime()();
}

enum StockMovementType {
  initial, // كمية أولية عند إنشاء المنتج
  sale,
  saleReturn,
  goodsReceipt,
  damage, // تالف
  stocktakeAdjustment, // تسوية جرد
  manualAdjustment, // تعديل كمية من شاشة المنتج/المخزون
}

@TableIndex(name: 'idx_movements_product', columns: {#productId})
@TableIndex(name: 'idx_movements_created', columns: {#createdAt})
class StockMovements extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get productId => integer().references(Products, #id)();
  IntColumn get movementType => intEnum<StockMovementType>()();

  /// موجب = إضافة للمخزون، سالب = خصم
  IntColumn get quantityChange => integer()();

  /// نوع ورقم المستند المرجعي (فاتورة/مرتجع/إذن استلام/جرد...)
  TextColumn get referenceType => text().nullable()();
  IntColumn get referenceId => integer().nullable()();

  TextColumn get userName => text().nullable()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

// ---------------------------------------------------------------------------
// الفواتير والمبيعات
// ---------------------------------------------------------------------------

enum InvoiceStatus { completed, held, canceled }

@TableIndex(name: 'idx_invoices_barcode', columns: {#barcode}, unique: true)
@TableIndex(name: 'idx_invoices_shift', columns: {#shiftId})
@TableIndex(name: 'idx_invoices_prescription', columns: {#prescriptionNumber})
@TableIndex(name: 'idx_invoices_created', columns: {#createdAt})
class Invoices extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get shiftId => integer().references(Shifts, #id)();

  /// رقم تسلسلي داخل الوردية
  IntColumn get shiftSerial => integer()();
  TextColumn get barcode => text()();

  TextColumn get prescriptionNumber => text().nullable()();

  IntColumn get subtotalP => integer()();
  IntColumn get discountP => integer().withDefault(const Constant(0))();
  IntColumn get totalP => integer()();

  IntColumn get status => intEnum<InvoiceStatus>()();
  TextColumn get cashierName => text()();
  DateTimeColumn get createdAt => dateTime()();
}

@TableIndex(name: 'idx_invoice_lines_invoice', columns: {#invoiceId})
class InvoiceLines extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get invoiceId => integer().references(Invoices, #id)();
  IntColumn get productId => integer().references(Products, #id)();

  /// لقطة من اسم المنتج وسعره وقت البيع (لا تتأثر بالتعديلات اللاحقة)
  TextColumn get productName => text()();
  IntColumn get unitPriceP => integer()();
  IntColumn get quantity => integer()();
  IntColumn get totalP => integer()();
}

enum PaymentMethod { cash }

class Payments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get invoiceId => integer().references(Invoices, #id)();
  IntColumn get method => intEnum<PaymentMethod>()();
  IntColumn get amountP => integer()();
  DateTimeColumn get createdAt => dateTime()();
}

// ---------------------------------------------------------------------------
// المرتجعات
// ---------------------------------------------------------------------------

@TableIndex(name: 'idx_returns_invoice', columns: {#invoiceId})
class Returns extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get invoiceId => integer().references(Invoices, #id)();
  IntColumn get shiftId => integer().references(Shifts, #id)();
  IntColumn get totalP => integer()();
  TextColumn get cashierName => text()();
  DateTimeColumn get createdAt => dateTime()();
}

class ReturnItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get returnId => integer().references(Returns, #id)();
  IntColumn get invoiceLineId =>
      integer().nullable().references(InvoiceLines, #id)();
  IntColumn get productId => integer().references(Products, #id)();
  TextColumn get productName => text()();
  IntColumn get unitPriceP => integer()();
  IntColumn get quantity => integer()();
  IntColumn get totalP => integer()();
}

// ---------------------------------------------------------------------------
// الورديات
// ---------------------------------------------------------------------------

enum ShiftStatus { open, closed }

enum ShiftCloseReason { manual, crashRecovered }

@TableIndex(name: 'idx_shifts_status', columns: {#status})
class Shifts extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// ترقيم يومي تلقائي (يبدأ من 1 كل يوم بتوقيت مصر)
  IntColumn get dailyNumber => integer()();
  TextColumn get cashierName => text()();
  IntColumn get openingCashP => integer()();

  IntColumn get status => intEnum<ShiftStatus>()();
  IntColumn get closeReason => intEnum<ShiftCloseReason>().nullable()();

  DateTimeColumn get openedAt => dateTime()();
  DateTimeColumn get closedAt => dateTime().nullable()();
}

// ---------------------------------------------------------------------------
// الموردون وطلبيات الشراء
// ---------------------------------------------------------------------------

class Suppliers extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 200)();
  TextColumn get phone => text().nullable()();
  TextColumn get address => text().nullable()();

  /// المستحق على الصيدلية للمورد — يتراكم بالاستلام ويُخصم بالسداد
  IntColumn get creditBalanceP => integer().withDefault(const Constant(0))();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

@TableIndex(name: 'idx_supplier_payments_supplier', columns: {#supplierId})
class SupplierPayments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get supplierId => integer().references(Suppliers, #id)();
  IntColumn get amountP => integer()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

enum PurchaseOrderStatus { pending, partiallyReceived, received, canceled }

@TableIndex(name: 'idx_po_supplier', columns: {#supplierId})
@TableIndex(name: 'idx_po_status', columns: {#status})
class PurchaseOrders extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// إلزامي من اليوم الأول — الطلبية مرتبطة دائمًا بمورد
  IntColumn get supplierId => integer().references(Suppliers, #id)();
  IntColumn get status => intEnum<PurchaseOrderStatus>()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

@TableIndex(name: 'idx_po_items_po', columns: {#purchaseOrderId})
class PoItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get purchaseOrderId => integer().references(PurchaseOrders, #id)();
  IntColumn get productId => integer().references(Products, #id)();
  IntColumn get quantityOrdered => integer()();

  /// يتحدّث مع كل استلام جزئي لحساب المتبقي بدقة على مستوى الصنف
  IntColumn get quantityReceived => integer().withDefault(const Constant(0))();
  IntColumn get expectedCostP => integer().nullable()();
}

// ---------------------------------------------------------------------------
// إذون الاستلام
// ---------------------------------------------------------------------------

@TableIndex(name: 'idx_gr_po', columns: {#purchaseOrderId})
@TableIndex(name: 'idx_gr_supplier', columns: {#supplierId})
class GoodsReceipts extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// nullable — إذن الاستلام قد يكون مستقلًا بدون طلبية شراء
  IntColumn get purchaseOrderId =>
      integer().nullable().references(PurchaseOrders, #id)();
  IntColumn get supplierId => integer().nullable().references(Suppliers, #id)();

  IntColumn get totalCostP => integer()();

  /// «من الدرج»: التكلفة تُخصم من درج وردية الكاشير
  BoolColumn get fromDrawer => boolean().withDefault(const Constant(false))();
  IntColumn get shiftId => integer().nullable().references(Shifts, #id)();

  TextColumn get note => text().nullable()();
  TextColumn get userName => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

@TableIndex(name: 'idx_gr_items_receipt', columns: {#goodsReceiptId})
class GrItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get goodsReceiptId => integer().references(GoodsReceipts, #id)();

  /// nullable — يربط بند الاستلام ببند الطلبية لحساب الاستلام الجزئي
  IntColumn get poItemId => integer().nullable().references(PoItems, #id)();
  IntColumn get productId => integer().references(Products, #id)();
  IntColumn get quantity => integer()();
  IntColumn get unitCostP => integer().nullable()();

  /// تاريخ صلاحية اختياري لكل صنف — يسجّل دفعة عند الاستلام
  DateTimeColumn get expiryDate => dateTime().nullable()();
}

// ---------------------------------------------------------------------------
// الجرد
// ---------------------------------------------------------------------------

class Stocktakes extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get note => text().nullable()();
  TextColumn get userName => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

class StocktakeItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get stocktakeId => integer().references(Stocktakes, #id)();
  IntColumn get productId => integer().references(Products, #id)();
  IntColumn get expectedQty => integer()();
  IntColumn get countedQty => integer()();
}

// ---------------------------------------------------------------------------
// سجل الأسعار
// ---------------------------------------------------------------------------

@TableIndex(name: 'idx_price_history_product', columns: {#productId})
class PriceHistory extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get productId => integer().references(Products, #id)();
  IntColumn get oldPriceP => integer()();
  IntColumn get newPriceP => integer()();
  TextColumn get userName => text().nullable()();
  DateTimeColumn get changedAt => dateTime()();
}

// ---------------------------------------------------------------------------
// المستخدمون والإعدادات والتدقيق
// ---------------------------------------------------------------------------

enum UserRole { owner, cashier }

class Users extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  IntColumn get role => intEnum<UserRole>()();

  /// SHA-256 hex — للمدير فقط؛ الكاشير يعمل دون تسجيل دخول
  TextColumn get pinHash => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}

class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@TableIndex(name: 'idx_audit_created', columns: {#createdAt})
class AuditLog extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get action => text()();
  TextColumn get details => text().nullable()();
  TextColumn get userName => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

/// عدّادات توليد الأكواد الداخلية (بادئة 200) وأرقام المستندات
class BarcodeCounters extends Table {
  TextColumn get counterKey => text()();
  IntColumn get nextValue => integer().withDefault(const Constant(1))();

  @override
  Set<Column> get primaryKey => {counterKey};
}
