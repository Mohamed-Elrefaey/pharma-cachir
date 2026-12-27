import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/barcode_capture.dart';
import '../../core/theme/app_colors.dart';
import '../../core/time/app_clock.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../data/daos/products_dao.dart';
import '../../data/database/app_database.dart';
import '../../data/database/tables.dart';
import '../../data/services/excel_service.dart';
import 'product_form_dialog.dart';
import 'products_providers.dart';
import 'quick_price_dialog.dart';

class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final bytes = await ref.read(excelServiceProvider).export();
      final location = await getSaveLocation(
        suggestedName: 'pharma_products.xlsx',
        acceptedTypeGroups: [
          const XTypeGroup(label: 'Excel', extensions: ['xlsx']),
        ],
      );
      if (location != null) {
        await File(location.path).writeAsBytes(bytes);
        _toast('تم تصدير المنتجات بنجاح');
      }
    } catch (e) {
      _toast('تعذّر التصدير: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final file = await openFile(
      acceptedTypeGroups: [
        const XTypeGroup(label: 'Excel', extensions: ['xlsx']),
      ],
    );
    if (file == null) return;
    setState(() => _busy = true);
    try {
      final bytes = await file.readAsBytes();
      final now = ref.read(appClockProvider).nowUtc();
      final result = await ref
          .read(excelServiceProvider)
          .import(bytes, nowUtc: now);
      _toast('اكتمل الاستيراد — $result');
    } catch (e) {
      _toast('تعذّر الاستيراد: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? AppColors.dangerFill : AppColors.primaryFill,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
          child: Row(
            children: [
              Text(
                'المنتجات',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(width: 20),
              OutlinedButton.icon(
                onPressed: _busy ? null : _export,
                icon: const Icon(Icons.file_download_rounded, size: 16),
                label: const Text('تصدير Excel'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _busy ? null : _import,
                icon: const Icon(Icons.file_upload_rounded, size: 16),
                label: const Text('استيراد Excel'),
              ),
              const Spacer(),
              TabBar(
                controller: _tabs,
                isScrollable: true,
                tabAlignment: TabAlignment.center,
                indicatorColor: AppColors.primary,
                labelColor: AppColors.primary,
                unselectedLabelColor: AppColors.textSecondary,
                tabs: const [
                  Tab(text: 'بباركود'),
                  Tab(text: 'بدون باركود'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: const [
              _ProductsTab(type: ProductType.withBarcode),
              _ProductsTab(type: ProductType.withoutBarcode),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProductsTab extends ConsumerStatefulWidget {
  const _ProductsTab({required this.type});

  final ProductType type;

  @override
  ConsumerState<_ProductsTab> createState() => _ProductsTabState();
}

class _ProductsTabState extends ConsumerState<_ProductsTab>
    with AutomaticKeepAliveClientMixin {
  final _searchController = TextEditingController();
  StreamSubscription<String>? _scanSub;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    // كل تبويب يلتقط الباركود مستقلًا عندما يكون نشطًا ومرئيًا
    _scanSub = ref.read(barcodeCaptureProvider).scans.listen(_onScan);
  }

  Future<void> _onScan(String code) async {
    // يعمل فقط للتبويب المرئي حاليًا
    if (!mounted || !ModalRoute.of(context)!.isCurrent) return;
    final dao = ref.read(productsDaoProvider);
    final existing = await dao.findByBarcode(code);
    if (!mounted) return;

    if (existing != null) {
      // بحث تلقائي: نضع الكود في البحث
      _searchController.text = code;
      _updateQuery(code);
    } else if (widget.type == ProductType.withBarcode) {
      // منتج ممسوح غير موجود → فتح نموذج الإضافة بالباركود جاهزًا (PRD-03)
      await showProductFormDialog(
        context,
        lockedBarcode: code,
        type: ProductType.withBarcode,
      );
    }
  }

  void _updateQuery(String text) {
    ref.read(productsQueryProvider(widget.type).notifier).state = ProductsQuery(
      text: text,
      page: 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final query = ref.watch(productsQueryProvider(widget.type));
    final listAsync = ref.watch(productsListProvider(widget.type));
    final countAsync = ref.watch(productsCountProvider(widget.type));
    final count = countAsync.valueOrNull ?? 0;
    final totalPages = (count / kProductsPageSize).ceil().clamp(1, 9999);

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: _updateQuery,
                  decoration: InputDecoration(
                    hintText: 'ابحث بالاسم أو الكود، أو امسح باركود...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: query.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _searchController.clear();
                              _updateQuery('');
                            },
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: () =>
                    showProductFormDialog(context, type: widget.type),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('إضافة منتج'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Card(
              child: listAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('خطأ: $e')),
                data: (rows) => rows.isEmpty ? _emptyState() : _table(rows),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _paginationBar(query, count, totalPages),
        ],
      ),
    );
  }

  Widget _emptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.inventory_2_outlined,
            size: 56,
            color: AppColors.textMuted,
          ),
          const SizedBox(height: 16),
          Text(
            'لا توجد منتجات',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            'ابدأ بإضافة منتج أو مسح باركود',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _table(List<ProductWithStock> rows) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: const BoxDecoration(
            color: AppColors.surfaceRaised,
            borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
          ),
          child: const Row(
            children: [
              Expanded(flex: 4, child: _HeaderCell('المنتج')),
              Expanded(flex: 2, child: _HeaderCell('الكود')),
              Expanded(flex: 2, child: _HeaderCell('الفئة')),
              Expanded(flex: 2, child: _HeaderCell('المخزون')),
              Expanded(flex: 2, child: _HeaderCell('سعر البيع')),
              SizedBox(width: 96, child: _HeaderCell('إجراءات')),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: rows.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) => _row(rows[i]),
          ),
        ),
      ],
    );
  }

  Widget _row(ProductWithStock row) {
    final p = row.product;
    final lowStock = row.stock <= p.lowStockThreshold;
    return InkWell(
      onTap: () => showQuickPriceDialog(context, p),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          children: [
            Expanded(
              flex: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.nameAr,
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  if (p.nameEn != null && p.nameEn!.isNotEmpty)
                    Text(
                      p.nameEn!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                p.barcode,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                p.category ?? '—',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ),
            Expanded(
              flex: 2,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: (lowStock ? AppColors.warning : AppColors.primary)
                          .withValues(alpha: .14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${row.stock}',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: lowStock ? AppColors.warning : AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                Money.format(p.salePriceP),
                style: const TextStyle(fontWeight: FontWeight.w600),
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
                        showProductFormDialog(context, existing: p),
                  ),
                  IconButton(
                    tooltip: 'حذف',
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: AppColors.danger,
                    ),
                    onPressed: () => _delete(p),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(Product p) async {
    final ok = await showConfirmDialog(
      context,
      title: 'حذف المنتج',
      message: 'هل تريد حذف «${p.nameAr}»؟ لن يظهر في القوائم بعد الآن.',
      confirmLabel: 'حذف',
      destructive: true,
    );
    if (!ok) return;
    final db = ref.read(databaseProvider);
    final now = ref.read(appClockProvider).nowUtc();
    // حذف منطقي (soft delete) للحفاظ على سلامة الفواتير التاريخية
    await (db.update(db.products)..where((t) => t.id.equals(p.id))).write(
      ProductsCompanion(isActive: const Value(false), updatedAt: Value(now)),
    );
  }

  Widget _paginationBar(ProductsQuery query, int count, int totalPages) {
    return Row(
      children: [
        Text(
          'إجمالي: $count منتج',
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        const Spacer(),
        IconButton(
          icon: const Icon(Icons.chevron_right_rounded),
          onPressed: query.page > 0
              ? () =>
                    ref
                        .read(productsQueryProvider(widget.type).notifier)
                        .state = query.copyWith(
                      page: query.page - 1,
                    )
              : null,
        ),
        Text('${query.page + 1} / $totalPages'),
        IconButton(
          icon: const Icon(Icons.chevron_left_rounded),
          onPressed: (query.page + 1) < totalPages
              ? () =>
                    ref
                        .read(productsQueryProvider(widget.type).notifier)
                        .state = query.copyWith(
                      page: query.page + 1,
                    )
              : null,
        ),
      ],
    );
  }

  @override
  void dispose() {
    _scanSub?.cancel();
    _searchController.dispose();
    super.dispose();
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontWeight: FontWeight.w600,
        fontSize: 13,
        color: AppColors.textSecondary,
      ),
    );
  }
}
