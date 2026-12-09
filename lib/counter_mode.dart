import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'add_card.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

/// Talks to MainActivity: full brightness and screen kept awake while a
/// barcode is on screen, back to normal when you leave.
const _screen = MethodChannel('counter/screen');

Future<void> setCounterScreen(bool on) async {
  try {
    await _screen.invokeMethod<void>('counterMode', on);
  } catch (_) {}
}

class CounterMode extends StatefulWidget {
  const CounterMode({super.key, required this.store, required this.card});
  final Store store;
  final CardItem card;

  @override
  State<CounterMode> createState() => _CounterModeState();
}

class _CounterModeState extends State<CounterMode>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flip = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 650));
  bool _big = false;

  @override
  void initState() {
    super.initState();
    setCounterScreen(true);
  }

  @override
  void dispose() {
    setCounterScreen(false);
    _flip.dispose();
    super.dispose();
  }

  void _toggleFlip() {
    HapticFeedback.selectionClick();
    if (_flip.value < 0.5) {
      _flip.forward();
    } else {
      _flip.reverse();
    }
  }

  String _ago(int? ms) {
    if (ms == null) return 'never';
    final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms));
    if (d.inMinutes < 1) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes} min ago';
    if (d.inDays < 1) return '${d.inHours} h ago';
    if (d.inDays == 1) return 'yesterday';
    return '${d.inDays} days ago';
  }

  String _date(int ms) {
    const m = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final found =
            widget.store.cards.where((c) => c.id == widget.card.id).toList();
        if (found.isEmpty) {
          return const Scaffold(body: SizedBox.shrink());
        }
        final card = found.first;
        final a = card.main, b = card.second;
        return Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            leading: IconButton(
              tooltip: 'Back to cards',
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
              onPressed: () => Navigator.of(context).pop(),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(
                  child: Text('Brightness at max',
                      style: ui(13, color: Pal.muted)),
                ),
              ),
            ],
          ),
          extendBodyBehindAppBar: true,
          body: Stack(children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 520,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-0.6, -0.9),
                    radius: 1.2,
                    colors: [alpha(a, 0.45), alpha(b, 0.15), Colors.black],
                    stops: const [0, 0.5, 1],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 64, 20, 32),
                children: [
                  GestureDetector(
                    onTap: _toggleFlip,
                    child: AnimatedBuilder(
                      animation: _flip,
                      builder: (context, _) {
                        final v = Curves.easeInOutBack
                            .transform(_flip.value)
                            .clamp(0.0, 1.0)
                            .toDouble();
                        final back = v >= 0.5;
                        return Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, 0.0012)
                            ..rotateY(math.pi * v),
                          child: back
                              ? Transform(
                                  alignment: Alignment.center,
                                  transform: Matrix4.identity()
                                    ..rotateY(math.pi),
                                  child: _back(card),
                                )
                              : _front(card),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('Tap the card to see the back',
                      textAlign: TextAlign.center,
                      style: ui(13, color: Pal.muted)),
                  const SizedBox(height: 18),
                  Row(children: [
                    _btn(_big ? 'Smaller' : 'Bigger',
                        () => setState(() => _big = !_big)),
                    const SizedBox(width: 8),
                    _btn('Copy', () {
                      Clipboard.setData(ClipboardData(text: card.code));
                      ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Number copied')));
                    }),
                    const SizedBox(width: 8),
                    _btn('Edit', () =>
                        openAddCard(context, widget.store, editing: card)),
                  ]),
                ],
              ),
            ),
          ]),
        );
      },
    );
  }

  Widget _btn(String label, VoidCallback onTap) => Expanded(
        child: SizedBox(
          height: 52,
          child: OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              backgroundColor: Pal.surface,
              foregroundColor: Pal.ink,
              side: const BorderSide(color: Pal.line),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
            child: Text(label, style: ui(14, weight: FontWeight.w600)),
          ),
        ),
      );

  Widget _front(CardItem card) {
    final a = card.main, b = card.second;
    final fg = onColor(a);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: alpha(a, 0.6)),
        boxShadow: [
          BoxShadow(
              color: alpha(a, 0.25), blurRadius: 60, offset: const Offset(0, 24))
        ],
      ),
      child: Column(children: [
        Container(
          height: 130,
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          decoration: BoxDecoration(gradient: cardGradient(a, b)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        (formatNames[card.format] ?? card.format)
                            .toUpperCase(),
                        style: pixel(10, color: fg)),
                    const Spacer(),
                    Text(card.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ui(40,
                            weight: FontWeight.w800,
                            color: fg,
                            height: 1,
                            spacing: -1.4)),
                  ],
                ),
              ),
              Align(
                alignment: Alignment.bottomRight,
                child: CardChip(name: card.name, a: b, b: a, size: 52),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(14),
          child: BarcodeView(
            code: card.code,
            format: card.format,
            height: _big ? 150 : 100,
            numberSize: _big ? 22 : 15,
          ),
        ),
      ]),
    );
  }

  Widget _back(CardItem card) {
    final a = card.main, b = card.second;
    Widget row(String k, String v) => Container(
          constraints: const BoxConstraints(minHeight: 44),
          decoration: BoxDecoration(
              border: Border(
                  bottom: BorderSide(color: alpha(Colors.white, 0.14)))),
          child: Row(children: [
            Expanded(
                child: Text(k, style: ui(14, color: alpha(Colors.white, 0.75)))),
            Flexible(
              child: Text(v,
                  textAlign: TextAlign.right,
                  style: ui(15, weight: FontWeight.w700, color: Colors.white)),
            ),
          ]),
        );
    return Container(
      constraints: BoxConstraints(minHeight: _big ? 430 : 360),
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [alpha(b, 0.9), alpha(a, 0.5), Pal.surface],
        ),
        border: Border.all(color: alpha(b, 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 40, color: const Color(0xFF0B0A0E)),
          const SizedBox(height: 18),
          Text(card.name,
              style: ui(30, weight: FontWeight.w800, color: Colors.white)),
          const SizedBox(height: 12),
          if (card.note.isNotEmpty) row('Note', card.note),
          row('Shown', '${card.uses} ${card.uses == 1 ? 'time' : 'times'}'),
          row('Last shown', _ago(card.lastUsed)),
          row('Added', _date(card.created)),
          row('Format', formatNames[card.format] ?? card.format),
          const SizedBox(height: 18),
          Text('TAP TO FLIP BACK',
              textAlign: TextAlign.center,
              style: pixel(10, color: alpha(Colors.white, 0.8))),
        ],
      ),
    );
  }
}
