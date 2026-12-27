import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/time/app_clock.dart';
import '../../core/utils/money.dart';
import '../../data/daos/suppliers_dao.dart';
import '../../data/database/app_database.dart';
import '../cashier/cashier_providers.dart';
import 'suppliers_providers.dart';

/// استلام أصناف من طلبية شراء (PO-03) — جزئي أو كامل
Future<void> showReceivePoDialog(BuildContext context, PurchaseOrder po) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ReceivePoDialog(po: po),
  );
}

class _ReceiveRow {
  _ReceiveRow(this.view) : quantity = view.remaining;
  final PoItemView view;
  int quantity;
  int? unitCostP;
  DateTime? expiry;
}

class _ReceivePoDialog extends ConsumerStatefulWidget {
  const _ReceivePoDialog({required this.po});
  final PurchaseOrder po;

  @override
  ConsumerState<_ReceivePoDialog> createState() => _State();
}

class _State extends ConsumerState<_ReceivePoDialog> {
  List<_ReceiveRow>? _rows;
  bool _fromDrawer = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final views = await ref.read(suppliersDaoProvider).poItemsOf(widget.po.id);
    setState(() {
      _rows = views.where((v) => v.remaining > 0).map(_ReceiveRow.new).toList();
    });
  }

  Future<void> _submit() async {
    final rows = _rows;
    if (rows == null || _saving) return;
    final items = rows
        .where((r) => r.quantity > 0)
        .map(
          (r) => ReceiveItemInput(
            poItemId: r.view.item.id,
            productId: r.view.item.productId,
            quantity: r.quantity,
            unitCostP: r.unitCostP ?? r.view.item.expectedCostP,
            expiryDate: r.expiry,
          ),
        )
        .toList();
    if (items.isEmpty) return;

    setState(() => _saving = true);
    final now = ref.read(appClockProvider).nowUtc();
    final shift = ref.read(openShiftProvider).valueOrNull;
    await ref
        .read(suppliersDaoProvider)
        .receiveGoods(
          purchaseOrderId: widget.po.id,
          items: items,
          fromDrawer: _fromDrawer,
          shiftId: _fromDrawer ? shift?.id : null,
          userName: 'المدير',
          nowUtc: now,
        );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final total = rows == null
        ? 0
        : rows.fold<int>(
            0,
            (s, r) =>
                s +
                (r.unitCostP ?? r.view.item.expectedCostP ?? 0) * r.quantity,
          );

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  const Icon(Icons.inventory_rounded, color: AppColors.primary),
                  const SizedBox(width: 10),
                  Text(
                    'استلام طلبية #${widget.po.id}',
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
            Expanded(
              child: rows == null
                  ? const Center(child: CircularProgressIndicator())
                  : rows.isEmpty
                  ? const Center(
                      child: Text(
                        'لا توجد أصناف متبقية للاستلام',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: rows.length,
                      separatorBuilder: (_, _) => const Divider(height: 20),
                      itemBuilder: (context, i) => _row(rows[i]),
                    ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Switch(
                    value: _fromDrawer,
                    onChanged: (v) => setState(() => _fromDrawer = v),
                  ),
                  const Text('الدفع من الدرج'),
                  const Spacer(),
                  Text(
                    'الإجمالي: ${Money.format(total)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(width: 16),
                  ElevatedButton.icon(
                    onPressed: (rows != null && rows.isNotEmpty && !_saving)
                        ? _submit
                        : null,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('تأكيد الاستلام'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(_ReceiveRow r) {
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                r.view.productName,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
              Text(
                'المطلوب: ${r.view.item.quantityOrdered} — المتبقّي: ${r.view.remaining}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          width: 80,
          child: TextFormField(
            initialValue: r.quantity.toString(),
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'مستلم',
            ),
            onChanged: (v) =>
                r.quantity = (int.tryParse(v) ?? 0).clamp(0, r.view.remaining),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 100,
          child: TextFormField(
            initialValue: r.view.item.expectedCostP == null
                ? ''
                : Money.formatBare(r.view.item.expectedCostP!),
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'سعر الوحدة',
            ),
            onChanged: (v) => r.unitCostP = Money.parseToPiasters(v),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 120,
          child: OutlinedButton(
            onPressed: () async {
              final now = ref.read(appClockProvider).nowEgypt();
              final picked = await showDatePicker(
                context: context,
                initialDate: r.expiry ?? now,
                firstDate: DateTime(now.year - 1),
                lastDate: DateTime(now.year + 10),
              );
              if (picked != null) setState(() => r.expiry = picked);
            },
            child: Text(
              r.expiry == null
                  ? 'صلاحية'
                  : '${r.expiry!.year}/${r.expiry!.month}',
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ),
      ],
    );
  }
}
