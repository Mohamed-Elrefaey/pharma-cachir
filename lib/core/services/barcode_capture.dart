import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// التقاط عام لقارئ الباركود (HID) على مستوى التطبيق كله — متطلب POS-01:
/// المسح يضيف المنتج فورًا دون الحاجة لتحديد خانة البحث.
///
/// التمييز عن الكتابة اليدوية يعتمد على سرعة التتابع: القارئ يرسل الأحرف
/// بفواصل أقل من [interKeyGap]، وينهي بـ Enter.
class BarcodeCaptureService {
  static const Duration interKeyGap = Duration(milliseconds: 35);
  static const int minLength = 4;

  final StreamController<String> _scans = StreamController.broadcast();
  final StringBuffer _buffer = StringBuffer();
  DateTime? _lastKeyAt;

  /// بث المسحات الملتقطة — تشترك فيه الشاشة النشطة (كاشير/منتجات/مخزون)
  Stream<String> get scans => _scans.stream;

  /// يُستدعى من HardwareKeyboard handler في جذر التطبيق.
  /// يعيد true إذا كان الحدث جزءًا من مسح باركود (فيُبتلع ولا يصل للحقول).
  bool handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return false;

    final now = DateTime.now();
    final gap = _lastKeyAt == null ? null : now.difference(_lastKeyAt!);
    _lastKeyAt = now;

    // فجوة كبيرة = بداية إدخال جديد
    if (gap == null || gap > interKeyGap) {
      final wasFast = _buffer.length >= 2 && gap != null && gap <= interKeyGap;
      if (!wasFast) _buffer.clear();
    }

    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      if (_buffer.length >= minLength) {
        final code = _buffer.toString();
        _buffer.clear();
        _scans.add(code);
        return true; // ابتلاع Enter الخاص بالقارئ
      }
      _buffer.clear();
      return false;
    }

    final char = event.character;
    if (char != null && char.length == 1 && _isBarcodeChar(char)) {
      _buffer.write(char);
    }
    return false;
  }

  bool _isBarcodeChar(String c) {
    final code = c.codeUnitAt(0);
    return code >= 0x21 && code <= 0x7E; // ASCII مطبوع
  }

  void dispose() => _scans.close();
}

final barcodeCaptureProvider = Provider<BarcodeCaptureService>((ref) {
  final service = BarcodeCaptureService();
  ref.onDispose(service.dispose);
  return service;
});

/// غلاف يُركّب مرة واحدة في جذر التطبيق ليلتقط أحداث لوحة المفاتيح كلها
class GlobalBarcodeListener extends ConsumerStatefulWidget {
  const GlobalBarcodeListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<GlobalBarcodeListener> createState() =>
      _GlobalBarcodeListenerState();
}

class _GlobalBarcodeListenerState extends ConsumerState<GlobalBarcodeListener> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  bool _onKey(KeyEvent event) {
    return ref.read(barcodeCaptureProvider).handleKeyEvent(event);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
