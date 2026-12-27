import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/money.dart';
import '../../data/daos/shifts_dao.dart';

/// عرض تقرير Z عند إغلاق الوردية (قابل للطباعة في المرحلة 3)
Future<void> showZReportDialog(
  BuildContext context, {
  required ShiftZReport report,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ZReportDialog(report: report),
  );
}

class _ZReportDialog extends StatelessWidget {
  const _ZReportDialog({required this.report});

  final ShiftZReport report;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Column(
                  children: [
                    const Icon(
                      Icons.summarize_rounded,
                      size: 44,
                      color: AppColors.primary,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'تقرير الوردية (Z)',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      'وردية ${report.shift.dailyNumber} — ${report.shift.cashierName}',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _row('رأس المال الافتتاحي', report.shift.openingCashP),
              _row('عدد الفواتير', report.invoiceCount, isCount: true),
              _row('إجمالي المبيعات', report.salesTotalP),
              _row('إجمالي الخصومات', report.discountsTotalP),
              _row('المرتجعات', report.returnsTotalP),
              _row('مشتريات من الدرج', report.drawerPurchasesP),
              const Divider(height: 28),
              _row('المتوقع في الدرج', report.expectedCashP, highlight: true),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.check_rounded, size: 18),
                label: const Text('تم'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(
    String label,
    int value, {
    bool isCount = false,
    bool highlight = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              color: highlight
                  ? AppColors.textPrimary
                  : AppColors.textSecondary,
              fontWeight: highlight ? FontWeight.w700 : FontWeight.w400,
              fontSize: highlight ? 16 : 14,
            ),
          ),
          const Spacer(),
          Text(
            isCount ? '$value' : Money.format(value),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: highlight ? 18 : 14,
              color: highlight ? AppColors.primary : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
