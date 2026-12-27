import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/time/app_clock.dart';
import '../../core/utils/money.dart';
import '../../data/daos/suppliers_dao.dart';
import '../products/products_providers.dart';
import 'suppliers_providers.dart';

Future<void> showCreatePoDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _CreatePoDialog(),
  );
}

class _DraftItem {
  _DraftItem(this.productId, this.name, this.quantity, this.expectedCostP);
  int productId;
  String name;
  int quantity;
  int? expectedCostP;
}

class _CreatePoDialog extends ConsumerStatefulWidget {
  const _CreatePoDialog();

  @override
  ConsumerState<_CreatePoDialog> createState() => _State();
}

class _State extends ConsumerState<_CreatePoDialog> {
  int? _supplierId;
  final List<_DraftItem> _items = [];
  final _productSearch = TextEditingController();
  String _query = '';
  bool _saving = false;

  Future<void> _save() async {
    if (_supplierId == null || _items.isEmpty || _saving) return;
    setState(() => _saving = true);
    final now = ref.read(appClockProvider).nowUtc();
    await ref
        .read(suppliersDaoProvider)
        .createPurchaseOrder(
          supplierId: _supplierId!,
          items: _items
              .map(
                (i) => PoItemInput(
                  productId: i.productId,
                  quantityOrdered: i.quantity,
                  expectedCostP: i.expectedCostP,
                ),
              )
              .toList(),
          nowUtc: now,
        );
    if (mounted) Navigator.pop(context);
  }

  void _addProduct(int id, String name) {
    if (_items.any((i) => i.productId == id)) return;
    setState(() {
      _items.add(_DraftItem(id, name, 1, null));
      _productSearch.clear();
      _query = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final suppliers = ref.watch(suppliersListProvider).valueOrNull ?? [];
    final results = ref.watch(productsSearchForSaleProvider(_query));

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _header(context),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  DropdownButtonFormField<int>(
                    initialValue: _supplierId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'المورد *',
                      prefixIcon: Icon(Icons.business_rounded),
                    ),
                    hint: const Text('اختر موردًا'),
                    items: suppliers
                        .map(
                          (s) => DropdownMenuItem(
                            value: s.id,
                            child: Text(s.name),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _supplierId = v),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _productSearch,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: const InputDecoration(
                      labelText: 'ابحث عن صنف لإضافته',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                ],
              ),
            ),
            if (_query.isNotEmpty)
              SizedBox(
                height: 140,
                child: results.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('خطأ: $e')),
                  data: (rows) => ListView(
                    children: [
                      for (final r in rows)
                        ListTile(
                          dense: true,
                          title: Text(r.product.nameAr),
                          subtitle: Text(r.product.barcode),
                          trailing: const Icon(
                            Icons.add_circle_outline_rounded,
                            color: AppColors.primary,
                          ),
                          onTap: () =>
                              _addProduct(r.product.id, r.product.nameAr),
                        ),
                    ],
                  ),
                ),
              ),
            const Divider(height: 1),
            Expanded(
              child: _items.isEmpty
                  ? const Center(
                      child: Text(
                        'أضف أصنافًا للطلبية',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _items.length,
                      itemBuilder: (context, i) => _itemRow(_items[i]),
                    ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Text(
                    '${_items.length} صنف',
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                  const Spacer(),
                  ElevatedButton.icon(
                    onPressed:
                        (_supplierId != null && _items.isNotEmpty && !_saving)
                        ? _save
                        : null,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('إنشاء الطلبية'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) => Padding(
    padding: const EdgeInsets.all(20),
    child: Row(
      children: [
        const Icon(Icons.receipt_long_rounded, color: AppColors.primary),
        const SizedBox(width: 10),
        Text('طلبية شراء جديدة', style: Theme.of(context).textTheme.titleLarge),
        const Spacer(),
        IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    ),
  );

  Widget _itemRow(_DraftItem item) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              item.name,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          SizedBox(
            width: 90,
            child: TextFormField(
              initialValue: item.quantity.toString(),
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                isDense: true,
                labelText: 'كمية',
              ),
              onChanged: (v) => item.quantity = int.tryParse(v) ?? 1,
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 120,
            child: TextFormField(
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                isDense: true,
                labelText: 'تكلفة متوقعة',
              ),
              onChanged: (v) => item.expectedCostP = v.trim().isEmpty
                  ? null
                  : Money.parseToPiasters(v),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 18),
            onPressed: () => setState(
              () => _items.removeWhere((x) => x.productId == item.productId),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _productSearch.dispose();
    super.dispose();
  }
}
