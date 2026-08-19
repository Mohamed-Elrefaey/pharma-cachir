import 'package:flutter/material.dart';

/// الهوية البصرية الرسمية للنظام — لوحة داكنة فاخرة.
abstract final class AppColors {
  // الألوان الأساسية من دليل الهوية
  static const Color primary = Color(0xFF00C896);
  static const Color secondary = Color(0xFF0A84FF);
  static const Color tertiary = Color(0xFF1A2635);
  static const Color neutral = Color(0xFF0F1923);

  // تدرجات مشتقة للأسطح (من الأعمق للأفتح)
  static const Color bg = neutral;
  static const Color surface = tertiary;
  static const Color surfaceRaised = Color(0xFF223146);
  static const Color surfaceHover = Color(0xFF2A3B52);

  // نصوص
  static const Color textPrimary = Color(0xFFEDF2F7);
  static const Color textSecondary = Color(0xFF9FB0C3);
  static const Color textMuted = Color(0xFF64748B);
  static const Color onPrimary = Color(0xFF04281F);

  // حدود وفواصل
  static const Color border = Color(0xFF243349);
  static const Color borderStrong = Color(0xFF31445E);

  // دلالات الحالة
  static const Color success = primary;
  static const Color info = secondary;
  static const Color warning = Color(0xFFF5A524);
  static const Color danger = Color(0xFFF31260);

  // تدرج لوني فاخر للعناصر البارزة (أزرار رئيسية، بطاقات إحصائية)
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [Color(0xFF00C896), Color(0xFF00E5A8)],
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
  );

  static const LinearGradient heroGradient = LinearGradient(
    colors: [Color(0xFF0A84FF), Color(0xFF00C896)],
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
  );

  /// توهج خفيف يعطي إحساس العمق حول العناصر النشطة
  static List<BoxShadow> glow(Color color, {double opacity = .35}) => [
        BoxShadow(
          color: color.withValues(alpha: opacity),
          blurRadius: 24,
          spreadRadius: -4,
        ),
      ];

  static const List<BoxShadow> cardShadow = [
    BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 8)),
  ];
}
