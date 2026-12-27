import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/time/app_clock.dart';
import '../../data/database/app_database.dart';
import 'suppliers_providers.dart';

Future<void> showSupplierFormDialog(
  BuildContext context, {
  Supplier? existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _SupplierFormDialog(existing: existing),
  );
}

class _SupplierFormDialog extends ConsumerStatefulWidget {
  const _SupplierFormDialog({this.existing});
  final Supplier? existing;

  @override
  ConsumerState<_SupplierFormDialog> createState() => _State();
}

class _State extends ConsumerState<_SupplierFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _address;
  late final TextEditingController _notes;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final s = widget.existing;
    _name = TextEditingController(text: s?.name ?? '');
    _phone = TextEditingController(text: s?.phone ?? '');
    _address = TextEditingController(text: s?.address ?? '');
    _notes = TextEditingController(text: s?.notes ?? '');
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final dao = ref.read(suppliersDaoProvider);
    final companion = SuppliersCompanion(
      name: Value(_name.text.trim()),
      phone: Value(_phone.text.trim().isEmpty ? null : _phone.text.trim()),
      address: Value(
        _address.text.trim().isEmpty ? null : _address.text.trim(),
      ),
      notes: Value(_notes.text.trim().isEmpty ? null : _notes.text.trim()),
    );
    if (_isEdit) {
      await dao.updateSupplier(widget.existing!.id, companion);
    } else {
      final now = ref.read(appClockProvider).nowUtc();
      await dao.addSupplier(
        SuppliersCompanion.insert(
          name: _name.text.trim(),
          phone: companion.phone,
          address: companion.address,
          notes: companion.notes,
          createdAt: now,
        ),
      );
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEdit ? 'تعديل مورد' : 'إضافة مورد'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'الاسم إلزامي' : null,
                decoration: const InputDecoration(
                  labelText: 'اسم المورد *',
                  prefixIcon: Icon(Icons.business_rounded),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _phone,
                decoration: const InputDecoration(
                  labelText: 'رقم التليفون',
                  prefixIcon: Icon(Icons.phone_rounded),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _address,
                decoration: const InputDecoration(
                  labelText: 'العنوان',
                  prefixIcon: Icon(Icons.location_on_rounded),
                ),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _notes,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'ملاحظات',
                  prefixIcon: Icon(Icons.notes_rounded),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(onPressed: _save, child: const Text('حفظ')),
      ],
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _notes.dispose();
    super.dispose();
  }
}
