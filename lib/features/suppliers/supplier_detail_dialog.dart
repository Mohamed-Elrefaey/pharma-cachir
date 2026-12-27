import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/time/app_clock.dart';
import '../../core/utils/money.dart';
import '../../data/database/app_database.dart';
import 'suppliers_providers.dart';

/// تفاصيل المورد + سجل مدفوعاته + تسجيل دفعة (SUP-02/04)
Future<void> showSupplierDetailDialog(BuildContext context, Supplier supplier) {
  return showDialog<void>(
    context: context,
    builder: (_) => _SupplierDetailDialog(supplierId: supplier.id),
  );
}

class _SupplierDetailDialog extends ConsumerWidget {
  const _SupplierDetailDialog({required this.supplierId});
  final int supplierId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // نقرأ المورد المحدّث من قائمة البث لعرض الرصيد الحي
    final supplier = ref
        .watch(suppliersListProvider)
        .valueOrNull
        ?.where((s) => s.id == supplierId)
        .firstOrNull;
    final payments = ref.watch(supplierPaymentsProvider(supplierId));

    if (supplier == null) {
      return const Dialog(
        child: Padding(
          padding: EdgeInsets.all(40),
          child: CircularProgressIndicator(),
        ),
      );
    }

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 600),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.business_rounded,
                      color: AppColors.onPrimary,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          supplier.name,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        if (supplier.phone != null)
                          Text(
                            supplier.phone!,
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            _creditCard(context, supplier),
            const Divider(height: 1),
            Expanded(
              child: payments.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('خطأ: $e')),
                data: (list) => list.isEmpty
                    ? const Center(
                        child: Text(
                          'لا توجد مدفوعات مسجّلة',
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: list.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, i) {
                          final p = list[i];
                          return ListTile(
                            leading: const Icon(
                              Icons.payments_rounded,
                              color: AppColors.primary,
                            ),
                            title: Text(
                              Money.format(p.amountP),
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(p.note ?? 'دفعة للمورد'),
                            trailing: Text(
                              _fmt(p.createdAt),
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textMuted,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fmt(DateTime utc) {
    final e = utc.toLocal();
    return '${e.year}/${e.month.toString().padLeft(2, '0')}/${e.day.toString().padLeft(2, '0')}';
  }

  Widget _creditCard(BuildContext context, Supplier supplier) {
    final owed = supplier.creditBalanceP;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: (owed > 0 ? AppColors.warning : AppColors.primary).withValues(
            alpha: .12,
          ),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'المستحق على الصيدلية',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 4),
                Text(
                  Money.format(owed),
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: owed > 0 ? AppColors.warning : AppColors.primary,
                  ),
                ),
              ],
            ),
            const Spacer(),
            ElevatedButton.icon(
              onPressed: owed <= 0 ? null : () => _pay(context, supplier),
              icon: const Icon(Icons.add_card_rounded, size: 18),
              label: const Text('تسجيل دفعة'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pay(BuildContext context, Supplier supplier) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _PaymentDialog(supplier: supplier),
    );
  }
}

class _PaymentDialog extends ConsumerStatefulWidget {
  const _PaymentDialog({required this.supplier});
  final Supplier supplier;

  @override
  ConsumerState<_PaymentDialog> createState() => _PaymentState();
}

class _PaymentState extends ConsumerState<_PaymentDialog> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  bool _saving = false;

  Future<void> _save() async {
    final amountP = Money.parseToPiasters(_amount.text);
    if (amountP == null || amountP <= 0 || _saving) return;
    setState(() => _saving = true);
    final now = ref.read(appClockProvider).nowUtc();
    await ref
        .read(suppliersDaoProvider)
        .recordPayment(
          supplierId: widget.supplier.id,
          amountP: amountP,
          note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          nowUtc: now,
        );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('تسجيل دفعة — ${widget.supplier.name}'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'المستحق حاليًا: ${Money.format(widget.supplier.creditBalanceP)}',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _amount,
              autofocus: true,
              keyboardType: TextInputType.number,
              onSubmitted: (_) => _save(),
              decoration: const InputDecoration(
                labelText: 'المبلغ المدفوع (ج.م)',
                prefixIcon: Icon(Icons.payments_rounded),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _note,
              decoration: const InputDecoration(
                labelText: 'ملاحظة (اختياري)',
                prefixIcon: Icon(Icons.notes_rounded),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: const Text('تسجيل'),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }
}
