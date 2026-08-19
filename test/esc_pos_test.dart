import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pharma_cachir/core/printing/esc_pos.dart';
import 'package:pharma_cachir/core/printing/mono_bitmap.dart';

void main() {
  test('rasterImage يبني ترويسة GS v 0 بأبعاد صحيحة', () {
    // صورة 16×2 → عرض بايتين
    final bmp = MonoBitmap(16, 2);
    final bytes = EscPos.rasterImage(bmp);

    expect(bytes[0], 0x1D); // GS
    expect(bytes[1], 0x76); // v
    expect(bytes[2], 0x30); // 0
    expect(bytes[3], 0x00); // m
    expect(bytes[4], 2); // xL: عرض بايتين
    expect(bytes[5], 0);
    expect(bytes[6], 2); // yL: ارتفاع سطرين
    expect(bytes[7], 0);
    // 8 بايت ترويسة + (2 عرض × 2 ارتفاع) = 12
    expect(bytes.length, 12);
  });

  test('البكسل الأسود يُضبط في البت الصحيح (MSB أولًا)', () {
    final bmp = MonoBitmap(8, 1);
    bmp.setBlack(0, 0, true); // البت الأعلى → 0x80
    bmp.setBlack(7, 0, true); // البت الأدنى → 0x01
    final bytes = EscPos.rasterImage(bmp);
    // آخر بايت هو بيانات الصورة (بعد 8 ترويسة)
    expect(bytes.last, 0x81);
  });

  test('عرض غير مضاعف لـ8 يُقرَّب لأعلى في عدد البايتات', () {
    final bmp = MonoBitmap(10, 1); // 10 بت → بايتان
    final bytes = EscPos.rasterImage(bmp);
    expect(bytes[4], 2); // xL
    expect(bytes.length, 8 + 2);
  });

  test('buildJob يضيف التهيئة والقطع', () {
    final bmp = MonoBitmap(8, 1);
    final job = EscPos.buildJob(bmp);
    // يبدأ بـ ESC @ (تهيئة)
    expect(job[0], 0x1B);
    expect(job[1], 0x40);
    // ينتهي بأمر القطع GS V 1
    expect(job.sublist(job.length - 3), Uint8List.fromList([0x1D, 0x56, 0x01]));
  });

  test('fromRgba يحوّل حسب عتبة السطوع', () {
    // بكسل أسود معتم + بكسل أبيض
    final rgba = Uint8List.fromList([
      0, 0, 0, 255, // أسود
      255, 255, 255, 255, // أبيض
    ]);
    final bmp = MonoBitmap.fromRgba(rgba, 2, 1);
    expect(bmp.isBlack(0, 0), isTrue);
    expect(bmp.isBlack(1, 0), isFalse);
  });
}
