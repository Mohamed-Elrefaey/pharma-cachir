import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/time/app_clock.dart';
import '../../data/daos/inventory_dao.dart';

final inventoryDaoProvider = Provider<InventoryDao>((ref) {
  return ref.watch(databaseProvider).inventoryDao;
});

const int kInventoryPageSize = 50;

class InventoryQuery {
  const InventoryQuery({
    this.filter = InventoryFilter.all,
    this.text = '',
    this.page = 0,
  });

  final InventoryFilter filter;
  final String text;
  final int page;

  InventoryQuery copyWith({InventoryFilter? filter, String? text, int? page}) =>
      InventoryQuery(
        filter: filter ?? this.filter,
        text: text ?? this.text,
        page: page ?? this.page,
      );
}

final inventoryQueryProvider = StateProvider<InventoryQuery>(
  (ref) => const InventoryQuery(),
);

final inventoryListProvider = StreamProvider.autoDispose<List<InventoryRow>>((
  ref,
) {
  final query = ref.watch(inventoryQueryProvider);
  final egyptNow = ref.watch(appClockProvider).nowEgypt();
  return ref
      .watch(inventoryDaoProvider)
      .watchInventory(
        filter: query.filter,
        egyptNow: egyptNow,
        query: query.text,
        limit: kInventoryPageSize,
        offset: query.page * kInventoryPageSize,
      );
});

final inventorySummaryProvider = StreamProvider.autoDispose<InventorySummary>((
  ref,
) {
  return ref.watch(inventoryDaoProvider).watchSummary();
});

final expiryBatchesProvider = StreamProvider.autoDispose<List<ExpiryBatchRow>>((
  ref,
) {
  final egyptNow = ref.watch(appClockProvider).nowEgypt();
  return ref.watch(inventoryDaoProvider).watchExpiryBatches(egyptNow);
});
