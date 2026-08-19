import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/time/app_clock.dart';
import '../../data/daos/suppliers_dao.dart';
import '../../data/database/app_database.dart';
import '../../data/database/tables.dart';

final suppliersDaoProvider = Provider<SuppliersDao>((ref) {
  return ref.watch(databaseProvider).suppliersDao;
});

final supplierSearchProvider = StateProvider<String>((ref) => '');

final suppliersListProvider =
    StreamProvider.autoDispose<List<Supplier>>((ref) {
  final query = ref.watch(supplierSearchProvider);
  return ref.watch(suppliersDaoProvider).watchSuppliers(query: query);
});

final supplierPaymentsProvider =
    StreamProvider.autoDispose.family<List<SupplierPayment>, int>((ref, id) {
  return ref.watch(suppliersDaoProvider).watchPayments(id);
});

// -------------------- طلبيات الشراء --------------------

class PoFilter {
  const PoFilter({this.status, this.supplierId});
  final PurchaseOrderStatus? status;
  final int? supplierId;

  PoFilter copyWith({
    Object? status = _s,
    Object? supplierId = _s,
  }) =>
      PoFilter(
        status: status == _s ? this.status : status as PurchaseOrderStatus?,
        supplierId: supplierId == _s ? this.supplierId : supplierId as int?,
      );

  static const _s = Object();
}

final poFilterProvider = StateProvider<PoFilter>((ref) => const PoFilter());

final purchaseOrdersProvider =
    StreamProvider.autoDispose<List<PurchaseOrder>>((ref) {
  final filter = ref.watch(poFilterProvider);
  return ref.watch(suppliersDaoProvider).watchPurchaseOrders(
        status: filter.status,
        supplierId: filter.supplierId,
      );
});

final poItemsProvider =
    FutureProvider.autoDispose.family<List<PoItemView>, int>((ref, poId) {
  return ref.watch(suppliersDaoProvider).poItemsOf(poId);
});

/// خريطة معرّف المورد → اسمه، للعرض في قوائم الطلبيات
final supplierNamesProvider = FutureProvider.autoDispose<Map<int, String>>(
    (ref) async {
  final suppliers = await ref.watch(suppliersListProvider.future);
  return {for (final s in suppliers) s.id: s.name};
});
