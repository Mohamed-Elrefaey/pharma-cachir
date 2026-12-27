import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/money.dart';
import 'reports_providers.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  final _prescription = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final range = ref.watch(reportRangeProvider);
    final report = ref.watch(periodReportProvider);
    final results = ref.watch(prescriptionResultsProvider);

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('التقارير', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 20),
        // اختيار الفترة
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                const Icon(Icons.date_range_rounded, color: AppColors.primary),
                const SizedBox(width: 12),
                Text('من', style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(width: 8),
                _dateButton(range.from, (d) {
                  ref.read(reportRangeProvider.notifier).state = (
                    from: d,
                    to: range.to,
                  );
                }),
                const SizedBox(width: 16),
                Text('إلى', style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(width: 8),
                _dateButton(range.to, (d) {
                  ref.read(reportRangeProvider.notifier).state = (
                    from: range.from,
                    to: d,
                  );
                }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        report.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Text('خطأ: $e'),
          data: (r) => Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              _metric(
                'المبيعات',
                Money.format(r.salesP),
                AppColors.primary,
                Icons.trending_up_rounded,
              ),
              _metric(
                'عدد الفواتير',
                '${r.salesCount}',
                AppColors.secondary,
                Icons.receipt_long_rounded,
              ),
              _metric(
                'الخصومات',
                Money.format(r.discountsP),
                AppColors.warning,
                Icons.percent_rounded,
              ),
              _metric(
                'المرتجعات',
                Money.format(r.returnsP),
                AppColors.danger,
                Icons.assignment_return_rounded,
              ),
              _metric(
                'التالف (قطع)',
                '${r.damageQty}',
                AppColors.textMuted,
                Icons.delete_sweep_rounded,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        // البحث برقم الروشتة (RPT-05 / معيار #6)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'البحث في الفواتير برقم الروشتة',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _prescription,
                  onChanged: (v) =>
                      ref.read(prescriptionSearchTermProvider.notifier).state =
                          v,
                  decoration: const InputDecoration(
                    hintText: 'أدخل رقم الروشتة...',
                    prefixIcon: Icon(Icons.description_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                results.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Text('خطأ: $e'),
                  data: (list) {
                    if (_prescription.text.trim().isEmpty) {
                      return const SizedBox.shrink();
                    }
                    if (list.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'لا توجد فواتير بهذا الرقم',
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      );
                    }
                    return Column(
                      children: list
                          .map(
                            (inv) => ListTile(
                              leading: const Icon(
                                Icons.receipt_rounded,
                                color: AppColors.primary,
                              ),
                              title: Text(
                                'فاتورة #${inv.shiftSerial} — ${Money.format(inv.totalP)}',
                              ),
                              subtitle: Text(
                                'روشتة: ${inv.prescriptionNumber}',
                              ),
                              trailing: Text(
                                inv.barcode,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _dateButton(DateTime date, ValueChanged<DateTime> onPick) {
    return OutlinedButton.icon(
      onPressed: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: date,
          firstDate: DateTime(2020),
          lastDate: DateTime(2100),
        );
        if (picked != null) onPick(picked);
      },
      icon: const Icon(Icons.calendar_today_rounded, size: 16),
      label: Text(
        '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}',
      ),
    );
  }

  Widget _metric(String title, String value, Color color, IconData icon) {
    return Container(
      width: 200,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          Text(title, style: const TextStyle(color: AppColors.textSecondary)),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _prescription.dispose();
    super.dispose();
  }
}
