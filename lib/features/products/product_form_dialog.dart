import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/internal_code_generator.dart';
import '../../core/theme/app_colors.dart';
import '../../core/time/app_clock.dart';
import '../../core/utils/money.dart';
import '../../data/database/app_database.dart';
import '../../data/database/tables.dart';
import 'products_providers.dart';

/// نموذج إضافة/تعديل منتج. يعيد معرّف المنتج عند الحفظ.
///
/// [lockedBarcode] عند فتحه من مسح باركود غير مسجّل — الباركود مقفول جاهز.
/// [type] يحدد النوع (بباركود/بدون)؛ بدون باركود يولّد كودًا داخليًا.
Future<int?> showProductFormDialog(
  BuildContext context, {
  Product? existing,
  String? lockedBarcode,
  ProductType type = ProductType.withBarcode,
}) {
  return showDialog<int>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ProductFormDialog(
      existing: existing,
      lockedBarcode: lockedBarcode,
      type: existing?.productType ?? type,
    ),
  );
}

class _ProductFormDialog extends ConsumerStatefulWidget {
  const _ProductFormDialog({
    this.existing,
    this.lockedBarcode,
    required this.type,
  });

  final Product? existing;
  final String? lockedBarcode;
  final ProductType type;

  @override
  ConsumerState<_ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends ConsumerState<_ProductFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameArFocus = FocusNode();

  late final TextEditingController _nameAr;
  late final TextEditingController _nameEn;
  late final TextEditingController _barcode;
  late final TextEditingController _costPrice;
  late final TextEditingController _salePrice;
  late final TextEditingController _manufacturer;
  late final TextEditingController _lowStock;
  late final TextEditingController _piecesPerCarton;
  late final TextEditingController _initialQty;

  String? _category;
  DateTime? _initialExpiry;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;
  bool get _isBarcodeType => widget.type == ProductType.withBarcode;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    _nameAr = TextEditingController(text: p?.nameAr ?? '');
    _nameEn = TextEditingController(text: p?.nameEn ?? '');
    _barcode = TextEditingController(
      text: p?.barcode ?? widget.lockedBarcode ?? '',
    );
    _costPrice = TextEditingController(
      text: p == null ? '' : Money.formatBare(p.costPriceP),
    );
    _salePrice = TextEditingController(
      text: p == null ? '' : Money.formatBare(p.salePriceP),
    );
    _manufacturer = TextEditingController(text: p?.manufacturer ?? '');
    _lowStock = TextEditingController(
      text: (p?.lowStockThreshold ?? 10).toString(),
    );
    _piecesPerCarton = TextEditingController(
      text: p?.piecesPerCarton?.toString() ?? '',
    );
    _initialQty = TextEditingController();
    _category = p?.category;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _nameArFocus.requestFocus();
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);

    final db = ref.read(databaseProvider);
    final dao = ref.read(productsDaoProvider);
    final now = ref.read(appClockProvider).nowUtc();

    final saleP = Money.parseToPiasters(_salePrice.text)!;
    final costP = _costPrice.text.trim().isEmpty
        ? 0
        : (Money.parseToPiasters(_costPrice.text) ?? 0);

    try {
      if (_isEdit) {
        final id = widget.existing!.id;
        // تعديل السعر عبر مسار سجل الأسعار
        await dao.updateSalePrice(id, saleP, now: now);
        await (db.update(db.products)..where((p) => p.id.equals(id))).write(
          ProductsCompanion(
            nameAr: Value(_nameAr.text.trim()),
            nameEn: Value(
              _nameEn.text.trim().isEmpty
                  ? const Value.absent().value
                  : _nameEn.text.trim(),
            ),
            costPriceP: Value(costP),
            category: Value(_category),
            manufacturer: Value(
              _manufacturer.text.trim().isEmpty
                  ? null
                  : _manufacturer.text.trim(),
            ),
            lowStockThreshold: Value(int.tryParse(_lowStock.text) ?? 10),
            piecesPerCarton: Value(int.tryParse(_piecesPerCarton.text)),
            updatedAt: Value(now),
          ),
        );
        if (!mounted) return;
        Navigator.of(context).pop(id);
      } else {
        final barcode = _isBarcodeType
            ? _barcode.text.trim()
            : await InternalCodeGenerator.next(db);
        final qty = int.tryParse(_initialQty.text) ?? 0;

        final id = await dao.createProduct(
          ProductsCompanion.insert(
            nameAr: _nameAr.text.trim(),
            nameEn: Value(
              _nameEn.text.trim().isEmpty ? null : _nameEn.text.trim(),
            ),
            barcode: barcode,
            productType: widget.type,
            costPriceP: Value(costP),
            salePriceP: saleP,
            category: Value(_category),
            manufacturer: Value(
              _manufacturer.text.trim().isEmpty
                  ? null
                  : _manufacturer.text.trim(),
            ),
            lowStockThreshold: Value(int.tryParse(_lowStock.text) ?? 10),
            piecesPerCarton: Value(int.tryParse(_piecesPerCarton.text)),
            createdAt: now,
            updatedAt: now,
          ),
          initialQty: qty,
          initialExpiry: _initialExpiry?.toUtc(),
          now: now,
        );
        if (!mounted) return;
        Navigator.of(context).pop(id);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('تعذّر الحفظ: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(categoriesProvider);

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _header(context),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _field(
                        controller: _nameAr,
                        focusNode: _nameArFocus,
                        label: 'الاسم بالعربية *',
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'الاسم إلزامي'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      _field(controller: _nameEn, label: 'الاسم بالإنجليزية'),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _field(
                              controller: _barcode,
                              label: _isBarcodeType ? 'الباركود *' : 'الكود',
                              readOnly:
                                  !_isBarcodeType ||
                                  widget.lockedBarcode != null,
                              hint: _isBarcodeType ? null : 'يُولّد تلقائيًا',
                              validator: _isBarcodeType
                                  ? (v) => (v == null || v.trim().isEmpty)
                                        ? 'الباركود إلزامي'
                                        : null
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(child: _categoryField(categoriesAsync)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _field(
                              controller: _salePrice,
                              label: 'سعر البيع (ج.م) *',
                              keyboardType: TextInputType.number,
                              validator: (v) =>
                                  Money.parseToPiasters(v ?? '') == null
                                  ? 'سعر غير صالح'
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _field(
                              controller: _costPrice,
                              label: 'سعر التكلفة (ج.م)',
                              keyboardType: TextInputType.number,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _field(
                              controller: _manufacturer,
                              label: 'الشركة المصنّعة',
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _field(
                              controller: _lowStock,
                              label: 'حد الطلب المنخفض',
                              keyboardType: TextInputType.number,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _field(
                              controller: _piecesPerCarton,
                              label: 'عدد القطع في الكرتونة',
                              keyboardType: TextInputType.number,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _isEdit
                                ? const SizedBox.shrink()
                                : _field(
                                    controller: _initialQty,
                                    label: 'الكمية الأولية',
                                    keyboardType: TextInputType.number,
                                  ),
                          ),
                        ],
                      ),
                      if (!_isEdit) ...[
                        const SizedBox(height: 16),
                        _expiryPicker(context),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            _footer(context),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              _isEdit ? Icons.edit_rounded : Icons.add_rounded,
              color: AppColors.onPrimary,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isEdit ? 'تعديل منتج' : 'إضافة منتج جديد',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(
                  _isBarcodeType ? 'منتج بباركود' : 'منتج بدون باركود',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Widget _footer(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
          const SizedBox(width: 12),
          ElevatedButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded, size: 18),
            label: Text(_isEdit ? 'حفظ التعديلات' : 'حفظ وإضافة'),
          ),
        ],
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    FocusNode? focusNode,
    String? hint,
    bool readOnly = false,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      readOnly: readOnly,
      keyboardType: keyboardType,
      validator: validator,
      decoration: InputDecoration(labelText: label, hintText: hint),
    );
  }

  Widget _categoryField(AsyncValue<List<String>> categoriesAsync) {
    final categories = categoriesAsync.valueOrNull ?? const [];
    return Autocomplete<String>(
      initialValue: TextEditingValue(text: _category ?? ''),
      optionsBuilder: (value) {
        if (value.text.isEmpty) return categories;
        return categories.where(
          (c) => c.toLowerCase().contains(value.text.toLowerCase()),
        );
      },
      onSelected: (v) => _category = v,
      fieldViewBuilder: (context, controller, focusNode, onSubmit) {
        return TextFormField(
          controller: controller,
          focusNode: focusNode,
          onChanged: (v) => _category = v.trim().isEmpty ? null : v.trim(),
          decoration: const InputDecoration(labelText: 'الفئة / المجموعة'),
        );
      },
    );
  }

  Widget _expiryPicker(BuildContext context) {
    return InkWell(
      onTap: () async {
        final now = ref.read(appClockProvider).nowEgypt();
        final picked = await showDatePicker(
          context: context,
          initialDate: _initialExpiry ?? now,
          firstDate: DateTime(now.year - 1),
          lastDate: DateTime(now.year + 10),
        );
        if (picked != null) setState(() => _initialExpiry = picked);
      },
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'تاريخ صلاحية الدفعة الأولى (اختياري)',
          suffixIcon: Icon(Icons.calendar_month_rounded),
        ),
        child: Text(
          _initialExpiry == null
              ? 'بدون تاريخ'
              : '${_initialExpiry!.year}/${_initialExpiry!.month.toString().padLeft(2, '0')}/${_initialExpiry!.day.toString().padLeft(2, '0')}',
          style: TextStyle(
            color: _initialExpiry == null
                ? AppColors.textMuted
                : AppColors.textPrimary,
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    for (final c in [
      _nameAr,
      _nameEn,
      _barcode,
      _costPrice,
      _salePrice,
      _manufacturer,
      _lowStock,
      _piecesPerCarton,
      _initialQty,
    ]) {
      c.dispose();
    }
    _nameArFocus.dispose();
    super.dispose();
  }
}
