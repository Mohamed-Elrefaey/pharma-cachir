import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/time/app_clock.dart';
import '../../data/daos/inventory_dao.dart';
import '../../data/daos/reports_dao.dart';
import '../../data/database/app_database.dart';
import '../inventory/inventory_providers.dart';

final reportsDaoProvider = Provider<ReportsDao>((ref) {
  return ref.watch(databaseProvider).reportsDao;
});

/// حدود اليوم/الأسبوع بتوقيت مصر محسوبة كـ UTC
class DayBounds {
  DayBounds(this.todayStartUtc, this.nowUtc);
  final DateTime todayStartUtc;
  final DateTime nowUtc;

  DateTime get weekStartUtc => todayStartUtc.subtract(const Duration(days: 6));
}

DayBounds _bounds(AppClock clock) {
  final nowUtc = clock.nowUtc();
  final egyptNow = clock.nowEgypt();
  final sinceMidnight = Duration(
    hours: egyptNow.hour,
    minutes: egyptNow.minute,
    seconds: egyptNow.second,
    milliseconds: egyptNow.millisecond,
  );
  return DayBounds(nowUtc.subtract(sinceMidnight), nowUtc);
}

final todaySalesProvider = StreamProvider.autoDispose<SalesSummary>((ref) {
  final clock = ref.watch(appClockProvider);
  final b = _bounds(clock);
  return ref
      .watch(reportsDaoProvider)
      .watchSalesSummary(b.todayStartUtc, b.nowUtc);
});

final supplierDebtProvider = StreamProvider.autoDispose<int>((ref) {
  return ref.watch(reportsDaoProvider).watchSupplierDebtTotal();
});

final recentInvoicesProvider = StreamProvider.autoDispose<List<Invoice>>((ref) {
  return ref.watch(reportsDaoProvider).watchRecentInvoices();
});

final lowStockCountProvider = FutureProvider.autoDispose<int>((ref) {
  final egyptNow = ref.watch(appClockProvider).nowEgypt();
  return ref
      .watch(inventoryDaoProvider)
      .countInventory(filter: InventoryFilter.low, egyptNow: egyptNow);
});

final expiringCountProvider = FutureProvider.autoDispose<int>((ref) {
  final egyptNow = ref.watch(appClockProvider).nowEgypt();
  return ref
      .watch(inventoryDaoProvider)
      .countInventory(filter: InventoryFilter.expiring, egyptNow: egyptNow);
});

// -------------------- تقارير الفترة والبحث --------------------

typedef ReportRange = ({DateTime from, DateTime to});

final reportRangeProvider = StateProvider<ReportRange>((ref) {
  final now = ref.read(appClockProvider).nowEgypt();
  return (from: DateTime(now.year, now.month, 1), to: now);
});

final periodReportProvider = FutureProvider.autoDispose<PeriodReport>((ref) {
  final range = ref.watch(reportRangeProvider);
  // نطاق شامل ليوم النهاية
  final toEnd = DateTime(
    range.to.year,
    range.to.month,
    range.to.day,
    23,
    59,
    59,
  );
  return ref
      .watch(reportsDaoProvider)
      .periodReport(range.from.toUtc(), toEnd.toUtc());
});

final prescriptionSearchTermProvider = StateProvider<String>((ref) => '');

final prescriptionResultsProvider = FutureProvider.autoDispose<List<Invoice>>((
  ref,
) {
  final term = ref.watch(prescriptionSearchTermProvider);
  if (term.trim().isEmpty) return Future.value(const []);
  return ref.watch(reportsDaoProvider).searchByPrescription(term.trim());
});

/// سلسلة مبيعات آخر 7 أيام (تُجمّع في Dart)
final weeklySalesProvider = StreamProvider.autoDispose<List<SalesPoint>>((ref) {
  final clock = ref.watch(appClockProvider);
  final b = _bounds(clock);
  final stream = ref
      .watch(reportsDaoProvider)
      .watchInvoicesInRange(b.weekStartUtc, b.nowUtc);
  const dayNames = [
    'الأحد',
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
  ];
  return stream.map((invoices) {
    final buckets = List.filled(7, 0);
    for (final inv in invoices) {
      // فهرس اليوم ضمن النافذة (0 = قبل 6 أيام .. 6 = اليوم)
      final dayIndex = inv.createdAt
          .difference(b.weekStartUtc)
          .inDays
          .clamp(0, 6);
      buckets[dayIndex] += inv.totalP;
    }
    final startWeekday = b.weekStartUtc.toLocal().weekday % 7;
    return [
      for (var i = 0; i < 7; i++)
        SalesPoint(dayNames[(startWeekday + i) % 7], buckets[i]),
    ];
  });
});
