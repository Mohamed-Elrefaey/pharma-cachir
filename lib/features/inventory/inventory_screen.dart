import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/time/app_clock.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../data/daos/inventory_dao.dart';
import '../../data/database/tables.dart';
import 'adjust_quantity_dialog.dart';
import 'inventory_providers.dart';

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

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

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
          child: Row(
            children: [
              Text(
                'المخزون',
                style: Theme.of(context).textTheme.headlineMedium,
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
                  Tab(text: 'المخزون'),
                  Tab(text: 'صلاحية'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: const [_StockPanel(), _ExpiryPanel()],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// لوحة المخزون
// ---------------------------------------------------------------------------

class _StockPanel extends ConsumerStatefulWidget {
  const _StockPanel();

  @override
  ConsumerState<_StockPanel> createState() => _StockPanelState();
}

class _StockPanelState extends ConsumerState<_StockPanel> {
  final _searchController = TextEditingController();

  static const _filters = {
    InventoryFilter.all: 'الكل',
    InventoryFilter.low: 'منخفض',
    InventoryFilter.out: 'نفد',
    InventoryFilter.expiring: 'قارب الانتهاء',
  };

  void _setFilter(InventoryFilter f) {
    final q = ref.read(inventoryQueryProvider);
    ref.read(inventoryQueryProvider.notifier).state = q.copyWith(
      filter: f,
      page: 0,
    );
  }

  void _setText(String t) {
    final q = ref.read(inventoryQueryProvider);
    ref.read(inventoryQueryProvider.notifier).state = q.copyWith(
      text: t,
      page: 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(inventoryQueryProvider);
    final listAsync = ref.watch(inventoryListProvider);
    final summaryAsync = ref.watch(inventorySummaryProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: _setText,
                  decoration: InputDecoration(
                    hintText: 'ابحث أو امسح باركود...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: query.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _searchController.clear();
                              _setText('');
                            },
                          ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Wrap(
              spacing: 8,
              children: _filters.entries.map((e) {
                final selected = query.filter == e.key;
                return ChoiceChip(
                  label: Text(e.value),
                  selected: selected,
                  onSelected: (_) => _setFilter(e.key),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: Card(
              child: listAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('خطأ: $e')),
                data: (rows) => rows.isEmpty ? _empty() : _table(rows),
              ),
            ),
          ),
          const SizedBox(height: 12),
          _footer(query, summaryAsync),
        ],
      ),
    );
  }

  Widget _empty() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.inventory_outlined,
            size: 56,
            color: AppColors.textMuted,
          ),
          const SizedBox(height: 12),
          Text('لا توجد نتائج', style: Theme.of(context).textTheme.titleMedium),
        ],
      ),
    );
  }

  Widget _table(List<InventoryRow> rows) {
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
              Expanded(flex: 4, child: _H('المنتج / الكود')),
              Expanded(flex: 2, child: _H('الكمية')),
              Expanded(flex: 2, child: _H('الحالة')),
              Expanded(flex: 2, child: _H('سعر البيع')),
              SizedBox(width: 96, child: _H('إجراءات')),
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

  Widget _row(InventoryRow r) {
    final (statusText, statusColor) = switch (r.status) {
      StockStatus.out => ('نفد', AppColors.danger),
      StockStatus.low => ('منخفض', AppColors.warning),
      StockStatus.ok => ('متوفر', AppColors.primary),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.product.nameAr,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                Text(
                  r.product.barcode,
                  style: const TextStyle(
                    fontFamily: 'monospace',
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
              '${r.stock}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: AppColors.textOn(statusColor),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              Money.format(r.product.salePriceP),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          SizedBox(
            width: 96,
            child: Row(
              children: [
                IconButton(
                  tooltip: 'تعديل الكمية',
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  onPressed: () => showAdjustQuantityDialog(
                    context,
                    product: r.product,
                    currentStock: r.stock,
                  ),
                ),
                IconButton(
                  tooltip: 'تالف (كل الرصيد)',
                  icon: const Icon(
                    Icons.report_gmailerrorred_rounded,
                    size: 18,
                    color: AppColors.warning,
                  ),
                  onPressed: r.stock > 0 ? () => _damageAll(r) : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _damageAll(InventoryRow r) async {
    final ok = await showConfirmDialog(
      context,
      title: 'تسجيل تالف',
      message: 'خصم كامل رصيد «${r.product.nameAr}» (${r.stock} قطعة) كتالف؟',
      confirmLabel: 'تأكيد التالف',
      destructive: true,
    );
    if (!ok) return;
    final now = ref.read(appClockProvider).nowUtc();
    // نصل الرصيد إلى صفر ونسجّله كتالف
    await ref
        .read(inventoryDaoProvider)
        .adjustToQuantity(
          productId: r.product.id,
          newQuantity: 0,
          movementType: StockMovementType.damage,
          now: now,
          note: 'تالف — كامل الرصيد',
          userName: 'المدير',
        );
  }

  Widget _footer(
    InventoryQuery query,
    AsyncValue<InventorySummary> summaryAsync,
  ) {
    final summary = summaryAsync.valueOrNull;
    return Row(
      children: [
        if (summary != null) ...[
          Text(
            'إجمالي المنتجات: ${summary.totalProducts}',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(width: 24),
          Text(
            'قيمة المخزون (تكلفة): ${Money.format(summary.stockValueP)}',
            style: const TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const Spacer(),
        IconButton(
          icon: const Icon(Icons.chevron_right_rounded),
          onPressed: query.page > 0
              ? () => ref.read(inventoryQueryProvider.notifier).state = query
                    .copyWith(page: query.page - 1)
              : null,
        ),
        Text('صفحة ${query.page + 1}'),
        IconButton(
          icon: const Icon(Icons.chevron_left_rounded),
          onPressed: () => ref.read(inventoryQueryProvider.notifier).state =
              query.copyWith(page: query.page + 1),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
}

// ---------------------------------------------------------------------------
// تبويب الصلاحية
// ---------------------------------------------------------------------------

class _ExpiryPanel extends ConsumerWidget {
  const _ExpiryPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(expiryBatchesProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('خطأ: $e')),
        data: (rows) {
          if (rows.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.verified_rounded,
                    size: 56,
                    color: AppColors.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'لا توجد دفعات قاربت على الانتهاء',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
            );
          }
          final groups = <ExpiryBucket, List<ExpiryBatchRow>>{};
          for (final r in rows) {
            groups.putIfAbsent(r.bucket, () => []).add(r);
          }
          return ListView(
            children: [
              for (final bucket in ExpiryBucket.values)
                if (groups[bucket] != null)
                  _bucketSection(context, ref, bucket, groups[bucket]!),
            ],
          );
        },
      ),
    );
  }

  Widget _bucketSection(
    BuildContext context,
    WidgetRef ref,
    ExpiryBucket bucket,
    List<ExpiryBatchRow> rows,
  ) {
    final (title, color, icon) = switch (bucket) {
      ExpiryBucket.expired => (
        'منتهي الصلاحية',
        AppColors.danger,
        Icons.dangerous_rounded,
      ),
      ExpiryBucket.within7 => (
        'خلال 7 أيام',
        AppColors.warning,
        Icons.warning_amber_rounded,
      ),
      ExpiryBucket.within30 => (
        'خلال 30 يومًا',
        AppColors.secondary,
        Icons.schedule_rounded,
      ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: AppColors.textOn(color),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${rows.length}',
                  style: TextStyle(
                    color: AppColors.textOn(color),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        Card(
          child: Column(
            children: [
              for (int i = 0; i < rows.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                _expiryRow(context, ref, rows[i], color),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _expiryRow(
    BuildContext context,
    WidgetRef ref,
    ExpiryBatchRow r,
    Color color,
  ) {
    final d = r.expiryDate;
    final dateStr =
        '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
    final daysLabel = r.daysLeft < 0
        ? 'منذ ${r.daysLeft.abs()} يوم'
        : r.daysLeft == 0
        ? 'ينتهي اليوم'
        : 'باقٍ ${r.daysLeft} يوم';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Text(
              r.product.nameAr,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              'صلاحية: $dateStr',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              daysLabel,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textOn(color),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              'الكمية: ${r.quantity}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          TextButton.icon(
            onPressed: () => _writeOff(context, ref, r),
            icon: const Icon(
              Icons.delete_sweep_rounded,
              size: 18,
              color: AppColors.danger,
            ),
            label: const Text(
              'تالف',
              style: TextStyle(color: AppColors.dangerText),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _writeOff(
    BuildContext context,
    WidgetRef ref,
    ExpiryBatchRow r,
  ) async {
    final ok = await showConfirmDialog(
      context,
      title: 'تالف الدفعة',
      message:
          'خصم دفعة «${r.product.nameAr}» (${r.quantity} قطعة) من المخزون وحذفها؟',
      confirmLabel: 'تأكيد',
      destructive: true,
    );
    if (!ok) return;
    final now = ref.read(appClockProvider).nowUtc();
    await ref
        .read(inventoryDaoProvider)
        .writeOffBatch(batchId: r.batchId, now: now, userName: 'المدير');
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
