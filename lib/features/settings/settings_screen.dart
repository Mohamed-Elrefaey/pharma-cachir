import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/backup_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/time/app_clock.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../data/database/app_database.dart';
import '../../data/services/demo_data_seeder.dart';
import 'printer_settings.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('الإعدادات', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 20),
        const _PharmacyCard(),
        const SizedBox(height: 16),
        const PrinterSettingsCard(),
        const SizedBox(height: 16),
        const _GeneralCard(),
        const SizedBox(height: 16),
        const _DateTimeCard(),
        const SizedBox(height: 16),
        const _SecurityCard(),
        const SizedBox(height: 16),
        const _BackupCard(),
        const SizedBox(height: 16),
        const _DangerCard(),
      ],
    );
  }
}

Widget _cardShell(
  BuildContext context,
  String title,
  IconData icon,
  List<Widget> children,
) {
  return Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.primary),
              const SizedBox(width: 10),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------------------
// بيانات الصيدلية
// ---------------------------------------------------------------------------

class _PharmacyCard extends ConsumerStatefulWidget {
  const _PharmacyCard();
  @override
  ConsumerState<_PharmacyCard> createState() => _PharmacyCardState();
}

class _PharmacyCardState extends ConsumerState<_PharmacyCard> {
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _cr = TextEditingController();
  final _logo = TextEditingController();
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = ref.read(databaseProvider);
    _name.text = await db.getSetting(SettingKeys.pharmacyName) ?? '';
    _address.text = await db.getSetting(SettingKeys.pharmacyAddress) ?? '';
    _phone.text = await db.getSetting(SettingKeys.pharmacyPhone) ?? '';
    _cr.text = await db.getSetting(SettingKeys.commercialRegister) ?? '';
    _logo.text = await db.getSetting(SettingKeys.logoPath) ?? '';
    if (mounted) setState(() => _loaded = true);
  }

  Future<void> _save() async {
    final db = ref.read(databaseProvider);
    await db.setSetting(SettingKeys.pharmacyName, _name.text.trim());
    await db.setSetting(SettingKeys.pharmacyAddress, _address.text.trim());
    await db.setSetting(SettingKeys.pharmacyPhone, _phone.text.trim());
    await db.setSetting(SettingKeys.commercialRegister, _cr.text.trim());
    await db.setSetting(SettingKeys.logoPath, _logo.text.trim());
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حفظ بيانات الصيدلية'),
          backgroundColor: AppColors.primaryFill,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return _cardShell(context, 'بيانات الصيدلية', Icons.storefront_rounded, [
        const Center(child: CircularProgressIndicator()),
      ]);
    }
    return _cardShell(context, 'بيانات الصيدلية', Icons.storefront_rounded, [
      Row(
        children: [
          Expanded(child: _f(_name, 'اسم الصيدلية')),
          const SizedBox(width: 12),
          Expanded(child: _f(_phone, 'الهاتف')),
        ],
      ),
      const SizedBox(height: 12),
      _f(_address, 'العنوان'),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(child: _f(_cr, 'السجل التجاري')),
          const SizedBox(width: 12),
          Expanded(child: _f(_logo, 'مسار الشعار (صورة)')),
        ],
      ),
      const SizedBox(height: 16),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: ElevatedButton.icon(
          onPressed: _save,
          icon: const Icon(Icons.save_rounded, size: 18),
          label: const Text('حفظ'),
        ),
      ),
    ]);
  }

  Widget _f(TextEditingController c, String label) => TextField(
    controller: c,
    decoration: InputDecoration(labelText: label, isDense: true),
  );

  @override
  void dispose() {
    for (final c in [_name, _address, _phone, _cr, _logo]) {
      c.dispose();
    }
    super.dispose();
  }
}

// ---------------------------------------------------------------------------
// عام: تنبيهات نقص الكمية
// ---------------------------------------------------------------------------

class _GeneralCard extends ConsumerWidget {
  const _GeneralCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    return _cardShell(context, 'تنبيهات المخزون', Icons.notifications_rounded, [
      StreamBuilder<String?>(
        stream: db.watchSetting(SettingKeys.lowStockWarnings),
        builder: (context, snap) {
          final on = (snap.data ?? '1') != '0';
          return SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('تحذيرات نقص الكمية عند البيع'),
            subtitle: const Text(
              'عند الإيقاف يُخصم العجز تلقائيًا دون أي تحذير',
              style: TextStyle(fontSize: 12),
            ),
            value: on,
            onChanged: (v) =>
                db.setSetting(SettingKeys.lowStockWarnings, v ? '1' : '0'),
          );
        },
      ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// التاريخ والوقت اليدوي
// ---------------------------------------------------------------------------

class _DateTimeCard extends ConsumerStatefulWidget {
  const _DateTimeCard();
  @override
  ConsumerState<_DateTimeCard> createState() => _DateTimeCardState();
}

class _DateTimeCardState extends ConsumerState<_DateTimeCard> {
  @override
  Widget build(BuildContext context) {
    final now = ref.watch(appClockProvider).nowEgypt();
    return _cardShell(context, 'التاريخ والوقت', Icons.schedule_rounded, [
      Text(
        'الوقت الحالي للنظام: ${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
        style: const TextStyle(color: AppColors.textSecondary),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          OutlinedButton.icon(
            onPressed: _pick,
            icon: const Icon(Icons.edit_calendar_rounded, size: 18),
            label: const Text('ضبط يدوي'),
          ),
          const SizedBox(width: 12),
          TextButton(
            onPressed: () async {
              await ref.read(appClockProvider).resetToDeviceTime();
              if (mounted) setState(() {});
            },
            child: const Text('إعادة لساعة الجهاز'),
          ),
        ],
      ),
    ]);
  }

  Future<void> _pick() async {
    final clock = ref.read(appClockProvider);
    final current = clock.nowEgypt();
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null) return;
    await clock.setManualDateTime(
      DateTime(date.year, date.month, date.day, time.hour, time.minute),
    );
    if (mounted) setState(() {});
  }
}

// ---------------------------------------------------------------------------
// الأمان: تغيير PIN
// ---------------------------------------------------------------------------

class _SecurityCard extends ConsumerStatefulWidget {
  const _SecurityCard();
  @override
  ConsumerState<_SecurityCard> createState() => _SecurityCardState();
}

class _SecurityCardState extends ConsumerState<_SecurityCard> {
  final _current = TextEditingController();
  final _new = TextEditingController();

  Future<void> _change() async {
    final db = ref.read(databaseProvider);
    if (!await db.verifyOwnerPin(_current.text)) {
      _toast('الرقم الحالي غير صحيح', error: true);
      return;
    }
    if (_new.text.length < 4) {
      _toast('الرقم الجديد يجب ألا يقل عن 4 أرقام', error: true);
      return;
    }
    await db.changeOwnerPin(_new.text);
    _current.clear();
    _new.clear();
    _toast('تم تغيير الرقم السري');
  }

  void _toast(String m, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(m),
        backgroundColor: error ? AppColors.dangerFill : AppColors.primaryFill,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _cardShell(context, 'الأمان', Icons.lock_rounded, [
      Row(
        children: [
          Expanded(child: _pin(_current, 'الرقم الحالي')),
          const SizedBox(width: 12),
          Expanded(child: _pin(_new, 'الرقم الجديد')),
          const SizedBox(width: 12),
          ElevatedButton(onPressed: _change, child: const Text('تغيير')),
        ],
      ),
    ]);
  }

  Widget _pin(TextEditingController c, String label) => TextField(
    controller: c,
    obscureText: true,
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    decoration: InputDecoration(labelText: label, isDense: true),
  );

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    super.dispose();
  }
}

// ---------------------------------------------------------------------------
// النسخ الاحتياطي
// ---------------------------------------------------------------------------

class _BackupCard extends ConsumerStatefulWidget {
  const _BackupCard();
  @override
  ConsumerState<_BackupCard> createState() => _BackupCardState();
}

class _BackupCardState extends ConsumerState<_BackupCard> {
  List<BackupInfo> _backups = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final list = await ref.read(backupServiceProvider).listBackups();
    if (mounted) setState(() => _backups = list);
  }

  Future<void> _backupNow() async {
    setState(() => _busy = true);
    final egyptNow = ref.read(appClockProvider).nowEgypt();
    await ref.read(backupServiceProvider).backupNow(egyptNow: egyptNow);
    await _refresh();
    if (mounted) {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم إنشاء نسخة احتياطية'),
          backgroundColor: AppColors.primaryFill,
        ),
      );
    }
  }

  Future<void> _restore(BackupInfo info) async {
    final ok = await showConfirmDialog(
      context,
      title: 'استعادة نسخة',
      message:
          'سيتم استبدال البيانات الحالية بنسخة ${info.name}. يجب إعادة تشغيل البرنامج بعدها. متابعة؟',
      confirmLabel: 'استعادة',
      destructive: true,
    );
    if (!ok) return;
    final done = await ref.read(backupServiceProvider).restore(info.file);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            done
                ? 'تمت الاستعادة — أعد تشغيل البرنامج الآن'
                : 'تعذّرت الاستعادة',
          ),
          backgroundColor: done ? AppColors.warningFill : AppColors.dangerFill,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return _cardShell(context, 'النسخ الاحتياطي', Icons.backup_rounded, [
      Row(
        children: [
          ElevatedButton.icon(
            onPressed: _busy ? null : _backupNow,
            icon: const Icon(Icons.save_rounded, size: 18),
            label: const Text('نسخة احتياطية الآن'),
          ),
          const SizedBox(width: 12),
          const Text(
            'آخر 7 نسخ محفوظة تلقائيًا',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (_backups.isEmpty)
        const Text(
          'لا توجد نسخ بعد',
          style: TextStyle(color: AppColors.textMuted),
        )
      else
        ..._backups.map(
          (b) => ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.archive_rounded, size: 20),
            title: Text(b.name),
            subtitle: Text(
              '${(b.sizeBytes / 1024).toStringAsFixed(0)} كيلوبايت',
            ),
            trailing: TextButton(
              onPressed: () => _restore(b),
              child: const Text('استعادة'),
            ),
          ),
        ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// منطقة الخطر: إعادة الضبط
// ---------------------------------------------------------------------------

class _DangerCard extends ConsumerWidget {
  const _DangerCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      color: AppColors.danger.withValues(alpha: .06),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.warning_rounded, color: AppColors.danger),
                SizedBox(width: 10),
                Text(
                  'إعادة ضبط النظام',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.dangerText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'حذف كل البيانات نهائيًا (منتجات، فواتير، موردون...).',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => _reset(context, ref),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.dangerText,
                side: const BorderSide(color: AppColors.danger),
              ),
              icon: const Icon(Icons.delete_forever_rounded, size: 18),
              label: const Text('إعادة ضبط شاملة'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _seedDemo(context, ref),
              icon: const Icon(Icons.science_rounded, size: 18),
              label: const Text('تحميل بيانات تجريبية'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _seedDemo(BuildContext context, WidgetRef ref) async {
    final db = ref.read(databaseProvider);
    if (await db.shiftsDao.currentOpenShift() != null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('أغلق الوردية المفتوحة أولًا'),
            backgroundColor: AppColors.warningFill,
          ),
        );
      }
      return;
    }
    if (!context.mounted) return;
    final ok = await showConfirmDialog(
      context,
      title: 'بيانات تجريبية',
      message:
          'سيتم إضافة موردين ومنتجات وطلبيات وورديات ومبيعات وهمية '
          'لآخر أسبوعين. يُفضَّل استخدامها على نظام فارغ.',
      confirmLabel: 'تحميل',
    );
    if (!ok) return;
    await DemoDataSeeder.seed(db, nowUtc: ref.read(appClockProvider).nowUtc());
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم تحميل البيانات التجريبية'),
          backgroundColor: AppColors.primaryFill,
        ),
      );
    }
  }

  Future<void> _reset(BuildContext context, WidgetRef ref) async {
    final first = await showConfirmDialog(
      context,
      title: 'تأكيد أول',
      message: 'هل أنت متأكد من حذف كل البيانات؟ لا يمكن التراجع.',
      confirmLabel: 'متابعة',
      destructive: true,
    );
    if (!first || !context.mounted) return;
    final second = await showConfirmDialog(
      context,
      title: 'تأكيد نهائي',
      message: 'سيتم مسح كل شيء نهائيًا. اضغط «حذف الكل» للتأكيد.',
      confirmLabel: 'حذف الكل',
      destructive: true,
    );
    if (!second) return;
    // نسخة احتياطية وقائية قبل المسح
    final egyptNow = ref.read(appClockProvider).nowEgypt();
    await ref.read(backupServiceProvider).backupNow(egyptNow: egyptNow);
    await ref.read(databaseProvider).resetAllData();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم مسح البيانات (مع نسخة احتياطية وقائية)'),
          backgroundColor: AppColors.warningFill,
        ),
      );
    }
  }
}
