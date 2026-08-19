import 'dart:io';
import 'dart:ui' as ui;

import 'package:intl/intl.dart' as intl;

import '../../data/daos/shifts_dao.dart';
import '../../data/database/app_database.dart';
import '../services/receipt_printer.dart';
import '../time/app_clock.dart';
import '../time/egypt_time.dart';
import '../utils/money.dart';
import 'esc_pos.dart';
import 'receipt_renderer.dart';
import 'win_spool.dart';

/// طباعة الإيصالات الحرارية عبر رسم raster + إرسال WinSpool الخام.
class WindowsReceiptPrinter implements ReceiptPrinter {
  WindowsReceiptPrinter({required this.db, required this.clock});

  final AppDatabase db;
  final AppClock clock;

  @override
  Future<PrintOutcome> printInvoice(int invoiceId) async {
    final printer = await db.getSetting(SettingKeys.invoicePrinter);
    final invoice = await (db.select(db.invoices)
          ..where((i) => i.id.equals(invoiceId)))
        .getSingleOrNull();
    if (invoice == null) return PrintOutcome.failed;
    final lines = await (db.select(db.invoiceLines)
          ..where((l) => l.invoiceId.equals(invoiceId)))
        .get();

    final content = await _buildContent(
      invoiceTitle: 'فاتورة #${invoice.shiftSerial}',
      barcode: invoice.barcode,
      createdAt: invoice.createdAt,
      cashierName: invoice.cashierName,
      prescription: invoice.prescriptionNumber,
      lines: lines
          .map((l) => ReceiptLine(
                name: l.productName,
                quantity: l.quantity,
                unitPriceText: Money.formatBare(l.unitPriceP),
                totalText: Money.formatBare(l.totalP),
              ))
          .toList(),
      subtotalP: invoice.subtotalP,
      discountP: invoice.discountP,
      totalP: invoice.totalP,
    );

    return _renderAndSend(printer, content, kickDrawer: true);
  }

  @override
  Future<PrintOutcome> printReturn(int returnId) async {
    final printer = await db.getSetting(SettingKeys.invoicePrinter);
    final ret = await (db.select(db.returns)
          ..where((r) => r.id.equals(returnId)))
        .getSingleOrNull();
    if (ret == null) return PrintOutcome.failed;
    final items = await (db.select(db.returnItems)
          ..where((r) => r.returnId.equals(returnId)))
        .get();

    final content = await _buildContent(
      invoiceTitle: 'مرتجع فاتورة',
      barcode: '90${returnId.toString().padLeft(9, '0')}',
      createdAt: ret.createdAt,
      cashierName: ret.cashierName,
      prescription: null,
      lines: items
          .map((l) => ReceiptLine(
                name: l.productName,
                quantity: l.quantity,
                unitPriceText: Money.formatBare(l.unitPriceP),
                totalText: Money.formatBare(l.totalP),
              ))
          .toList(),
      subtotalP: ret.totalP,
      discountP: 0,
      totalP: ret.totalP,
      footerNote: 'إجمالي المرتجع المسترد',
    );

    return _renderAndSend(printer, content);
  }

  @override
  Future<PrintOutcome> printZReport(int shiftId) async {
    final printer = await db.getSetting(SettingKeys.invoicePrinter);
    final report = await db.shiftsDao.buildZReport(shiftId);

    final content = await _buildZContent(report);
    return _renderAndSend(printer, content);
  }

  @override
  Future<PrintOutcome> printTest(String printerName) async {
    final content = await _buildContent(
      invoiceTitle: 'طباعة اختبار',
      barcode: '210000000001',
      createdAt: clock.nowUtc(),
      cashierName: 'اختبار',
      prescription: null,
      lines: [
        ReceiptLine(
            name: 'صنف تجريبي',
            quantity: 1,
            unitPriceText: '10.00',
            totalText: '10.00'),
      ],
      subtotalP: 1000,
      discountP: 0,
      totalP: 1000,
      footerNote: 'نجحت طباعة الاختبار ✓',
    );
    return _renderAndSend(printerName, content);
  }

  // -------------------------------------------------------------------------

  Future<PrintOutcome> _renderAndSend(String? printer, ReceiptContent content,
      {bool kickDrawer = false}) async {
    final bmp = await ReceiptRenderer.render(content);
    if (printer == null || printer.isEmpty || !Platform.isWindows) {
      return PrintOutcome.previewOnly;
    }
    final job = EscPos.buildJob(bmp, kickDrawer: kickDrawer);
    final ok = WinSpool.sendRaw(printer, job);
    return ok ? PrintOutcome.printed : PrintOutcome.failed;
  }

  Future<ReceiptContent> _buildContent({
    required String invoiceTitle,
    required String barcode,
    required DateTime createdAt,
    required String cashierName,
    required String? prescription,
    required List<ReceiptLine> lines,
    required int subtotalP,
    required int discountP,
    required int totalP,
    String? footerNote,
  }) async {
    final logo = await _loadLogo();
    return ReceiptContent(
      logo: logo,
      pharmacyName:
          await db.getSetting(SettingKeys.pharmacyName) ?? 'صيدلية',
      address: await db.getSetting(SettingKeys.pharmacyAddress) ?? '',
      phone: await db.getSetting(SettingKeys.pharmacyPhone) ?? '',
      commercialRegister:
          await db.getSetting(SettingKeys.commercialRegister) ?? '',
      invoiceBarcode: barcode,
      invoiceTitle: invoiceTitle,
      dateText: _formatDate(createdAt),
      cashierName: cashierName,
      prescriptionNumber: prescription,
      lines: lines,
      subtotalText: Money.format(subtotalP),
      discountText: discountP > 0 ? '− ${Money.format(discountP)}' : null,
      totalText: Money.format(totalP),
      footerNote: footerNote,
    );
  }

  Future<ReceiptContent> _buildZContent(ShiftZReport r) async {
    final logo = await _loadLogo();
    return ReceiptContent(
      logo: logo,
      pharmacyName: await db.getSetting(SettingKeys.pharmacyName) ?? 'صيدلية',
      address: await db.getSetting(SettingKeys.pharmacyAddress) ?? '',
      phone: await db.getSetting(SettingKeys.pharmacyPhone) ?? '',
      invoiceBarcode: 'Z${r.shift.id.toString().padLeft(9, '0')}',
      invoiceTitle: 'تقرير وردية (Z) — رقم ${r.shift.dailyNumber}',
      dateText: _formatDate(clock.nowUtc()),
      cashierName: r.shift.cashierName,
      lines: [
        _zLine('رأس المال', r.shift.openingCashP),
        _zLine('المبيعات', r.salesTotalP),
        _zLine('الخصومات', r.discountsTotalP),
        _zLine('المرتجعات', r.returnsTotalP),
        _zLine('مشتريات الدرج', r.drawerPurchasesP),
      ],
      subtotalText: '${r.invoiceCount} فاتورة',
      totalText: Money.format(r.expectedCashP),
      footerNote: 'المتوقع في الدرج',
    );
  }

  ReceiptLine _zLine(String label, int valueP) => ReceiptLine(
        name: label,
        quantity: 1,
        unitPriceText: '',
        totalText: Money.formatBare(valueP),
      );

  String _formatDate(DateTime utc) {
    final egypt = EgyptTime.fromUtc(utc.isUtc ? utc : utc.toUtc());
    return intl.DateFormat('yyyy/MM/dd — hh:mm a', 'ar').format(egypt);
  }

  Future<ui.Image?> _loadLogo() async {
    final path = await db.getSetting(SettingKeys.logoPath);
    if (path == null || path.isEmpty) return null;
    final file = File(path);
    if (!await file.exists()) return null;
    try {
      return await decodeLogo(await file.readAsBytes());
    } catch (_) {
      return null;
    }
  }
}
