import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/time/app_clock.dart';
import '../../data/database/app_database.dart';
import '../../data/database/tables.dart';
import 'inventory_providers.dart';

/// حوار تعديل كمية المخزون — يُسجَّل كتسوية جرد موثقة (INV-05)
Future<void> showAdjustQuantityDialog(
  BuildContext context, {
  required Product product,
  required int currentStock,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) =>
        _AdjustQuantityDialog(product: product, currentStock: currentStock),
  );
}

class _AdjustQuantityDialog extends ConsumerStatefulWidget {
  const _AdjustQuantityDialog({
    required this.product,
    required this.currentStock,
  });

  final Product product;
  final int currentStock;

  @override
  ConsumerState<_AdjustQuantityDialog> createState() =>
      _AdjustQuantityDialogState();
}

class _AdjustQuantityDialogState extends ConsumerState<_AdjustQuantityDialog> {
  late final TextEditingController _controller;
  final _focus = FocusNode();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.currentStock.toString());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focus.requestFocus();
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
    });
  }

  Future<void> _save() async {
    final newQty = int.tryParse(_controller.text.trim());
    if (newQty == null || _saving) return;
    setState(() => _saving = true);
    final now = ref.read(appClockProvider).nowUtc();
    await ref
        .read(inventoryDaoProvider)
        .adjustToQuantity(
          productId: widget.product.id,
          newQuantity: newQty,
          movementType: StockMovementType.manualAdjustment,
          now: now,
          note: 'تعديل كمية يدوي',
          userName: 'المدير',
        );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final newQty = int.tryParse(_controller.text.trim());
    final delta = newQty == null ? null : newQty - widget.currentStock;

    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.product.nameAr,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Text(
            'تعديل كمية المخزون',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
        ],
      ),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Text(
                  'الرصيد الحالي:',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const Spacer(),
                Text(
                  '${widget.currentStock}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              focusNode: _focus,
              autofocus: true,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _save(),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
              decoration: const InputDecoration(
                labelText: 'الرصيد الجديد',
                prefixIcon: Icon(Icons.tune_rounded, color: AppColors.primary),
              ),
            ),
            if (delta != null && delta != 0) ...[
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  delta > 0
                      ? 'ستُضاف $delta قطعة (تسوية جرد)'
                      : 'ستُخصم ${delta.abs()} قطعة (تسوية جرد)',
                  style: TextStyle(
                    color: delta > 0 ? AppColors.primary : AppColors.warning,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: const Text('حفظ التسوية'),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }
}
