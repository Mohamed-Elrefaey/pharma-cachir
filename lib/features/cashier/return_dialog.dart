import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/time/app_clock.dart';
import '../../core/utils/money.dart';
import '../../data/daos/sales_dao.dart';
import '../../data/database/app_database.dart';
import 'cashier_providers.dart';

/// مرتجع كامل/جزئي مرتبط بفاتورة سابقة (POS-17)
Future<void> showReturnDialog(BuildContext context, {required Shift shift}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ReturnDialog(shift: shift),
  );
}

class _ReturnDialog extends ConsumerStatefulWidget {
  const _ReturnDialog({required this.shift});

  final Shift shift;

  @override
  ConsumerState<_ReturnDialog> createState() => _ReturnDialogState();
}

class _ReturnDialogState extends ConsumerState<_ReturnDialog> {
  final _search = TextEditingController();
  Invoice? _invoice;
  List<InvoiceLine> _lines = [];
  final Map<int, int> _returnQty = {}; // invoiceLineId -> qty to return
  bool _searching = false;
  bool _saving = false;
  String? _error;

  Future<void> _find() async {
    final term = _search.text.trim();
    if (term.isEmpty) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    final dao = ref.read(salesDaoProvider);
    // يبحث بالباركود أولًا ثم برقم الروشتة
    var inv = await dao.findInvoice(barcode: term);
    inv ??= await dao.findInvoice(prescription: term);
    if (inv == null) {
      setState(() {
        _searching = false;
        _error = 'لم يتم العثور على فاتورة مطابقة';
        _invoice = null;
        _lines = [];
      });
      return;
    }
    final lines = await dao.invoiceLinesOf(inv.id);
    setState(() {
      _searching = false;
      _invoice = inv;
      _lines = lines;
      _returnQty
        ..clear()
        ..addEntries(lines.map((l) => MapEntry(l.id, 0)));
    });
  }

  int get _totalReturn => _lines.fold(0, (s, l) {
    final q = _returnQty[l.id] ?? 0;
    return s + q * l.unitPriceP;
  });

  Future<void> _submit() async {
    if (_invoice == null || _saving) return;
    final items = _lines
        .where((l) => (_returnQty[l.id] ?? 0) > 0)
        .map((l) => _returnLineFrom(l, _returnQty[l.id]!))
        .toList();
    if (items.isEmpty) return;

    setState(() => _saving = true);
    final clock = ref.read(appClockProvider);
    await ref
        .read(salesDaoProvider)
        .createReturn(
          invoiceId: _invoice!.id,
          shiftId: widget.shift.id,
          cashierName: widget.shift.cashierName,
          items: items,
          nowUtc: clock.nowUtc(),
        );
    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم إرجاع ${Money.format(_totalReturn)}'),
          backgroundColor: AppColors.primaryFill,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  const Icon(
                    Icons.assignment_return_rounded,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'مرتجع فاتورة',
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
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _search,
                      autofocus: true,
                      onSubmitted: (_) => _find(),
                      decoration: const InputDecoration(
                        hintText: 'باركود الفاتورة أو رقم الروشتة',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: _searching ? null : _find,
                    child: const Text('بحث'),
                  ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppColors.dangerText),
                ),
              ),
            Flexible(
              child: _invoice == null
                  ? const SizedBox.shrink()
                  : ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        Text(
                          'فاتورة #${_invoice!.shiftSerial} — ${Money.format(_invoice!.totalP)}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 12),
                        ..._lines.map(_lineRow),
                      ],
                    ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Text(
                    'إجمالي المرتجع: ${Money.format(_totalReturn)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  const Spacer(),
                  ElevatedButton.icon(
                    onPressed: (_totalReturn > 0 && !_saving) ? _submit : null,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('تأكيد المرتجع'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _lineRow(InvoiceLine l) {
    final selected = _returnQty[l.id] ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.productName,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                Text(
                  'مباع: ${l.quantity} × ${Money.format(l.unitPriceP)}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          _stepper(l, selected),
        ],
      ),
    );
  }

  Widget _stepper(InvoiceLine l, int selected) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            iconSize: 16,
            icon: const Icon(Icons.remove_rounded),
            onPressed: selected > 0
                ? () => setState(() => _returnQty[l.id] = selected - 1)
                : null,
          ),
          Text(
            '$selected',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          IconButton(
            iconSize: 16,
            icon: const Icon(Icons.add_rounded),
            onPressed: selected < l.quantity
                ? () => setState(() => _returnQty[l.id] = selected + 1)
                : null,
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }
}

/// أداة تحويل بند فاتورة إلى بند مرتجع
ReturnLineInput _returnLineFrom(InvoiceLine l, int qty) {
  return ReturnLineInput(
    invoiceLineId: l.id,
    productId: l.productId,
    productName: l.productName,
    unitPriceP: l.unitPriceP,
    quantity: qty,
  );
}
