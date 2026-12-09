import 'dart:ui' as dui;

import 'package:flutter/material.dart';

/// Colours used everywhere. OLED black ground, one accent the user picks.
class Pal {
  static const bg = Color(0xFF000000);
  static const surface = Color(0xFF141218);
  static const surface2 = Color(0xFF1A1820);
  static const line = Color(0xFF2A2733);
  static const ink = Color(0xFFECE8DF);
  static const muted = Color(0xFF9C988F);
  static const faint = Color(0xFF6F6B66);
  static const warn = Color(0xFFFF8A8F);
}

/// Readable text. Inter Tight is a variable font, so the weight is sent as
/// a font variation as well as a normal weight.
TextStyle ui(double size,
    {FontWeight weight = FontWeight.w500,
    Color color = Pal.ink,
    double? height,
    double? spacing}) {
  return TextStyle(
    fontFamily: 'InterTight',
    fontSize: size,
    fontWeight: weight,
    fontVariations: <dui.FontVariation>[
      dui.FontVariation('wght', weight.value.toDouble())
    ],
    color: color,
    height: height,
    letterSpacing: spacing,
  );
}

/// Pixel font. Only for the card itself: IDs, numbers, the wordmark.
TextStyle pixel(double size, {Color color = Colors.white, double? spacing}) {
  return TextStyle(
      fontFamily: 'Silkscreen',
      fontSize: size,
      color: color,
      letterSpacing: spacing);
}

ThemeData buildTheme(Color accent) {
  final scheme = ColorScheme.dark(
    primary: accent,
    onPrimary: onColor(accent),
    secondary: accent,
    onSecondary: onColor(accent),
    surface: Pal.bg,
    onSurface: Pal.ink,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: Pal.bg,
    fontFamily: 'InterTight',
    appBarTheme: AppBarTheme(
      backgroundColor: Pal.bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: Pal.ink,
      elevation: 0,
      titleTextStyle: ui(17, weight: FontWeight.w800, color: Colors.white),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: const Color(0xFF0E0D11),
      indicatorColor: Pal.ink,
      surfaceTintColor: Colors.transparent,
      height: 72,
      labelTextStyle: WidgetStateProperty.resolveWith((states) => ui(12,
          weight: states.contains(WidgetState.selected)
              ? FontWeight.w800
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? Colors.white
              : Pal.muted)),
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? Colors.black
              : Pal.muted)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Pal.surface,
      hintStyle: ui(16, color: Pal.faint),
      labelStyle: ui(14, color: Pal.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Pal.line)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Pal.line)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Pal.ink, width: 1.5)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Pal.surface2,
      contentTextStyle: ui(15),
      behavior: SnackBarBehavior.floating,
    ),
    dialogTheme: const DialogThemeData(backgroundColor: Pal.surface),
    bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Pal.surface, surfaceTintColor: Colors.transparent),
  );
}

// ---------- colour helpers ----------

Color fromHsl(double h, double s, double l) => HSLColor.fromAHSL(
        1, ((h % 360) + 360) % 360, s.clamp(0.0, 1.0), l.clamp(0.0, 1.0))
    .toColor();

String hexOf(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

Color? parseHex(String s) {
  final m = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(s.trim());
  if (m == null) return null;
  return Color(0xFF000000 | int.parse(m.group(1)!, radix: 16));
}

/// The automatic second colour of a card: a little further round the wheel
/// and a touch lighter.
Color partnerOf(Color c) {
  final h = HSLColor.fromColor(c);
  return h
      .withHue((h.hue + 38) % 360)
      .withSaturation((h.saturation + 0.05).clamp(0.0, 1.0))
      .withLightness((h.lightness + 0.08).clamp(0.0, 0.8))
      .toColor();
}

Color onColor(Color c) =>
    c.computeLuminance() > 0.18 ? Colors.black : Colors.white;

Color alpha(Color c, double a) => c.withAlpha((a * 255).round().clamp(0, 255));

/// The 'alive' gradient used on card headers and the onboarding bloom.
Gradient cardGradient(Color a, Color b, {double t = 0}) {
  final dx = 0.25 * (t - 0.5);
  return RadialGradient(
    center: Alignment(-0.7 + dx, -0.8 + dx),
    radius: 1.4,
    colors: [a, Color.lerp(a, b, 0.6)!, alpha(b, 0.7)],
    stops: const [0, 0.55, 1],
  );
}
