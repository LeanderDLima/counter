import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'card_view.dart';
import 'faces.dart';
import 'seats.dart';
import 'store.dart';
import 'summary.dart';
import 'theme.dart';
import 'types.dart';
import 'widgets.dart';
import 'platform.dart';
import 'perf.dart';

/// Full screen: just the code, huge, on paper, with what the person at the
/// counter needs to see. Tap anywhere to close.
void openFullCode(BuildContext context, Store store, CardItem c) {
  buzz('click');
  Navigator.of(context).push(PageRouteBuilder<void>(
    opaque: true,
    transitionDuration: const Duration(milliseconds: 380),
    reverseTransitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (_, a, b) => _FullCode(store: store, c: c),
    transitionsBuilder: (_, a, b, child) {
      final t = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: t,
        child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(t), child: child),
      );
    },
  ));
}

class _FullCode extends StatefulWidget {
  const _FullCode({required this.store, required this.c});
  final Store store;
  final CardItem c;

  @override
  State<_FullCode> createState() => _FullCodeState();
}

class _FullCodeState extends State<_FullCode> with TickerProviderStateMixin {
  // the background drifts slowly, like lyrics in a music app; it rests in
  // battery saver and when Animations are off
  late final AnimationController _drift =
      AnimationController(vsync: this, duration: const Duration(seconds: 16));
  // and swells once, behind the code, as it opens
  late final AnimationController _swell =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    if (widget.store.flag('motion') && !Perf.saver.value) _swell.forward();
    Perf.calmChanges.addListener(_sync);
    _sync();
    setCounterScreen(bright: true, awake: true);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  // drift only while someone's looking: it rests after 10 s without a touch,
  // in battery saver, and with Animations off
  void _sync() {
    if (!mounted) return;
    final run = widget.store.flag('motion') && !Perf.calm;
    if (run && !_drift.isAnimating) _drift.repeat();
    if (!run && _drift.isAnimating) _drift.stop();
  }

  @override
  void dispose() {
    Perf.calmChanges.removeListener(_sync);
    _drift.dispose();
    _swell.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    setCounterScreen(bright: widget.store.flag('brightness'), awake: widget.store.flag('awake'));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final store = widget.store;
    final square = isSquare(c.format);
    final w = c.date('when');
    final seats = c.type == 'ticket' ? seatListOf(c) : const <String>[];
    final paper = codePaperOf(c);
    final ink = codeInkOf(c);
    final size = MediaQuery.of(context).size;
    return GestureDetector(
      onTap: () => Navigator.of(context).pop(),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.2),
                  radius: 1.1,
                  colors: [alpha(c.main, 0.55), alpha(c.second, 0.15), Colors.black],
                ),
              ),
            ),
          ),
          // soft blobs of the card's colours drifting behind everything
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: Listenable.merge([_drift, _swell]),
                  builder: (context, _) => CustomPaint(
                    painter: _Drift(
                      t: _drift.value,
                      swell: math.sin(_swell.value * math.pi),
                      a: c.main,
                      b: c.second,
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Text('COUNTER', style: pixel(14, color: Colors.white)),
                  const Spacer(),
                  Tag(c.type == 'ticket' ? ticketKindOf(c).label : typeOf(c.type).label,
                      color: alpha(Colors.white, 0.12), fg: Colors.white),
                ]),
                const Spacer(),
                Text(c.name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: nameStyle(c, 34, Colors.white)),
                const SizedBox(height: 6),
                Text(summaryOf(c),
                    textAlign: TextAlign.center, style: pixel(9, color: alpha(Colors.white, 0.7))),
                const SizedBox(height: 22),
                // shrinks to fit, so seats and times below are never pushed off
                Flexible(
                  flex: 10,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SizedBox(
                      width: size.width - 44,
                      child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: paper,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [BoxShadow(color: alpha(c.main, 0.5), blurRadius: 60)],
                  ),
                  child: c.code.isEmpty
                      ? SizedBox(
                          height: 120,
                          child: Center(
                              child: Text('NO CODE ON THIS CARD',
                                  style: pixel(10, color: Colors.black))),
                        )
                      : BarcodeView(
                          code: c.code,
                          format: c.format,
                          // a QR is drawn at 1.9x this, so this keeps it inside the paper
                          height: square ? (size.width - 124) / 1.9 : 150,
                          quiet: store.number('quiet').toDouble(),
                          hideNumber: false,
                          numberSize: 20,
                          ink: ink,
                          paper: paper,
                          onNumberTap: () => showCashierNumber(context, c.code, ink, paper),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (c.code.isNotEmpty)
                  Text('SCANNER NOT WORKING? TAP THE NUMBER', textAlign: TextAlign.center,
                      style: pixel(7, color: alpha(Colors.white, 0.55))),
                const SizedBox(height: 12),
                if (seats.isNotEmpty)
                  // every seat on one line, made smaller if there are a lot
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(seats.join('  ·  '),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        style: ui(34, weight: FontWeight.w800, color: Colors.white, spacing: -1)),
                  ),
                if (w != null)
                  Text(
                      [
                        dateTimeLabel(w),
                        if (c.s('screen').isNotEmpty) c.s('screen'),
                        if (c.s('gate').isNotEmpty) 'Gate ${c.s('gate')}',
                      ].join('  ·  '),
                      textAlign: TextAlign.center,
                      style: ui(16, weight: FontWeight.w600, color: alpha(Colors.white, 0.75))),
                if (c.s('venue').isNotEmpty)
                  Text(c.s('venue'),
                      textAlign: TextAlign.center,
                      style: ui(15, color: alpha(Colors.white, 0.55))),
                const Spacer(),
                Text('TAP ANYWHERE TO CLOSE · BRIGHTNESS MAX',
                    textAlign: TextAlign.center, style: pixel(7, color: alpha(Colors.white, 0.4))),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}


/// The number alone, as big as it goes, for the cashier to type in when the
/// scanner won't read the code. Tap anywhere to close.
void showCashierNumber(BuildContext context, String code, Color ink, Color paper) {
  buzz('click');
  final groups = groupedCode(code).split(' ');
  showGeneralDialog<void>(
    context: context,
    barrierColor: Colors.black,
    barrierDismissible: true,
    barrierLabel: 'Close',
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, a, b) => GestureDetector(
      onTap: () => Navigator.of(ctx).pop(),
      child: Material(
        color: paper,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('FOR THE CASHIER', textAlign: TextAlign.center, style: pixel(11, color: alpha(ink, 0.6))),
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      for (var i = 0; i < groups.length; i += 2)
                        Text(groups.sublist(i, (i + 2).clamp(0, groups.length)).join('  '),
                            style: mono(110, color: ink, height: 1.0, spacing: 4)),
                    ]),
                  ),
                ),
              ),
              Text('${code.replaceAll(' ', '').length} CHARACTERS · TAP TO CLOSE',
                  textAlign: TextAlign.center, style: pixel(8, color: alpha(ink, 0.45))),
            ]),
          ),
        ),
      ),
    ),
  );
}


/// Big soft blobs in the card's colours, each on its own slow loop, so the
/// background moves like a lava lamp behind the code. Radial gradients are
/// already blurry, so there's no real blur to pay for.
class _Drift extends CustomPainter {
  _Drift({required this.t, required this.swell, required this.a, required this.b});
  final double t, swell;
  final Color a, b;

  /// Neighbouring shades of the card's colour, like a music app pulls from
  /// album art: the hue nudged either way, a deep one and a light one.
  List<Color> _palette() {
    final h = HSLColor.fromColor(a);
    Color shift(double dh, double s, double l) => h
        .withHue((h.hue + dh) % 360)
        .withSaturation((h.saturation * s).clamp(0.25, 0.95))
        .withLightness(l.clamp(0.08, 0.72))
        .toColor();
    return [
      shift(0, 1.0, h.lightness),
      shift(-28, 0.95, h.lightness * 0.9),
      shift(32, 0.9, h.lightness * 1.05),
      shift(-55, 0.8, 0.22),
      shift(18, 0.6, 0.62),
      Color.lerp(b, a, 0.4)!,
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final r = math.max(w, h);
    final p = t * 2 * math.pi;
    final pal = _palette();
    // the whole screen takes the card's colour, deep at the bottom
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.lerp(pal[0], Colors.black, 0.45)!,
            Color.lerp(pal[3], Colors.black, 0.55)!,
            Color.lerp(pal[1], Colors.black, 0.75)!,
          ],
        ).createShader(Offset.zero & size),
    );
    // big soft blobs, each on its own slow loop
    final blobs = <(Offset, double, Color, double)>[
      (Offset(w * (0.25 + 0.3 * math.sin(p)), h * (0.22 + 0.16 * math.cos(p * 2))), 0.62, pal[0], 0.75),
      (Offset(w * (0.8 + 0.22 * math.cos(p + 1)), h * (0.42 + 0.22 * math.sin(p + 2))), 0.58, pal[1], 0.65),
      (Offset(w * (0.45 + 0.35 * math.sin(p * 2 + 3)), h * (0.78 + 0.12 * math.cos(p + 4))), 0.7, pal[3], 0.7),
      (Offset(w * (0.15 + 0.25 * math.cos(p * 3 + 5)), h * (0.6 + 0.18 * math.sin(p * 2 + 1))), 0.5, pal[2], 0.6),
      (Offset(w * (0.7 + 0.25 * math.sin(p * 2 + 2)), h * (0.12 + 0.1 * math.cos(p * 3))), 0.45, pal[4], 0.45),
      (Offset(w * (0.5 + 0.3 * math.cos(p + 2.5)), h * (0.5 + 0.25 * math.sin(p * 2 + 4))), 0.55, pal[5], 0.4),
    ];
    for (final (c, rad, col, op) in blobs) {
      final radius = r * rad;
      canvas.drawCircle(
        c,
        radius,
        Paint()
          ..shader = RadialGradient(colors: [col.withValues(alpha: op), col.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: c, radius: radius)),
      );
    }
    // the swell as the code opens, centred behind it
    if (swell > 0.001) {
      final c = Offset(w / 2, h * 0.45);
      canvas.drawCircle(
        c,
        r * 0.7,
        Paint()
          ..shader = RadialGradient(colors: [a.withValues(alpha: 0.5 * swell), a.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: c, radius: r * 0.7)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Drift old) => old.t != t || old.swell != swell || old.a != a || old.b != b;
}
