import 'dart:ui' as dui;

import 'package:flutter/material.dart';

/// HUD palette. OLED black ground, cream ink, one accent the user picks.
class Pal {
  static const bg = Color(0xFF000000);
  static const panel = Color(0xFF0B0A0D);
  static const surface = Color(0xFF141218);
  static const surface2 = Color(0xFF1A1820);
  static const line = Color(0xFF2A2733);
  static const ink = Color(0xFFECE8DF);
  static const muted = Color(0xFF9C988F);
  static const faint = Color(0xFF6F6B66);
  static const warn = Color(0xFFFF8A8F);
  static const good = Color(0xFF6FF0A8);
}

/// The new UAE dirham sign (U+20C3) isn't in phone fonts yet, so COUNTER ships
/// its own: a smooth one for normal text and a pixel one for pixel text.
const dirham = '\u20C3';
const _dirhamSmooth = ['CounterDirham'];
const _dirhamPixel = ['CounterDirhamPixel'];
// thin, on VT323's own grid, for the terminal digits and receipts
const _dirhamVT = ['CounterDirhamVT'];

/// Text that leaves the app (notifications, widget, CSV, PDF, shares) says AED,
/// because the phone's own fonts can't draw the sign yet.
String plainMoney(String s) => s.replaceAll(dirham, 'AED');

/// The only corner sizes in the app. Real things (a card, a ticket, a seat map)
/// keep their own shape.
class Round {
  static const double tag = 4; // tiny labels and swatches
  static const double tile = 12; // chips, fields, icon tiles, things inside a box
  static const double box = 16; // buttons, rows, notices
  static const double panel = 22; // panels, dialogs, sheets
  static const double pill = 99; // fully round ends
}

/// Readable text (names, notes, sentences). Inter Tight, variable weight.
TextStyle ui(double size,
    {FontWeight weight = FontWeight.w500,
    Color color = Pal.ink,
    double? height,
    double? spacing}) {
  return TextStyle(
    fontFamily: 'InterTight',
    fontFamilyFallback: _dirhamSmooth,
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

/// Pixel caps for labels and tags (Silkscreen). Sizes in use: 8 fine print,
/// 9 and 10 labels, 12 titles, 14 the loud one. Smaller only on printed things.
TextStyle pixel(double size,
    {Color color = Pal.ink, double? spacing, double? height}) {
  return TextStyle(
      fontFamily: 'Silkscreen',
      fontFamilyFallback: _dirhamPixel,
      fontSize: size,
      color: color,
      letterSpacing: spacing,
      height: height);
}

/// Terminal digits for big numbers and the clock (VT323).
TextStyle mono(double size,
    {Color color = Pal.ink, double? spacing, double? height}) {
  return TextStyle(
      fontFamily: 'VT323',
      fontFamilyFallback: _dirhamVT,
      fontSize: size,
      color: color,
      letterSpacing: spacing,
      height: height ?? 1);
}

/// Your accent, nudged so it always reads on the black UI: too dark gets
/// lifted (same hue), too grey gets a touch more colour. Very light is fine.
Color readable(Color c) {
  var h = HSLColor.fromColor(c);
  if (h.saturation < 0.12 && h.lightness < 0.5) h = h.withLightness(0.72); // near-black grey: make it a light grey
  var guard = 0;
  while (h.toColor().computeLuminance() < 0.16 && guard++ < 20) {
    h = h.withLightness((h.lightness + 0.04).clamp(0.0, 0.8));
  }
  return h.toColor();
}

/// How every ordinary page arrives: it fades in and rises a little. Cards have
/// their own way in (cardZoom); nothing else does.
class CounterPages extends PageTransitionsBuilder {
  const CounterPages();

  @override
  Duration get transitionDuration => Duration(milliseconds: motionOn ? 360 : 0);

  @override
  Duration get reverseTransitionDuration => Duration(milliseconds: motionOn ? 260 : 0);

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (_, child) {
        final v = motionOn ? Curves.easeOutCubic.transform(animation.value) : 1.0;
        return Opacity(
          opacity: v,
          child: Transform.translate(offset: Offset(0, 40 * (1 - v)), child: child),
        );
      },
    );
  }
}

ThemeData buildTheme(Color accent) {
  // buttons you read are written like words; pixel caps are for labels
  final word = ui(15, weight: FontWeight.w700);
  final scheme = ColorScheme.dark(
    primary: accent,
    onPrimary: onColor(accent),
    secondary: accent,
    onSecondary: onColor(accent),
    surface: Pal.panel,
    onSurface: Pal.ink,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: Pal.bg,
    fontFamily: 'InterTight',
    fontFamilyFallback: _dirhamSmooth,
    pageTransitionsTheme: PageTransitionsTheme(
        builders: {for (final p in TargetPlatform.values) p: const CounterPages()}),
    actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (_) => const Icon(Icons.arrow_back_ios_new_rounded, size: 18)),
    textButtonTheme: TextButtonThemeData(
        // quiet, so Cancel never looks like Delete; the accent is for the main button
        style: TextButton.styleFrom(textStyle: word, foregroundColor: Pal.ink)),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
            textStyle: word,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Round.box)))),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            textStyle: word,
            side: const BorderSide(color: Pal.line),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Round.box)))),
    chipTheme: ChipThemeData(
        side: const BorderSide(color: Pal.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Round.tile))),
    appBarTheme: AppBarTheme(
      backgroundColor: Pal.bg,
      surfaceTintColor: Colors.transparent,
      foregroundColor: Pal.ink,
      elevation: 0,
      titleTextStyle: pixel(12, color: Pal.ink),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Pal.panel,
      hintStyle: ui(16, color: Pal.faint),
      labelStyle: pixel(12, color: Pal.muted),
      floatingLabelStyle: pixel(12, color: accent),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Round.tile),
          borderSide: const BorderSide(color: Pal.line)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Round.tile),
          borderSide: const BorderSide(color: Pal.line)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Round.tile),
          borderSide: BorderSide(color: accent, width: 1.5)),
    ),
    // the clock you pick times on, in COUNTER's own type
    timePickerTheme: TimePickerThemeData(
      backgroundColor: Pal.panel,
      dialBackgroundColor: Colors.black,
      dialHandColor: accent,
      hourMinuteTextStyle: mono(64, color: Pal.ink, height: 1),
      dayPeriodTextStyle: pixel(10),
      dialTextStyle: pixel(12),
      helpTextStyle: pixel(10, color: Pal.muted),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Round.panel)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Pal.surface2,
      // every message speaks in the terminal voice, whoever shows it
      contentTextStyle: mono(21, color: Pal.ink, height: 1.05),
      actionTextColor: accent,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Round.box)),
    ),
    dialogTheme: const DialogThemeData(
        backgroundColor: Pal.panel,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(Round.panel)),
            side: BorderSide(color: Pal.line))),
    bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Pal.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(Round.panel)))),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? onColor(accent) : Pal.muted),
      trackColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? accent : Pal.surface2),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) =>
          s.contains(WidgetState.selected) ? accent : Pal.line),
    ),
  );
}

// ---------- colour helpers ----------

String hexOf(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

Color? parseHex(String s) {
  final m = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(s.trim());
  if (m == null) return null;
  return Color(0xFF000000 | int.parse(m.group(1)!, radix: 16));
}

/// Automatic second colour: further round the wheel and a touch lighter.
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

Color alpha(Color c, double a) =>
    c.withAlpha((a * 255).round().clamp(0, 255));

/// Cashew-style 'alive' gradient. t (0..1) slowly moves the light around.
Gradient cardGradient(Color a, Color b, {double t = 0.5}) {
  final dx = 0.6 * (t - 0.5);
  return RadialGradient(
    center: Alignment(-0.75 + dx, -0.85 + dx * 0.7),
    radius: 1.5,
    colors: [a, Color.lerp(a, b, 0.65)!, alpha(b, 0.8)],
    stops: const [0, 0.55, 1],
  );
}

// ---------- formatting ----------

const monthsShort = [
  'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN',
  'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'
];
const daysShort = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];

String two(int n) => n.toString().padLeft(2, '0');

String dateLabel(DateTime d) =>
    '${d.day} ${monthsShort[d.month - 1]} ${d.year}';

/// Set from settings: 24-hour clock or AM/PM.
bool clock24 = true;

/// Set from settings: the currency label shown next to money.
String currencyLabel = 'AED';

/// Set from settings: the number under a barcode big (for cashiers) or small.
bool bigCodeNumber = true;

String clockLabel(DateTime d) {
  if (clock24) return '${two(d.hour)}:${two(d.minute)}';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${two(d.minute)} ${d.hour < 12 ? 'AM' : 'PM'}';
}

String dateTimeLabel(DateTime d) =>
    '${daysShort[d.weekday - 1]} ${d.day} ${monthsShort[d.month - 1]} · ${clockLabel(d)}';

/// Points can have decimals (Nesto gives 45.85). Whole numbers stay whole.
String fmtNum(num n) {
  final r = (n * 100).round() / 100;
  if (r == r.roundToDouble()) return groupDigits(r);
  final whole = groupDigits(r.truncate());
  final frac = (r.abs() - r.abs().truncate()).toStringAsFixed(2).substring(1);
  return '${r < 0 && r.truncate() == 0 ? '-' : ''}$whole$frac';
}

/// A rate like 0.1867 or 20, short and readable.
String fmtRate(num n) {
  if (n == n.roundToDouble()) return groupDigits(n);
  if (n >= 10) return n.toStringAsFixed(1);
  if (n >= 1) return n.toStringAsFixed(2);
  return n.toStringAsFixed(n >= 0.1 ? 2 : 3);
}

String groupDigits(num n) {
  final neg = n < 0;
  final s = n.abs().round().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return neg ? '-$b' : b.toString();
}

String aed(num v) => '$currencyLabel ${v.toStringAsFixed(2)}';

/// Days from today until d (negative if past), by calendar day.
int daysUntil(DateTime d) {
  final now = DateTime.now();
  final a = DateTime(now.year, now.month, now.day);
  final b = DateTime(d.year, d.month, d.day);
  return b.difference(a).inDays;
}

String inDays(int n) {
  if (n == 0) return 'TODAY';
  if (n == 1) return 'TOMORROW';
  if (n < 0) return '${-n}D AGO';
  return 'IN ${n}D';
}

String countdown(Duration d) {
  if (d.isNegative) return '00:00:00';
  final h = d.inHours;
  return '${two(h)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
}


/// Animations on or off (Settings), set when settings load.
bool motionOn = true;

/// Haptics on or off (Settings), set when settings load.
bool hapticsOn = true;

/// Settings > Power user > Cards > Logo on the card, set when settings load.
bool faceLogoOn = true;
