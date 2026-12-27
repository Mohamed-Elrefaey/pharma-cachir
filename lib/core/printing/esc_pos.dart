import 'dart:typed_data';

import 'mono_bitmap.dart';

/// ترميز أوامر ESC/POS لطابعة حرارية 80مم.
/// الإيصال يُرسل كصورة نقطية (raster) لدعم العربية بالكامل — متطلب PRN-01.
abstract final class EscPos {
  static const int _esc = 0x1B;
  static const int _gs = 0x1D;

  /// تهيئة الطابعة
  static List<int> get init => [_esc, 0x40];

  /// تغذية [n] أسطر
  static List<int> feed(int n) => [_esc, 0x64, n.clamp(0, 255)];

  /// قطع جزئي للورق
  static List<int> get partialCut => [_gs, 0x56, 0x01];

  /// فتح درج الكاش (نبضة على الطرف 2)
  static List<int> get openDrawer => [_esc, 0x70, 0x00, 0x19, 0xFA];

  /// ترميز صورة أحادية بأمر GS v 0 (raster bit image).
  /// عرض الصورة يجب ألا يتجاوز 576 نقطة (طابعة 80مم بدقة 203dpi).
  static Uint8List rasterImage(MonoBitmap bmp) {
    final widthBytes = (bmp.width + 7) ~/ 8;
    final data = Uint8List(widthBytes * bmp.height);

    for (var y = 0; y < bmp.height; y++) {
      for (var x = 0; x < bmp.width; x++) {
        if (bmp.isBlack(x, y)) {
          final byteIndex = y * widthBytes + (x >> 3);
          // البت الأعلى قيمة أولًا (MSB first)
          data[byteIndex] |= 0x80 >> (x & 7);
        }
      }
    }

    final header = <int>[
      _gs, 0x76, 0x30, 0x00, // GS v 0, m=0
      widthBytes & 0xFF, (widthBytes >> 8) & 0xFF, // xL, xH (بالبايت)
      bmp.height & 0xFF, (bmp.height >> 8) & 0xFF, // yL, yH (بالنقطة)
    ];

    final builder = BytesBuilder()
      ..add(header)
      ..add(data);
    return builder.toBytes();
  }

  /// بناء مهمة طباعة كاملة: تهيئة → الصورة → تغذية → قطع.
  static Uint8List buildJob(
    MonoBitmap bmp, {
    bool cut = true,
    bool kickDrawer = false,
  }) {
    final builder = BytesBuilder()..add(init);
    if (kickDrawer) builder.add(openDrawer);
    builder
      ..add(rasterImage(bmp))
      ..add(feed(3));
    if (cut) builder.add(partialCut);
    return builder.toBytes();
  }
}
