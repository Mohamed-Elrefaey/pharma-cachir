import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:barcode/barcode.dart';
import 'package:flutter/material.dart';

import 'mono_bitmap.dart';

/// عرض الطباعة الحرارية 80مم بدقة 203dpi = 576 نقطة
const int kReceiptWidth = 576;

/// بند في الإيصال
class ReceiptLine {
  ReceiptLine({
    required this.name,
    required this.quantity,
    required this.unitPriceText,
    required this.totalText,
  });

  final String name;
  final int quantity;
  final String unitPriceText;
  final String totalText;
}

/// كل البيانات اللازمة لرسم إيصال البيع
class ReceiptContent {
  ReceiptContent({
    this.logo,
    required this.pharmacyName,
    this.address = '',
    this.phone = '',
    this.commercialRegister = '',
    required this.invoiceBarcode,
    required this.invoiceTitle,
    required this.dateText,
    required this.cashierName,
    this.prescriptionNumber,
    required this.lines,
    required this.subtotalText,
    this.discountText,
    required this.totalText,
    this.footerNote,
  });

  final ui.Image? logo;
  final String pharmacyName;
  final String address;
  final String phone;
  final String commercialRegister;
  final String invoiceBarcode;
  final String invoiceTitle;
  final String dateText;
  final String cashierName;
  final String? prescriptionNumber;
  final List<ReceiptLine> lines;
  final String subtotalText;
  final String? discountText;
  final String totalText;
  final String? footerNote;
}

/// يرسم الإيصال كصورة أحادية جاهزة لترميز ESC/POS.
abstract final class ReceiptRenderer {
  static const double _pad = 16;
  static const String _font = 'IBMPlexSansArabic';

  static Future<MonoBitmap> render(ReceiptContent c) async {
    final blocks = _buildBlocks(c);
    const w = kReceiptWidth;

    // تمرير أول: قياس الارتفاع الكلي
    var totalHeight = _pad;
    for (final b in blocks) {
      totalHeight += b.measure(w - _pad * 2);
    }
    totalHeight += _pad;
    final height = totalHeight.ceil();

    // تمرير ثانٍ: الرسم
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w.toDouble(), height.toDouble()),
      Paint()..color = Colors.white,
    );

    var y = _pad;
    for (final b in blocks) {
      y = b.paint(canvas, y, w.toDouble());
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(w, height);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    picture.dispose();
    image.dispose();

    return MonoBitmap.fromRgba(
      byteData!.buffer.asUint8List(),
      w,
      height,
      threshold: 160,
    );
  }

  static List<_Block> _buildBlocks(ReceiptContent c) {
    final blocks = <_Block>[];

    if (c.logo != null) blocks.add(_ImageBlock(c.logo!, maxHeight: 120));
    blocks.add(
      _TextBlock(
        c.pharmacyName,
        size: 30,
        weight: FontWeight.w700,
        align: TextAlign.center,
      ),
    );
    if (c.address.isNotEmpty) {
      blocks.add(_TextBlock(c.address, size: 20, align: TextAlign.center));
    }
    if (c.phone.isNotEmpty) {
      blocks.add(
        _TextBlock('هاتف: ${c.phone}', size: 20, align: TextAlign.center),
      );
    }
    blocks.add(_GapBlock(6));
    blocks.add(_DashBlock());
    blocks.add(
      _TextBlock(
        c.invoiceTitle,
        size: 22,
        weight: FontWeight.w600,
        align: TextAlign.center,
      ),
    );
    blocks.add(_TextBlock(c.dateText, size: 18, align: TextAlign.center));
    blocks.add(
      _TextBlock(
        'الكاشير: ${c.cashierName}',
        size: 18,
        align: TextAlign.center,
      ),
    );
    if (c.prescriptionNumber != null) {
      blocks.add(
        _TextBlock(
          'رقم الروشتة: ${c.prescriptionNumber}',
          size: 20,
          weight: FontWeight.w600,
          align: TextAlign.center,
        ),
      );
    }
    blocks.add(_DashBlock());

    for (final line in c.lines) {
      blocks.add(_LineItemBlock(line));
    }

    blocks.add(_DashBlock());
    blocks.add(_TotalRowBlock('الإجمالي الفرعي', c.subtotalText, size: 20));
    if (c.discountText != null) {
      blocks.add(_TotalRowBlock('الخصم', c.discountText!, size: 20));
    }
    blocks.add(
      _TotalRowBlock(
        'الإجمالي',
        c.totalText,
        size: 28,
        weight: FontWeight.w700,
      ),
    );
    blocks.add(_GapBlock(8));
    blocks.add(_BarcodeBlock(c.invoiceBarcode));
    if (c.commercialRegister.isNotEmpty) {
      blocks.add(
        _TextBlock(
          'سجل تجاري: ${c.commercialRegister}',
          size: 16,
          align: TextAlign.center,
        ),
      );
    }
    if (c.footerNote != null) {
      blocks.add(_GapBlock(6));
      blocks.add(_TextBlock(c.footerNote!, size: 18, align: TextAlign.center));
    }
    return blocks;
  }

  static TextPainter _painter(
    String text, {
    required double size,
    FontWeight weight = FontWeight.w400,
    TextAlign align = TextAlign.right,
  }) {
    return TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: Colors.black,
          fontSize: size,
          fontWeight: weight,
          fontFamily: _font,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: align,
    );
  }
}

// ---------------------------------------------------------------------------
// كتل الرسم
// ---------------------------------------------------------------------------

abstract class _Block {
  double measure(double width);
  double paint(Canvas canvas, double y, double fullWidth);
}

class _GapBlock extends _Block {
  _GapBlock(this.h);
  final double h;
  @override
  double measure(double width) => h;
  @override
  double paint(Canvas canvas, double y, double fullWidth) => y + h;
}

class _TextBlock extends _Block {
  _TextBlock(
    this.text, {
    required this.size,
    this.weight = FontWeight.w400,
    this.align = TextAlign.right,
  });

  final String text;
  final double size;
  final FontWeight weight;
  final TextAlign align;

  @override
  double measure(double width) {
    final tp = ReceiptRenderer._painter(
      text,
      size: size,
      weight: weight,
      align: align,
    )..layout(maxWidth: width);
    return tp.height + 4;
  }

  @override
  double paint(Canvas canvas, double y, double fullWidth) {
    final width = fullWidth - ReceiptRenderer._pad * 2;
    final tp = ReceiptRenderer._painter(
      text,
      size: size,
      weight: weight,
      align: align,
    )..layout(maxWidth: width);
    tp.paint(canvas, Offset(ReceiptRenderer._pad, y));
    return y + tp.height + 4;
  }
}

class _DashBlock extends _Block {
  @override
  double measure(double width) => 18;

  @override
  double paint(Canvas canvas, double y, double fullWidth) {
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 1.5;
    const dash = 8.0;
    var x = ReceiptRenderer._pad;
    final end = fullWidth - ReceiptRenderer._pad;
    while (x < end) {
      canvas.drawLine(Offset(x, y + 8), Offset(x + dash, y + 8), paint);
      x += dash * 2;
    }
    return y + 18;
  }
}

/// بند: الاسم (يمين) + الكمية×السعر و الإجمالي (يسار)
class _LineItemBlock extends _Block {
  _LineItemBlock(this.line);
  final ReceiptLine line;

  @override
  double measure(double width) {
    final tp = ReceiptRenderer._painter(line.name, size: 20)
      ..layout(maxWidth: width);
    return tp.height + 22 + 6;
  }

  @override
  double paint(Canvas canvas, double y, double fullWidth) {
    final width = fullWidth - ReceiptRenderer._pad * 2;
    final nameTp = ReceiptRenderer._painter(
      line.name,
      size: 20,
      weight: FontWeight.w600,
      align: TextAlign.right,
    )..layout(maxWidth: width);
    nameTp.paint(canvas, Offset(ReceiptRenderer._pad, y));
    final ny = y + nameTp.height + 2;

    // سطر التفاصيل: الكمية × سعر الوحدة (يمين) ... الإجمالي (يسار)
    final detail = ReceiptRenderer._painter(
      '${line.quantity} × ${line.unitPriceText}',
      size: 18,
    )..layout(maxWidth: width);
    detail.paint(
      canvas,
      Offset(fullWidth - ReceiptRenderer._pad - detail.width, ny),
    );

    final total = ReceiptRenderer._painter(
      line.totalText,
      size: 18,
      weight: FontWeight.w600,
      align: TextAlign.left,
    )..layout(maxWidth: width);
    total.paint(canvas, Offset(ReceiptRenderer._pad, ny));

    return ny + detail.height + 6;
  }
}

class _TotalRowBlock extends _Block {
  _TotalRowBlock(
    this.label,
    this.value, {
    required this.size,
    this.weight = FontWeight.w400,
  });

  final String label;
  final String value;
  final double size;
  final FontWeight weight;

  @override
  double measure(double width) {
    final tp = ReceiptRenderer._painter(label, size: size, weight: weight)
      ..layout(maxWidth: width);
    return tp.height + 6;
  }

  @override
  double paint(Canvas canvas, double y, double fullWidth) {
    final width = fullWidth - ReceiptRenderer._pad * 2;
    final labelTp = ReceiptRenderer._painter(label, size: size, weight: weight)
      ..layout(maxWidth: width);
    labelTp.paint(
      canvas,
      Offset(fullWidth - ReceiptRenderer._pad - labelTp.width, y),
    );

    final valueTp = ReceiptRenderer._painter(
      value,
      size: size,
      weight: weight,
      align: TextAlign.left,
    )..layout(maxWidth: width);
    valueTp.paint(canvas, Offset(ReceiptRenderer._pad, y));
    return y + labelTp.height + 6;
  }
}

class _ImageBlock extends _Block {
  _ImageBlock(this.image, {required this.maxHeight});
  final ui.Image image;
  final double maxHeight;

  double get _scale {
    const maxW = kReceiptWidth - ReceiptRenderer._pad * 2;
    final byW = maxW / image.width;
    final byH = maxHeight / image.height;
    return byW < byH ? byW : byH;
  }

  @override
  double measure(double width) => image.height * _scale + 8;

  @override
  double paint(Canvas canvas, double y, double fullWidth) {
    final scale = _scale;
    final dw = image.width * scale;
    final dh = image.height * scale;
    final dx = (fullWidth - dw) / 2;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(dx, y, dw, dh),
      Paint()..filterQuality = FilterQuality.high,
    );
    return y + dh + 8;
  }
}

class _BarcodeBlock extends _Block {
  _BarcodeBlock(this.data);
  final String data;
  static const double _height = 70;

  @override
  double measure(double width) => _height + 24;

  @override
  double paint(Canvas canvas, double y, double fullWidth) {
    final bc = Barcode.code128();
    final width = fullWidth - ReceiptRenderer._pad * 2;
    final paint = Paint()..color = Colors.black;
    for (final elem in bc.make(
      data,
      width: width,
      height: _height,
      drawText: false,
    )) {
      if (elem is BarcodeBar && elem.black) {
        canvas.drawRect(
          Rect.fromLTWH(
            ReceiptRenderer._pad + elem.left,
            y,
            elem.width,
            elem.height,
          ),
          paint,
        );
      }
    }
    // رقم الباركود أسفله
    final tp = ReceiptRenderer._painter(data, size: 16, align: TextAlign.center)
      ..layout(maxWidth: width);
    tp.paint(canvas, Offset((fullWidth - tp.width) / 2, y + _height + 2));
    return y + _height + 24;
  }
}

/// تحميل شعار من بايتات ملف صورة
Future<ui.Image?> decodeLogo(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    return frame.image;
  } catch (_) {
    return null;
  }
}
