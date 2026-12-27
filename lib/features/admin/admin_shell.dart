import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../inventory/inventory_screen.dart';
import '../products/products_screen.dart';
import '../reports/dashboard_screen.dart';
import '../reports/reports_screen.dart';
import '../settings/settings_screen.dart';
import '../suppliers/purchase_orders_screen.dart';
import '../suppliers/suppliers_screen.dart';
import '../shell/app_mode.dart';

/// لوحة الإدارة — قفل تلقائي بعد 5 دقائق دون نشاط (متطلب الأمان)
const Duration kAdminIdleTimeout = Duration(minutes: 5);

enum AdminSection {
  dashboard('الرئيسية', Icons.dashboard_rounded),
  products('المنتجات', Icons.medication_rounded),
  inventory('المخزون', Icons.inventory_2_rounded),
  suppliers('الموردون', Icons.local_shipping_rounded),
  purchaseOrders('طلبيات الشراء', Icons.receipt_long_rounded),
  reports('التقارير', Icons.insights_rounded),
  settings('الإعدادات', Icons.settings_rounded);

  const AdminSection(this.label, this.icon);

  final String label;
  final IconData icon;
}

class AdminShell extends ConsumerStatefulWidget {
  const AdminShell({super.key});

  @override
  ConsumerState<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends ConsumerState<AdminShell> {
  AdminSection _section = AdminSection.dashboard;
  Timer? _idleTimer;

  @override
  void initState() {
    super.initState();
    _resetIdleTimer();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  bool _onKey(KeyEvent event) {
    _resetIdleTimer();
    return false;
  }

  void _resetIdleTimer() {
    _idleTimer?.cancel();
    _idleTimer = Timer(kAdminIdleTimeout, _lock);
  }

  void _lock() {
    if (!mounted) return;
    ref.read(appModeProvider.notifier).state = AppMode.cashier;
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // أي حركة مؤشر تعيد ضبط مؤقّت الخمول
    return Listener(
      onPointerDown: (_) => _resetIdleTimer(),
      onPointerSignal: (_) => _resetIdleTimer(),
      onPointerHover: (_) => _resetIdleTimer(),
      child: Scaffold(
        body: Row(
          children: [
            _buildRail(context),
            const VerticalDivider(width: 1),
            Expanded(child: _buildSection(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildRail(BuildContext context) {
    return Container(
      width: 220,
      color: AppColors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: AppColors.heroGradient,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.local_pharmacy_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PharmaPOS',
                        style: Theme.of(
                          context,
                        ).textTheme.titleMedium?.copyWith(fontSize: 15),
                      ),
                      Text(
                        'لوحة الإدارة',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(),
          const SizedBox(height: 8),
          for (final section in AdminSection.values)
            _RailItem(
              section: section,
              selected: section == _section,
              onTap: () => setState(() => _section = section),
            ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: OutlinedButton.icon(
              onPressed: _lock,
              icon: const Icon(Icons.point_of_sale_rounded, size: 18),
              label: const Text('العودة للكاشير'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection(BuildContext context) {
    if (_section == AdminSection.dashboard) {
      return const DashboardScreen();
    }
    if (_section == AdminSection.reports) {
      return const ReportsScreen();
    }
    if (_section == AdminSection.products) {
      return const ProductsScreen();
    }
    if (_section == AdminSection.inventory) {
      return const InventoryScreen();
    }
    if (_section == AdminSection.suppliers) {
      return const SuppliersScreen();
    }
    if (_section == AdminSection.purchaseOrders) {
      return const PurchaseOrdersScreen();
    }
    if (_section == AdminSection.settings) {
      return const SettingsScreen();
    }
    // بقية الشاشات placeholder — تُستبدل بالوحدات الفعلية في المراحل القادمة
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: AppColors.border),
            ),
            child: Icon(_section.icon, size: 40, color: AppColors.textMuted),
          ),
          const SizedBox(height: 24),
          Text(
            _section.label,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'هذه الوحدة قيد التنفيذ في المراحل القادمة',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.section,
    required this.selected,
    required this.onTap,
  });

  final AdminSection section;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Material(
        // Solid surface + accent bar: translucent green over navy looked muddy.
        color: selected ? AppColors.surfaceRaised : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: selected
              ? const BorderSide(color: AppColors.primary)
              : BorderSide.none,
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(
                  section.icon,
                  size: 20,
                  color: selected ? AppColors.primary : AppColors.textMuted,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    section.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected
                          ? AppColors.primary
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
