import 'dart:typed_data';

/// صورة أحادية اللون (أبيض/أسود) — تمثيل وسيط بين رسم الإيصال وترميز ESC/POS.
/// كل بكسل بايت واحد: 1 = أسود (يُطبع)، 0 = أبيض.
class MonoBitmap {
  MonoBitmap(this.width, this.height)
      : pixels = Uint8List(width * height);

  MonoBitmap.fromPixels(this.width, this.height, this.pixels)
      : assert(pixels.length == width * height);

  final int width;
  final int height;
  final Uint8List pixels;

  bool isBlack(int x, int y) => pixels[y * width + x] != 0;

  void setBlack(int x, int y, bool black) {
    pixels[y * width + x] = black ? 1 : 0;
  }

  /// تحويل بايتات RGBA (من ui.Image) إلى صورة أحادية بعتبة السطوع.
  /// [threshold] 0..255؛ البكسل الأغمق من العتبة يصبح أسود.
  factory MonoBitmap.fromRgba(
    Uint8List rgba,
    int width,
    int height, {
    int threshold = 128,
  }) {
    final mono = MonoBitmap(width, height);
    for (var i = 0; i < width * height; i++) {
      final r = rgba[i * 4];
      final g = rgba[i * 4 + 1];
      final b = rgba[i * 4 + 2];
      final a = rgba[i * 4 + 3];
      // خلفية شفافة تُعامل كبيضاء
      final lum = a == 0 ? 255 : (0.299 * r + 0.587 * g + 0.114 * b).round();
      mono.pixels[i] = lum < threshold ? 1 : 0;
    }
    return mono;
  }
}
