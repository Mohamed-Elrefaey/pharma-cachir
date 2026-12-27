import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/time/app_clock.dart';
import '../../data/database/app_database.dart';
import '../../data/database/tables.dart';
import 'create_po_dialog.dart';
import 'receive_po_dialog.dart';
import 'suppliers_providers.dart';

class PurchaseOrdersScreen extends ConsumerWidget {
  const PurchaseOrdersScreen({super.key});

  static const _statusLabels = {
    PurchaseOrderStatus.pending: 'معلّقة',
    PurchaseOrderStatus.partiallyReceived: 'مستلمة جزئيًا',
    PurchaseOrderStatus.received: 'مستلمة بالكامل',
    PurchaseOrderStatus.canceled: 'ملغاة',
  };

  static (Color, IconData) _statusStyle(PurchaseOrderStatus s) => switch (s) {
    PurchaseOrderStatus.pending => (AppColors.warning, Icons.schedule_rounded),
    PurchaseOrderStatus.partiallyReceived => (
      AppColors.secondary,
      Icons.incomplete_circle_rounded,
    ),
    PurchaseOrderStatus.received => (
      AppColors.primary,
      Icons.check_circle_rounded,
    ),
    PurchaseOrderStatus.canceled => (AppColors.textMuted, Icons.cancel_rounded),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(purchaseOrdersProvider);
    final filter = ref.watch(poFilterProvider);
    final names = ref.watch(supplierNamesProvider).valueOrNull ?? {};

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'طلبيات الشراء',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const Spacer(),
              ElevatedButton.icon(
                onPressed: () => showCreatePoDialog(context),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('طلبية جديدة'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('الكل'),
                selected: filter.status == null,
                onSelected: (_) => ref.read(poFilterProvider.notifier).state =
                    filter.copyWith(status: null),
              ),
              ..._statusLabels.entries.map(
                (e) => ChoiceChip(
                  label: Text(e.value),
                  selected: filter.status == e.key,
                  onSelected: (_) => ref.read(poFilterProvider.notifier).state =
                      filter.copyWith(status: e.key),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Card(
              child: async.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('خطأ: $e')),
                data: (orders) => orders.isEmpty
                    ? _empty(context)
                    : ListView.separated(
                        itemCount: orders.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, i) =>
                            _row(context, ref, orders[i], names),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.receipt_long_outlined,
          size: 56,
          color: AppColors.textMuted,
        ),
        const SizedBox(height: 12),
        Text('لا توجد طلبيات', style: Theme.of(context).textTheme.titleMedium),
      ],
    ),
  );

  Widget _row(
    BuildContext context,
    WidgetRef ref,
    PurchaseOrder po,
    Map<int, String> names,
  ) {
    final (color, icon) = _statusStyle(po.status);
    final canReceive =
        po.status == PurchaseOrderStatus.pending ||
        po.status == PurchaseOrderStatus.partiallyReceived;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 14),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'طلبية #${po.id}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  names[po.supplierId] ?? 'مورد',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: color.withValues(alpha: .14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _statusLabels[po.status]!,
                style: TextStyle(
                  color: AppColors.textOn(color),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          if (canReceive)
            FilledButton.tonalIcon(
              onPressed: () => showReceivePoDialog(context, po),
              icon: const Icon(Icons.inventory_rounded, size: 16),
              label: const Text('استلام'),
            ),
          if (po.status == PurchaseOrderStatus.pending)
            IconButton(
              tooltip: 'إلغاء الطلبية',
              icon: const Icon(
                Icons.cancel_outlined,
                size: 18,
                color: AppColors.danger,
              ),
              onPressed: () => _cancel(context, ref, po),
            ),
        ],
      ),
    );
  }

  Future<void> _cancel(
    BuildContext context,
    WidgetRef ref,
    PurchaseOrder po,
  ) async {
    final ok = await showConfirmDialog(
      context,
      title: 'إلغاء الطلبية',
      message: 'إلغاء طلبية #${po.id}؟',
      confirmLabel: 'إلغاء الطلبية',
      destructive: true,
    );
    if (!ok) return;
    final now = ref.read(appClockProvider).nowUtc();
    await ref.read(suppliersDaoProvider).cancelPurchaseOrder(po.id, now);
  }
}
