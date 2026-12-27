import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/money.dart';
import '../../data/daos/sales_dao.dart';
import 'cashier_providers.dart';

/// قائمة الطلبات المعلّقة — يعيد بنود الفاتورة المختارة لاستئنافها (POS-15)
Future<List<SaleLineInput>?> showHeldOrdersDialog(BuildContext context) {
  return showDialog<List<SaleLineInput>>(
    context: context,
    builder: (_) => const _HeldOrdersDialog(),
  );
}

class _HeldOrdersDialog extends ConsumerWidget {
  const _HeldOrdersDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(heldInvoicesProvider);

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  const Icon(
                    Icons.pause_circle_filled_rounded,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'الطلبات المعلّقة',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: async.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(),
                ),
                error: (e, _) => Padding(
                  padding: const EdgeInsets.all(40),
                  child: Text('خطأ: $e'),
                ),
                data: (held) {
                  if (held.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(40),
                      child: Text(
                        'لا توجد فواتير معلّقة',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    );
                  }
                  return ListView.separated(
                    shrinkWrap: true,
                    itemCount: held.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final inv = held[i];
                      return ListTile(
                        leading: const Icon(Icons.receipt_rounded),
                        title: Text(
                          Money.format(inv.totalP),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          inv.prescriptionNumber != null
                              ? 'روشتة: ${inv.prescriptionNumber}'
                              : 'بدون روشتة',
                        ),
                        trailing: FilledButton.tonal(
                          onPressed: () async {
                            final lines = await ref
                                .read(salesDaoProvider)
                                .loadAndRemoveHeld(inv.id);
                            if (context.mounted) {
                              Navigator.pop(context, lines);
                            }
                          },
                          child: const Text('استئناف'),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
