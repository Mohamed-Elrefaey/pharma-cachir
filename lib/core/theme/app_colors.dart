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
  // Was #64748B (2.8-3.7:1 on the surfaces); now >= 4.6:1.
  static const Color textMuted = Color(0xFF8A9BB0);
  static const Color onPrimary = Color(0xFF04281F);

  // حدود وفواصل
  static const Color border = Color(0xFF243349);
  static const Color borderStrong = Color(0xFF31445E);

  // دلالات الحالة
  static const Color success = primary;
  static const Color info = secondary;
  static const Color warning = Color(0xFFF5A524);
  static const Color danger = Color(0xFFF31260);

  /// Text-safe variants on the dark surfaces (>= 4.5:1, also on their tints).
  static const Color dangerText = Color(0xFFFF5C8A);
  static const Color secondaryText = Color(0xFF4DA3FF);

  /// Snackbar fills behind the light theme text (>= 4.5:1).
  static const Color primaryFill = Color(0xFF0B6E57);
  static const Color dangerFill = Color(0xFFD10F52);
  static const Color warningFill = Color(0xFF8A5A00);

  static Color textOn(Color c) =>
      c == danger ? dangerText : (c == secondary ? secondaryText : c);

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
