import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/money.dart';
import '../../data/daos/reports_dao.dart';
import '../cashier/cashier_providers.dart';
import 'reports_providers.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todaySales = ref.watch(todaySalesProvider).valueOrNull;
    final debt = ref.watch(supplierDebtProvider).valueOrNull ?? 0;
    final low = ref.watch(lowStockCountProvider).valueOrNull ?? 0;
    final expiring = ref.watch(expiringCountProvider).valueOrNull ?? 0;
    final shift = ref.watch(openShiftProvider).valueOrNull;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('الرئيسية', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 20),
        // بطاقات المؤشرات
        LayoutBuilder(
          builder: (context, c) {
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                _StatCard(
                  width: (c.maxWidth - 48) / 4,
                  title: 'مبيعات اليوم',
                  value: Money.format(todaySales?.totalP ?? 0),
                  icon: Icons.trending_up_rounded,
                  color: AppColors.primary,
                ),
                _StatCard(
                  width: (c.maxWidth - 48) / 4,
                  title: 'فواتير اليوم',
                  value: '${todaySales?.count ?? 0}',
                  icon: Icons.receipt_long_rounded,
                  color: AppColors.secondary,
                ),
                _StatCard(
                  width: (c.maxWidth - 48) / 4,
                  title: 'أصناف منخفضة',
                  value: '$low',
                  icon: Icons.warning_amber_rounded,
                  color: AppColors.warning,
                ),
                _StatCard(
                  width: (c.maxWidth - 48) / 4,
                  title: 'قاربت الانتهاء',
                  value: '$expiring',
                  icon: Icons.schedule_rounded,
                  color: AppColors.danger,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 3, child: _chartCard(context, ref)),
            const SizedBox(width: 16),
            Expanded(
              flex: 2,
              child: Column(
                children: [
                  _debtCard(context, debt),
                  const SizedBox(height: 16),
                  _shiftCard(context, shift),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _recentCard(context, ref),
      ],
    );
  }

  Widget _chartCard(BuildContext context, WidgetRef ref) {
    final series = ref.watch(weeklySalesProvider).valueOrNull ?? [];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'مبيعات آخر 7 أيام',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 200,
              child: series.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : _BarChart(series: series),
            ),
          ],
        ),
      ),
    );
  }

  Widget _debtCard(BuildContext context, int debt) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: .14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.account_balance_wallet_rounded,
                color: AppColors.warning,
              ),
            ),
            const SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'ديون الموردين',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 4),
                Text(
                  Money.format(debt),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _shiftCard(BuildContext context, shift) {
    final open = shift != null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: (open ? AppColors.primary : AppColors.textMuted)
                    .withValues(alpha: .14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.badge_rounded,
                color: open ? AppColors.primary : AppColors.textMuted,
              ),
            ),
            const SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'الوردية',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 4),
                Text(
                  open ? 'مفتوحة — ${shift.cashierName}' : 'لا توجد وردية',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _recentCard(BuildContext context, WidgetRef ref) {
    final recent = ref.watch(recentInvoicesProvider).valueOrNull ?? [];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'آخر المعاملات',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            if (recent.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  'لا توجد معاملات بعد',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              )
            else
              ...recent.map(
                (inv) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.receipt_rounded,
                        size: 18,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'فاتورة #${inv.shiftSerial}',
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                      if (inv.prescriptionNumber != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          'روشتة ${inv.prescriptionNumber}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                      const Spacer(),
                      Text(
                        Money.format(inv.totalP),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.width,
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  final double width;
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width < 180 ? 180 : width,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color),
          ),
          const SizedBox(height: 16),
          Text(
            value,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(title, style: const TextStyle(color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}

class _BarChart extends StatelessWidget {
  const _BarChart({required this.series});
  final List<SalesPoint> series;

  @override
  Widget build(BuildContext context) {
    final maxVal = series.fold<int>(1, (m, p) => p.totalP > m ? p.totalP : m);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: series.map((p) {
        final ratio = p.totalP / maxVal;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    p.totalP > 0 ? Money.formatBare(p.totalP) : '',
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  height: (ratio * 130).clamp(4, 130),
                  decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  p.label,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}
