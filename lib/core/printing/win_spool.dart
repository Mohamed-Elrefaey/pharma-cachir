import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

const bool _demoMode = bool.fromEnvironment('DEMO_MODE');

/// إرسال بايتات ESC/POS الخام مباشرة لطابعة Windows عبر WinSpool (FFI).
/// datatype = RAW حتى لا يتدخّل تعريف الطابعة في البيانات — متطلب PRN-02.
abstract final class WinSpool {
  /// أسماء الطابعات المثبّتة على Windows
  static List<String> listPrinters() {
    if (!Platform.isWindows) return const [];
    const flags = PRINTER_ENUM_LOCAL | PRINTER_ENUM_CONNECTIONS;
    final pcbNeeded = calloc<DWORD>();
    final pcReturned = calloc<DWORD>();
    try {
      // استدعاء أول لمعرفة الحجم المطلوب
      EnumPrinters(flags, nullptr, 4, nullptr, 0, pcbNeeded, pcReturned);
      final cb = pcbNeeded.value;
      if (cb == 0) return const [];

      final buffer = calloc<BYTE>(cb);
      try {
        final ok = EnumPrinters(
          flags,
          nullptr,
          4,
          buffer,
          cb,
          pcbNeeded,
          pcReturned,
        );
        if (ok == 0) return const [];
        final count = pcReturned.value;
        final printers = buffer.cast<PRINTER_INFO_4>();
        final names = <String>[];
        for (var i = 0; i < count; i++) {
          final name = printers[i].pPrinterName;
          if (name != nullptr) names.add(name.toDartString());
        }
        return names;
      } finally {
        calloc.free(buffer);
      }
    } finally {
      calloc.free(pcbNeeded);
      calloc.free(pcReturned);
    }
  }

  /// إرسال بيانات خام لطابعة باسمها. يعيد true عند النجاح.
  static bool sendRaw(String printerName, Uint8List data) {
    if (_demoMode) return true;
    if (!Platform.isWindows) return false;

    final phPrinter = calloc<HANDLE>();
    final printerNamePtr = printerName.toNativeUtf16();
    final docName = 'PharmaPOS'.toNativeUtf16();
    final dataType = 'RAW'.toNativeUtf16();
    final docInfo = calloc<DOC_INFO_1>();
    final dataPtr = calloc<BYTE>(data.length);
    final bytesWritten = calloc<DWORD>();

    try {
      if (OpenPrinter(printerNamePtr, phPrinter, nullptr) == 0) return false;
      final hPrinter = phPrinter.value;

      docInfo.ref
        ..pDocName = docName
        ..pOutputFile = nullptr
        ..pDatatype = dataType;

      try {
        if (StartDocPrinter(hPrinter, 1, docInfo.cast()) == 0) return false;
        if (StartPagePrinter(hPrinter) == 0) return false;

        dataPtr.asTypedList(data.length).setAll(0, data);
        final wrote = WritePrinter(
          hPrinter,
          dataPtr.cast(),
          data.length,
          bytesWritten,
        );

        EndPagePrinter(hPrinter);
        EndDocPrinter(hPrinter);
        return wrote != 0 && bytesWritten.value == data.length;
      } finally {
        ClosePrinter(hPrinter);
      }
    } catch (_) {
      return false;
    } finally {
      calloc.free(phPrinter);
      free(printerNamePtr);
      free(docName);
      free(dataType);
      calloc.free(docInfo);
      calloc.free(dataPtr);
      calloc.free(bytesWritten);
    }
  }
}
