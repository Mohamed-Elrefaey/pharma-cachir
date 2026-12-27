import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/time/app_clock.dart';
import '../../core/utils/money.dart';
import '../../data/database/app_database.dart';
import 'products_providers.dart';

/// حوار تعديل سعر سريع — السعر محدّد تلقائيًا، Enter يحفظ ويغلق (PRD-04)
Future<void> showQuickPriceDialog(BuildContext context, Product product) {
  return showDialog<void>(
    context: context,
    builder: (_) => _QuickPriceDialog(product: product),
  );
}

class _QuickPriceDialog extends ConsumerStatefulWidget {
  const _QuickPriceDialog({required this.product});

  final Product product;

  @override
  ConsumerState<_QuickPriceDialog> createState() => _QuickPriceDialogState();
}

class _QuickPriceDialogState extends ConsumerState<_QuickPriceDialog> {
  late final TextEditingController _controller;
  final _focus = FocusNode();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: Money.formatBare(widget.product.salePriceP),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focus.requestFocus();
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
    });
  }

  Future<void> _save() async {
    final priceP = Money.parseToPiasters(_controller.text);
    if (priceP == null || _saving) return;
    setState(() => _saving = true);
    final now = ref.read(appClockProvider).nowUtc();
    await ref
        .read(productsDaoProvider)
        .updateSalePrice(widget.product.id, priceP, now: now);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.product.nameAr,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            'تعديل سعر البيع',
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
      content: SizedBox(
        width: 320,
        child: TextField(
          controller: _controller,
          focusNode: _focus,
          autofocus: true,
          keyboardType: TextInputType.number,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
          decoration: const InputDecoration(
            suffixText: 'ج.م',
            prefixIcon: Icon(Icons.sell_rounded, color: AppColors.primary),
          ),
          onSubmitted: (_) => _save(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: const Text('حفظ'),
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
