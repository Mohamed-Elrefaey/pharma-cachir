import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../printing/windows_receipt_printer.dart';
import '../time/app_clock.dart';

/// واجهة الطباعة — التنفيذ الحرارية ESC/POS raster تُبنى في هذه المرحلة.
/// عند غياب طابعة مهيأة يعود بمسار «معاينة» دون تعطيل تدفق البيع.
abstract interface class ReceiptPrinter {
  Future<PrintOutcome> printInvoice(int invoiceId);
  Future<PrintOutcome> printReturn(int returnId);
  Future<PrintOutcome> printZReport(int shiftId);

  /// طباعة اختبار من الإعدادات (PRN-04)
  Future<PrintOutcome> printTest(String printerName);
}

enum PrintOutcome { printed, previewOnly, failed }

final receiptPrinterProvider = Provider<ReceiptPrinter>((ref) {
  return WindowsReceiptPrinter(
    db: ref.watch(databaseProvider),
    clock: ref.watch(appClockProvider),
  );
});
