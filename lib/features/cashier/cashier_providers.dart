import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/time/app_clock.dart';
import '../../data/daos/sales_dao.dart';
import '../../data/daos/shifts_dao.dart';
import '../../data/database/app_database.dart';

final salesDaoProvider = Provider<SalesDao>((ref) {
  return ref.watch(databaseProvider).salesDao;
});

final shiftsDaoProvider = Provider<ShiftsDao>((ref) {
  return ref.watch(databaseProvider).shiftsDao;
});

/// الوردية المفتوحة حاليًا (بث حي) — بوابة البيع
final openShiftProvider = StreamProvider<Shift?>((ref) {
  return ref.watch(shiftsDaoProvider).watchOpenShift();
});

final heldInvoicesProvider = StreamProvider<List<Invoice>>((ref) {
  return ref.watch(salesDaoProvider).watchHeldInvoices();
});

/// هل عُولج كشف استرداد الوردية بعد الانهيار في هذه الجلسة؟
final shiftRecoveryHandledProvider = StateProvider<bool>((ref) => false);
