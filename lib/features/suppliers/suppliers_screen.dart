import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../data/database/app_database.dart';
import 'supplier_detail_dialog.dart';
import 'supplier_form_dialog.dart';
import 'suppliers_providers.dart';

class SuppliersScreen extends ConsumerStatefulWidget {
  const SuppliersScreen({super.key});

  @override
  ConsumerState<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends ConsumerState<SuppliersScreen> {
  final _search = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(suppliersListProvider);

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'الموردون',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const Spacer(),
              ElevatedButton.icon(
                onPressed: () => showSupplierFormDialog(context),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('إضافة مورد'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _search,
            onChanged: (v) =>
                ref.read(supplierSearchProvider.notifier).state = v,
            decoration: const InputDecoration(
              hintText: 'ابحث بالاسم أو التليفون...',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Card(
              child: async.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('خطأ: $e')),
                data: (list) => list.isEmpty
                    ? _empty()
                    : Column(
                        children: [
                          _header(),
                          Expanded(
                            child: ListView.separated(
                              itemCount: list.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, i) => _row(list[i]),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _empty() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.local_shipping_outlined,
          size: 56,
          color: AppColors.textMuted,
        ),
        const SizedBox(height: 12),
        Text('لا يوجد موردون', style: Theme.of(context).textTheme.titleMedium),
      ],
    ),
  );

  Widget _header() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    decoration: const BoxDecoration(
      color: AppColors.surfaceRaised,
      borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
    ),
    child: const Row(
      children: [
        Expanded(flex: 3, child: _H('المورد')),
        Expanded(flex: 2, child: _H('التليفون')),
        Expanded(flex: 2, child: _H('الديون المستحقة')),
        SizedBox(width: 96, child: _H('إجراءات')),
      ],
    ),
  );

  Widget _row(Supplier s) {
    return InkWell(
      onTap: () => showSupplierDetailDialog(context, s),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Text(
                s.name,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                s.phone ?? '—',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                Money.format(s.creditBalanceP),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: s.creditBalanceP > 0
                      ? AppColors.warning
                      : AppColors.primary,
                ),
              ),
            ),
            SizedBox(
              width: 96,
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'تعديل',
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    onPressed: () =>
                        showSupplierFormDialog(context, existing: s),
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: AppColors.danger,
                    ),
                    onPressed: () => _delete(s),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(Supplier s) async {
    final ok = await showConfirmDialog(
      context,
      title: 'حذف المورد',
      message: 'حذف «${s.name}»؟',
      confirmLabel: 'حذف',
      destructive: true,
    );
    if (!ok) return;
    final deleted = await ref.read(suppliersDaoProvider).deleteSupplier(s.id);
    if (!deleted && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('لا يمكن الحذف — للمورد ديون أو طلبيات مرتبطة'),
          backgroundColor: AppColors.dangerFill,
        ),
      );
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }
}

class _H extends StatelessWidget {
  const _H(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontWeight: FontWeight.w600,
      fontSize: 13,
      color: AppColors.textSecondary,
    ),
  );
}
