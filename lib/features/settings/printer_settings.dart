import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/printing/win_spool.dart';
import '../../core/services/receipt_printer.dart';
import '../../core/theme/app_colors.dart';
import '../../core/time/app_clock.dart';
import '../../data/database/app_database.dart';

final _printersProvider = FutureProvider<List<String>>((ref) async {
  return WinSpool.listPrinters();
});

final _invoicePrinterProvider = StreamProvider<String?>((ref) {
  return ref.watch(databaseProvider).watchSetting(SettingKeys.invoicePrinter);
});

final _labelPrinterProvider = StreamProvider<String?>((ref) {
  return ref.watch(databaseProvider).watchSetting(SettingKeys.labelPrinter);
});

/// إعدادات الطباعة — اختيار واختبار طابعة الفواتير والليبل (PRN-04)
class PrinterSettingsCard extends ConsumerWidget {
  const PrinterSettingsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final printersAsync = ref.watch(_printersProvider);
    final invoicePrinter = ref.watch(_invoicePrinterProvider).valueOrNull;
    final labelPrinter = ref.watch(_labelPrinterProvider).valueOrNull;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.print_rounded, color: AppColors.primary),
                const SizedBox(width: 10),
                Text('الطباعة', style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                IconButton(
                  tooltip: 'تحديث القائمة',
                  onPressed: () => ref.invalidate(_printersProvider),
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            const SizedBox(height: 16),
            printersAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text('تعذّر قراءة الطابعات: $e'),
              data: (printers) {
                if (printers.isEmpty) {
                  return const Text(
                    'لا توجد طابعات مثبّتة على النظام',
                    style: TextStyle(color: AppColors.textMuted),
                  );
                }
                return Column(
                  children: [
                    _printerRow(
                      context,
                      ref,
                      title: 'طابعة الفواتير',
                      icon: Icons.receipt_long_rounded,
                      printers: printers,
                      selected: invoicePrinter,
                      settingKey: SettingKeys.invoicePrinter,
                    ),
                    const SizedBox(height: 16),
                    _printerRow(
                      context,
                      ref,
                      title: 'طابعة الليبل (باركود داخلي)',
                      icon: Icons.label_rounded,
                      printers: printers,
                      selected: labelPrinter,
                      settingKey: SettingKeys.labelPrinter,
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _printerRow(
    BuildContext context,
    WidgetRef ref, {
    required String title,
    required IconData icon,
    required List<String> printers,
    required String? selected,
    required String settingKey,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.textSecondary),
        const SizedBox(width: 10),
        Expanded(flex: 2, child: Text(title)),
        Expanded(
          flex: 3,
          child: DropdownButtonFormField<String>(
            initialValue: printers.contains(selected) ? selected : null,
            isExpanded: true,
            decoration: const InputDecoration(isDense: true),
            hint: const Text('اختر طابعة'),
            items: printers
                .map(
                  (p) => DropdownMenuItem(
                    value: p,
                    child: Text(p, overflow: TextOverflow.ellipsis),
                  ),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) {
                ref.read(databaseProvider).setSetting(settingKey, value);
              }
            },
          ),
        ),
        const SizedBox(width: 12),
        OutlinedButton.icon(
          onPressed: selected == null || selected.isEmpty
              ? null
              : () => _test(context, ref, selected),
          icon: const Icon(Icons.play_arrow_rounded, size: 16),
          label: const Text('اختبار'),
        ),
      ],
    );
  }

  Future<void> _test(
    BuildContext context,
    WidgetRef ref,
    String printer,
  ) async {
    final outcome = await ref.read(receiptPrinterProvider).printTest(printer);
    if (!context.mounted) return;
    final (msg, color) = switch (outcome) {
      PrintOutcome.printed => ('تم إرسال طباعة الاختبار ✓', AppColors.primary),
      PrintOutcome.previewOnly => (
        'وضع المعاينة — لم تُرسل لطابعة فعلية',
        AppColors.warning,
      ),
      PrintOutcome.failed => ('فشل الإرسال للطابعة', AppColors.danger),
    };
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(msg), backgroundColor: color));
  }
}
