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
  HapticFeedback.mediumImpact();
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
