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

/// Full screen: just the code, huge, on paper, with what the person at the
/// counter needs to see. Tap anywhere to close.
void openFullCode(BuildContext context, Store store, CardItem c) {
  HapticFeedback.mediumImpact();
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

class _FullCodeState extends State<_FullCode> {
  @override
  void initState() {
    super.initState();
    setCounterScreen(bright: true, awake: true);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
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
                Container(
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
                          height: square ? size.width - 84 : 150,
                          quiet: store.number('quiet').toDouble(),
                          hideNumber: false,
                          ink: ink,
                          paper: paper,
                        ),
                ),
                const SizedBox(height: 22),
                if (seats.isNotEmpty)
                  Text(seats.join('  ·  '),
                      textAlign: TextAlign.center,
                      style: ui(34, weight: FontWeight.w800, color: Colors.white, spacing: -1)),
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
