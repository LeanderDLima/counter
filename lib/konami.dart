import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'decor.dart';
import 'sounds.dart';
import 'store.dart';
import 'theme.dart';

// ---------------------------------------------------------------------------
// ↑ ↑ ↓ ↓ ← → ← → B A
// Type it in search (uuddlrlrba), or swipe it on the little avatar at the
// bottom of Settings and tap twice. You get a secret wax seal.
// ---------------------------------------------------------------------------

bool isKonami(String q) {
  final t = q.toLowerCase().replaceAll(RegExp(r'[\s,]'), '');
  return t == 'uuddlrlrba' || t == '↑↑↓↓←→←→ba' || t == 'upupdowndownleftrightleftrightba';
}

Future<void> playKonami(BuildContext context, Store store) async {
  final first = !store.flag('konami');
  await store.put('konami', true);
  for (var i = 0; i < 3; i++) {
    HapticFeedback.heavyImpact();
    await Future<void>.delayed(const Duration(milliseconds: 90));
  }
  sfx('stamp');
  if (!context.mounted) return;
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black,
    pageBuilder: (ctx, a, b) => GestureDetector(
      onTap: () => Navigator.of(ctx).pop(),
      child: Material(color: Colors.black, child: _Konami(first: first)),
    ),
  );
}

class _Konami extends StatefulWidget {
  const _Konami({required this.first});
  final bool first;

  @override
  State<_Konami> createState() => _KonamiState();
}

class _KonamiState extends State<_Konami> {
  bool _on = true;
  late final Timer _blink = Timer.periodic(const Duration(milliseconds: 420), (_) {
    if (mounted) setState(() => _on = !_on);
  });

  @override
  void dispose() {
    _blink.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('↑ ↑ ↓ ↓ ← → ← → B A', style: mono(30, color: Pal.muted)),
          const SizedBox(height: 28),
          Opacity(opacity: _on ? 1 : 0.15, child: Text('+30 LIVES', style: mono(72, color: Colors.white))),
          Text('(NOT REALLY)', style: mono(22, color: Pal.faint)),
          const SizedBox(height: 34),
          const WaxSeal(color: Color(0xFFE8B03C), emblem: 'pad', size: 96),
          const SizedBox(height: 18),
          Text(widget.first ? 'SECRET SEAL UNLOCKED' : 'YOU ALREADY HAVE IT', style: pixel(12, color: Colors.white)),
          const SizedBox(height: 6),
          Text('EDIT A CARD → LOOK → WAX SEAL', style: pixel(8, color: Pal.muted)),
          const SizedBox(height: 40),
          Text('TAP TO CONTINUE', style: pixel(8, color: Pal.faint)),
        ]),
      ),
    );
  }
}

/// Wraps a small thing (the Settings avatar) so you can swipe the code on it:
/// up, up, down, down, left, right, left, right, then tap, tap.
class KonamiPad extends StatefulWidget {
  const KonamiPad({super.key, required this.store, required this.child});
  final Store store;
  final Widget child;

  @override
  State<KonamiPad> createState() => _KonamiPadState();
}

class _KonamiPadState extends State<KonamiPad> {
  static const _code = ['u', 'u', 'd', 'd', 'l', 'r', 'l', 'r', 't', 't'];
  final List<String> _got = [];
  Offset _sum = Offset.zero;

  void _add(String k) {
    _got.add(k);
    if (_got.length > _code.length) _got.removeAt(0);
    HapticFeedback.selectionClick();
    if (_got.length == _code.length && List.generate(_code.length, (i) => _got[i] == _code[i]).every((x) => x)) {
      _got.clear();
      playKonami(context, widget.store);
    }
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _add('t'),
        onPanStart: (_) => _sum = Offset.zero,
        onPanUpdate: (d) => _sum += d.delta,
        onPanEnd: (_) {
          if (_sum.distance < 18) return;
          _add(_sum.dx.abs() > _sum.dy.abs() ? (_sum.dx > 0 ? 'r' : 'l') : (_sum.dy > 0 ? 'd' : 'u'));
        },
        child: Padding(padding: const EdgeInsets.all(24), child: widget.child),
      );
}
