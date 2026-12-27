import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' as intl;

import '../../core/services/barcode_capture.dart';
import '../../core/services/receipt_printer.dart';
import '../../core/theme/app_colors.dart';
import '../../core/time/app_clock.dart';
import '../../core/time/egypt_time.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../data/database/app_database.dart';
import '../../data/database/tables.dart';
import '../inventory/inventory_providers.dart';
import '../products/product_form_dialog.dart';
import '../products/products_providers.dart';
import '../shell/app_mode.dart';
import '../shell/pin_dialog.dart';
import 'cart_controller.dart';
import 'cashier_providers.dart';
import 'held_orders_dialog.dart';
import 'open_shift_dialog.dart';
import 'return_dialog.dart';
import 'z_report_dialog.dart';

/// شاشة الكاشير — قلب النظام: البيع بالمسح، الخصم، الروشتة، الدفع/التعليق/المرتجع.
class CashierScreen extends ConsumerStatefulWidget {
  const CashierScreen({super.key});

  @override
  ConsumerState<CashierScreen> createState() => _CashierScreenState();
}

class _CashierScreenState extends ConsumerState<CashierScreen> {
  Timer? _ticker;
  StreamSubscription<String>? _scanSub;

  double _splitRatio = 0.42;
  bool _productsCollapsed = false;
  bool _settingsLoaded = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _scanSub = ref.read(barcodeCaptureProvider).scans.listen(_onScan);
    _loadLayout();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeRecoverShift());
  }

  Future<void> _loadLayout() async {
    final db = ref.read(databaseProvider);
    final ratio = double.tryParse(
      await db.getSetting(SettingKeys.cashierSplitRatio) ?? '0.42',
    );
    final collapsed =
        (await db.getSetting(SettingKeys.cashierProductsCollapsed)) == '1';
    if (mounted) {
      setState(() {
        _splitRatio = (ratio ?? 0.42).clamp(0.25, 0.75);
        _productsCollapsed = collapsed;
        _settingsLoaded = true;
      });
    }
  }

  void _saveLayout() {
    final db = ref.read(databaseProvider);
    db.setSetting(
      SettingKeys.cashierSplitRatio,
      _splitRatio.toStringAsFixed(3),
    );
    db.setSetting(
      SettingKeys.cashierProductsCollapsed,
      _productsCollapsed ? '1' : '0',
    );
  }

  // -------------------------------------------------------------------------
  // استرداد الوردية بعد الانهيار (معيار القبول #7)
  // -------------------------------------------------------------------------

  Future<void> _maybeRecoverShift() async {
    if (ref.read(shiftRecoveryHandledProvider)) return;
    final shift = await ref.read(shiftsDaoProvider).currentOpenShift();
    if (shift == null || !mounted) return;
    ref.read(shiftRecoveryHandledProvider.notifier).state = true;

    final resume = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('وردية مفتوحة سابقًا'),
        content: Text(
          'تم العثور على وردية «${shift.cashierName}» (رقم ${shift.dailyNumber}) '
          'لم تُغلق. هل تريد استئنافها أم إغلاقها بتقرير؟',
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إغلاق بتقرير'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('استئناف'),
          ),
        ],
      ),
    );
    if (resume == false && mounted) {
      await _closeShift(reasonCrash: true);
    }
  }

  // -------------------------------------------------------------------------
  // إضافة الأصناف
  // -------------------------------------------------------------------------

  Future<void> _onScan(String code) async {
    if (!mounted || !ModalRoute.of(context)!.isCurrent) return;
    if (ref.read(openShiftProvider).valueOrNull == null) return;

    final dao = ref.read(productsDaoProvider);
    final product = await dao.findByBarcode(code);
    if (!mounted) return;

    if (product != null) {
      await _addProduct(product);
    } else {
      // منتج غير مسجّل — عرض الإضافة (POS-04)
      final add = await showConfirmDialog(
        context,
        title: 'منتج غير مسجّل',
        message: 'الباركود «$code» غير موجود. هل تريد إضافته الآن؟',
        confirmLabel: 'إضافة',
      );
      if (!add || !mounted) return;
      final newId = await showProductFormDialog(context, lockedBarcode: code);
      if (newId == null || !mounted) return;
      final created = await dao.findById(newId);
      if (created != null && mounted) await _addProduct(created);
    }
  }

  Future<void> _addProduct(Product product) async {
    final inv = ref.read(inventoryDaoProvider);
    final clock = ref.read(appClockProvider);
    final db = ref.read(databaseProvider);

    // منع بيع المنتهي على مستوى الدفعة (POS-11)
    final nearest = await inv.nearestValidExpiry(product.id);
    if (nearest != null) {
      final days = EgyptTime.daysUntil(clock.nowEgypt(), nearest);
      if (days < 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'لا يمكن بيع منتج منتهي الصلاحية — سجّله كتالف أولًا',
            ),
            backgroundColor: AppColors.dangerFill,
          ),
        );
        return;
      }
    }

    final stock = await inv.currentStock(product.id);
    final inCart = ref.read(cartControllerProvider).qtyOf(product.id);
    final available =
        stock - inCart; // المتاح = الرصيد − ما في الفاتورة (POS-08)
    final warningsOn =
        (await db.getSetting(SettingKeys.lowStockWarnings)) != '0';

    if (available <= 0 && warningsOn) {
      if (!mounted) return;
      final proceed = await showConfirmDialog(
        context,
        title: 'المنتج غير متوفر',
        message:
            '«${product.nameAr}» رصيده ${stock <= 0 ? 'صفر' : stock}. هل تريد إضافته للفاتورة؟ (بيع بالسالب)',
        confirmLabel: 'إضافة',
      );
      if (!proceed) return;
    }

    ref
        .read(cartControllerProvider.notifier)
        .addProduct(
          productId: product.id,
          nameAr: product.nameAr,
          unitPriceP: product.salePriceP,
        );
  }

  // -------------------------------------------------------------------------
  // الدفع / التعليق / الإلغاء / المرتجع
  // -------------------------------------------------------------------------

  Future<void> _pay() async {
    final shift = ref.read(openShiftProvider).valueOrNull;
    final cart = ref.read(cartControllerProvider);
    if (shift == null || cart.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final controller = ref.read(cartControllerProvider.notifier);
      final clock = ref.read(appClockProvider);
      final invoice = await ref
          .read(salesDaoProvider)
          .checkout(
            shiftId: shift.id,
            cashierName: shift.cashierName,
            lines: controller.toSaleLines(),
            discountP: cart.effectiveDiscountP,
            prescriptionNumber: cart.prescriptionNumber,
            nowUtc: clock.nowUtc(),
          );
      controller.clear();
      final outcome = await ref
          .read(receiptPrinterProvider)
          .printInvoice(invoice.id);
      if (mounted) {
        _toast(
          'تم البيع — فاتورة #${invoice.shiftSerial} بقيمة ${Money.format(invoice.totalP)}'
          '${outcome == PrintOutcome.previewOnly ? ' (الطباعة تُفعّل في المرحلة 3)' : ''}',
        );
      }
    } catch (e) {
      if (mounted) _toast('تعذّر إتمام البيع: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _hold() async {
    final shift = ref.read(openShiftProvider).valueOrNull;
    final cart = ref.read(cartControllerProvider);
    if (shift == null || cart.isEmpty || _busy) return;
    final controller = ref.read(cartControllerProvider.notifier);
    final clock = ref.read(appClockProvider);
    await ref
        .read(salesDaoProvider)
        .holdInvoice(
          shiftId: shift.id,
          cashierName: shift.cashierName,
          lines: controller.toSaleLines(),
          discountP: cart.effectiveDiscountP,
          prescriptionNumber: cart.prescriptionNumber,
          nowUtc: clock.nowUtc(),
        );
    controller.clear();
    if (mounted) _toast('تم تعليق الفاتورة');
  }

  Future<void> _cancel() async {
    if (ref.read(cartControllerProvider).isEmpty) return;
    final ok = await showConfirmDialog(
      context,
      title: 'إلغاء الفاتورة',
      message: 'هل تريد إلغاء الفاتورة الحالية؟',
      confirmLabel: 'إلغاء الفاتورة',
      destructive: true,
    );
    if (ok) ref.read(cartControllerProvider.notifier).clear();
  }

  Future<void> _openHeld() async {
    final lines = await showHeldOrdersDialog(context);
    if (lines != null) {
      ref.read(cartControllerProvider.notifier).loadFrom(lines);
    }
  }

  Future<void> _return() async {
    final shift = ref.read(openShiftProvider).valueOrNull;
    if (shift == null) return;
    await showReturnDialog(context, shift: shift);
  }

  Future<void> _closeShift({bool reasonCrash = false}) async {
    final shift =
        ref.read(openShiftProvider).valueOrNull ??
        await ref.read(shiftsDaoProvider).currentOpenShift();
    if (shift == null) return;
    final clock = ref.read(appClockProvider);
    final report = await ref
        .read(shiftsDaoProvider)
        .closeShift(
          shiftId: shift.id,
          nowUtc: clock.nowUtc(),
          reason: reasonCrash
              ? ShiftCloseReason.crashRecovered
              : ShiftCloseReason.manual,
        );
    await ref.read(receiptPrinterProvider).printZReport(shift.id);
    if (mounted) await showZReportDialog(context, report: report);
  }

  Future<void> _openAdmin() async {
    final ok = await showPinDialog(context);
    if (ok && mounted) {
      ref.read(appModeProvider.notifier).state = AppMode.admin;
    }
  }

  void _toast(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? AppColors.dangerFill : AppColors.primaryFill,
      ),
    );
  }

  // -------------------------------------------------------------------------
  // البناء
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final shiftAsync = ref.watch(openShiftProvider);
    final now = ref.read(appClockProvider).nowEgypt();
    final date = intl.DateFormat('EEEE d MMMM yyyy', 'ar').format(now);
    final time = intl.DateFormat('hh:mm:ss a', 'ar').format(now);
    final heldCount = ref.watch(heldInvoicesProvider).valueOrNull?.length ?? 0;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f12): _pay,
        const SingleActivator(LogicalKeyboardKey.f8): _hold,
        const SingleActivator(LogicalKeyboardKey.f10): _return,
        const SingleActivator(LogicalKeyboardKey.escape): _cancel,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: Column(
            children: [
              _TopBar(
                date: date,
                time: time,
                shift: shiftAsync.valueOrNull,
                heldCount: heldCount,
                onHeld: _openHeld,
                onReturn: _return,
                onCloseShift: _closeShift,
                onAdminTap: _openAdmin,
              ),
              Expanded(
                child: !_settingsLoaded
                    ? const Center(child: CircularProgressIndicator())
                    : shiftAsync.when(
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (e, _) => Center(child: Text('خطأ: $e')),
                        data: (shift) => shift == null
                            ? _ShiftGate(
                                onOpen: () => showOpenShiftDialog(context),
                              )
                            : _buildPos(),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPos() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final invoiceWidth = _productsCollapsed
            ? constraints.maxWidth
            : constraints.maxWidth * _splitRatio;
        return Row(
          children: [
            SizedBox(
              width: invoiceWidth,
              child: _InvoicePanel(
                busy: _busy,
                onPay: _pay,
                onHold: _hold,
                onCancel: _cancel,
                productsCollapsed: _productsCollapsed,
                onToggleProducts: () {
                  setState(() => _productsCollapsed = !_productsCollapsed);
                  _saveLayout();
                },
              ),
            ),
            if (!_productsCollapsed) ...[
              _Divider(
                onDrag: (dx) {
                  setState(() {
                    _splitRatio = (_splitRatio + dx / constraints.maxWidth)
                        .clamp(0.25, 0.75);
                  });
                },
                onEnd: _saveLayout,
              ),
              Expanded(child: _ProductsPanel(onPick: _addProduct)),
            ],
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _scanSub?.cancel();
    super.dispose();
  }
}

// ===========================================================================
// الشريط العلوي
// ===========================================================================

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.date,
    required this.time,
    required this.shift,
    required this.heldCount,
    required this.onHeld,
    required this.onReturn,
    required this.onCloseShift,
    required this.onAdminTap,
  });

  final String date;
  final String time;
  final Shift? shift;
  final int heldCount;
  final VoidCallback onHeld;
  final VoidCallback onReturn;
  final VoidCallback onCloseShift;
  final VoidCallback onAdminTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              gradient: AppColors.heroGradient,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.local_pharmacy_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Text('PharmaPOS', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(width: 20),
          _Chip(icon: Icons.schedule_rounded, label: time),
          const SizedBox(width: 8),
          _Chip(icon: Icons.calendar_today_rounded, label: date),
          const Spacer(),
          if (shift != null) ...[
            _Chip(
              icon: Icons.badge_rounded,
              label: 'وردية ${shift!.dailyNumber} — ${shift!.cashierName}',
              color: AppColors.primary,
            ),
            const SizedBox(width: 8),
            _ActionButton(
              icon: Icons.pause_circle_outline_rounded,
              label: 'المعلّقة${heldCount > 0 ? ' ($heldCount)' : ''}',
              onTap: onHeld,
            ),
            const SizedBox(width: 8),
            _ActionButton(
              icon: Icons.assignment_return_rounded,
              label: 'مرتجع (F10)',
              onTap: onReturn,
            ),
            const SizedBox(width: 8),
            _ActionButton(
              icon: Icons.stop_circle_outlined,
              label: 'إغلاق الوردية',
              onTap: onCloseShift,
            ),
          ] else
            const _Chip(
              icon: Icons.badge_outlined,
              label: 'لا توجد وردية مفتوحة',
              color: AppColors.textMuted,
            ),
          const SizedBox(width: 16),
          FilledButton.tonalIcon(
            onPressed: onAdminTap,
            icon: const Icon(Icons.admin_panel_settings_rounded, size: 18),
            label: const Text('الإدارة'),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// بوابة الوردية
// ===========================================================================

class _ShiftGate extends StatelessWidget {
  const _ShiftGate({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 110,
            height: 110,
            decoration: BoxDecoration(
              gradient: AppColors.heroGradient,
              borderRadius: BorderRadius.circular(32),
              boxShadow: AppColors.glow(AppColors.primary, opacity: .3),
            ),
            child: const Icon(
              Icons.point_of_sale_rounded,
              size: 52,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 28),
          Text('ابدأ يومك', style: Theme.of(context).textTheme.displayLarge),
          const SizedBox(height: 8),
          Text(
            'افتح وردية للبدء في البيع',
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 28),
          ElevatedButton.icon(
            onPressed: onOpen,
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Text('فتح وردية'),
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// قسم الفاتورة
// ===========================================================================

class _InvoicePanel extends ConsumerStatefulWidget {
  const _InvoicePanel({
    required this.busy,
    required this.onPay,
    required this.onHold,
    required this.onCancel,
    required this.productsCollapsed,
    required this.onToggleProducts,
  });

  final bool busy;
  final VoidCallback onPay;
  final VoidCallback onHold;
  final VoidCallback onCancel;
  final bool productsCollapsed;
  final VoidCallback onToggleProducts;

  @override
  ConsumerState<_InvoicePanel> createState() => _InvoicePanelState();
}

class _InvoicePanelState extends ConsumerState<_InvoicePanel> {
  final _discount = TextEditingController();
  final _prescription = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartControllerProvider);
    final controller = ref.read(cartControllerProvider.notifier);

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.bg,
        border: Border(left: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        children: [
          _panelHeader(context),
          Expanded(
            child: cart.isEmpty
                ? _emptyCart(context)
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: cart.lines.length,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, indent: 16, endIndent: 16),
                    itemBuilder: (context, i) =>
                        _line(context, controller, cart.lines[i]),
                  ),
          ),
          _totalsAndActions(context, cart, controller),
        ],
      ),
    );
  }

  Widget _panelHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          const Icon(Icons.receipt_long_rounded, color: AppColors.primary),
          const SizedBox(width: 10),
          Text(
            'الفاتورة الحالية',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Spacer(),
          IconButton(
            tooltip: widget.productsCollapsed
                ? 'إظهار المنتجات'
                : 'إخفاء المنتجات (توسيع الفاتورة)',
            onPressed: widget.onToggleProducts,
            icon: Icon(
              widget.productsCollapsed
                  ? Icons.view_sidebar_rounded
                  : Icons.chevron_left_rounded,
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyCart(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.qr_code_scanner_rounded,
            size: 56,
            color: AppColors.textMuted,
          ),
          const SizedBox(height: 16),
          Text(
            'امسح باركود المنتج للبدء',
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _line(BuildContext context, CartController controller, CartLine line) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.nameAr,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                Text(
                  Money.format(line.unitPriceP),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          _qtyStepper(controller, line),
          SizedBox(
            width: 92,
            child: Text(
              Money.format(line.totalP),
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            icon: const Icon(
              Icons.close_rounded,
              size: 18,
              color: AppColors.textMuted,
            ),
            onPressed: () => controller.removeLine(line.productId),
          ),
        ],
      ),
    );
  }

  Widget _qtyStepper(CartController controller, CartLine line) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _stepBtn(
            Icons.remove_rounded,
            () => controller.setQuantity(line.productId, line.quantity - 1),
          ),
          SizedBox(
            width: 36,
            child: Text(
              '${line.quantity}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          _stepBtn(
            Icons.add_rounded,
            () => controller.setQuantity(line.productId, line.quantity + 1),
          ),
        ],
      ),
    );
  }

  Widget _stepBtn(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Icon(icon, size: 16, color: AppColors.primary),
      ),
    );
  }

  Widget _totalsAndActions(
    BuildContext context,
    CartState cart,
    CartController controller,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _prescription,
                  onChanged: controller.setPrescription,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'رقم الروشتة (اختياري)',
                    prefixIcon: Icon(Icons.description_outlined, size: 18),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 130,
                child: TextField(
                  controller: _discount,
                  keyboardType: TextInputType.number,
                  onChanged: (v) =>
                      controller.setDiscount(Money.parseToPiasters(v) ?? 0),
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'خصم (ج.م)',
                    prefixIcon: Icon(Icons.percent_rounded, size: 18),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _totalRow('الإجمالي الفرعي', Money.format(cart.subtotalP)),
          if (cart.effectiveDiscountP > 0)
            _totalRow(
              'الخصم',
              '− ${Money.format(cart.effectiveDiscountP)}',
              color: AppColors.warning,
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Text(
                'الإجمالي',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Text(
                Money.format(cart.totalP),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: cart.isEmpty ? null : widget.onCancel,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('إلغاء (Esc)'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: cart.isEmpty ? null : widget.onHold,
                  icon: const Icon(Icons.pause_rounded, size: 18),
                  label: const Text('تعليق (F8)'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed: (cart.isEmpty || widget.busy) ? null : widget.onPay,
              icon: widget.busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.payments_rounded),
              label: Text(
                'دفع (F12) — ${Money.format(cart.totalP)}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _totalRow(String label, String value, {Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(label, style: const TextStyle(color: AppColors.textSecondary)),
          const Spacer(),
          Text(
            value,
            style: TextStyle(fontWeight: FontWeight.w600, color: color),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _discount.dispose();
    _prescription.dispose();
    super.dispose();
  }
}

// ===========================================================================
// قسم المنتجات
// ===========================================================================

final _saleSearchProvider = StateProvider<String>((ref) => '');

final _saleProductsProvider = StreamProvider.autoDispose((ref) {
  final query = ref.watch(_saleSearchProvider);
  return ref.watch(productsDaoProvider).watchForSale(query: query, limit: 60);
});

class _ProductsPanel extends ConsumerStatefulWidget {
  const _ProductsPanel({required this.onPick});

  final Future<void> Function(Product) onPick;

  @override
  ConsumerState<_ProductsPanel> createState() => _ProductsPanelState();
}

class _ProductsPanelState extends ConsumerState<_ProductsPanel> {
  final _search = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_saleProductsProvider);

    return Container(
      color: AppColors.bg,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _search,
              onChanged: (v) =>
                  ref.read(_saleSearchProvider.notifier).state = v,
              decoration: InputDecoration(
                hintText: 'ابحث عن منتج بالاسم أو الكود...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _search.clear();
                          ref.read(_saleSearchProvider.notifier).state = '';
                        },
                      ),
              ),
            ),
          ),
          Expanded(
            child: async.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('خطأ: $e')),
              data: (rows) => rows.isEmpty
                  ? const Center(
                      child: Text(
                        'لا توجد منتجات',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 220,
                            mainAxisExtent: 108,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                          ),
                      itemCount: rows.length,
                      itemBuilder: (context, i) =>
                          _productCard(rows[i].product, rows[i].stock),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _productCard(Product p, int stock) {
    final low = stock <= p.lowStockThreshold;
    return InkWell(
      onTap: () => widget.onPick(p),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                p.nameAr,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                // Long prices shrink instead of overflowing past the stock badge.
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      Money.format(p.salePriceP),
                      maxLines: 1,
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: (low ? AppColors.warning : AppColors.textSecondary)
                        .withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '$stock',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: low ? AppColors.warning : AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }
}

// ===========================================================================
// عناصر مشتركة
// ===========================================================================

class _Divider extends StatelessWidget {
  const _Divider({required this.onDrag, required this.onEnd});

  final void Function(double dx) onDrag;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      child: GestureDetector(
        onHorizontalDragUpdate: (d) => onDrag(-d.delta.dx),
        onHorizontalDragEnd: (_) => onEnd(),
        child: Container(
          width: 8,
          color: Colors.transparent,
          child: Center(child: Container(width: 2, color: AppColors.border)),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 16),
      label: Text(label, style: const TextStyle(fontSize: 12.5)),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.neutral,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: c),
          const SizedBox(width: 7),
          Text(label, style: TextStyle(fontSize: 12.5, color: c)),
        ],
      ),
    );
  }
}
