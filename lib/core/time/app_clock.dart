import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/app_database.dart';
import 'egypt_time.dart';

/// ساعة النظام الداخلية — متطلب «تاريخ/وقت يدوي داخلي يتقدّم مع الوقت
/// ويُحفظ عبر إعادة التشغيل».
///
/// كل الكود يقرأ الوقت من هنا حصريًا؛ ممنوع استخدام DateTime.now() مباشرة
/// في منطق العمل حتى تعمل حسابات الصلاحية والترقيم اليومي بشكل موحّد.
class AppClock {
  AppClock(this._db);

  final AppDatabase _db;
  Duration _offset = Duration.zero;

  Future<void> init() async {
    final raw = await _db.getSetting(SettingKeys.clockOffsetMs);
    _offset = Duration(milliseconds: int.tryParse(raw ?? '0') ?? 0);
  }

  /// اللحظة الحالية بحسب ساعة النظام الداخلية (UTC)
  DateTime nowUtc() => DateTime.now().toUtc().add(_offset);

  /// اللحظة الحالية بتوقيت مصر — تُستخدم للعرض وكل حسابات الصلاحية والأيام
  DateTime nowEgypt() => EgyptTime.fromUtc(nowUtc());

  /// ضبط يدوي للتاريخ/الوقت — يُحفظ كإزاحة وتستمر الساعة بالتقدّم طبيعيًا
  Future<void> setManualDateTime(DateTime desiredEgyptTime) async {
    // نحسب الإزاحة بحيث يصبح nowEgypt() مساويًا للوقت المطلوب
    final currentEgypt = EgyptTime.fromUtc(DateTime.now().toUtc());
    final delta = desiredEgyptTime.difference(currentEgypt);
    _offset = _offset + delta;
    await _db.setSetting(
      SettingKeys.clockOffsetMs,
      _offset.inMilliseconds.toString(),
    );
  }

  Future<void> resetToDeviceTime() async {
    _offset = Duration.zero;
    await _db.setSetting(SettingKeys.clockOffsetMs, '0');
  }
}

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final appClockProvider = Provider<AppClock>((ref) {
  return AppClock(ref.watch(databaseProvider));
});
