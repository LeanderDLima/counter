import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'platform.dart';
import 'sounds.dart';
import 'store.dart';
import 'theme.dart';

/// After a visit is counted: a small ink stamp pressed into the top corner,
/// a little crooked like a real one, then it fades. Tap it to undo the visit.
/// Every so often (10th, 25th, 50th, 100th…) the stamp is a special one.
void showVisitStamp(BuildContext context, CardItem c,
    {required VoidCallback onUndo, bool motion = true}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _current?.remove();
  final visit = c.uses;
  final milestone = _milestones.contains(visit);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Stamp(
      card: c,
      visit: visit,
      milestone: milestone,
      motion: motion,
      onUndo: onUndo,
      onDone: () {
        if (_current == entry) _current = null;
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _current = entry;
  overlay.insert(entry);
  if (milestone) {
    buzz('heavy');
    sfx('stamp');
  } else {
    buzz('click');
  }
}

OverlayEntry? _current;

const _milestones = {10, 25, 50, 100, 250, 500, 1000};

const _months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];

String _ordinal(int n) {
  final t = n % 100;
  if (t >= 11 && t <= 13) return '${n}TH';
  return switch (n % 10) { 1 => '${n}ST', 2 => '${n}ND', 3 => '${n}RD', _ => '${n}TH' };
}

class _Stamp extends StatefulWidget {
  const _Stamp({
    required this.card,
    required this.visit,
    required this.milestone,
    required this.motion,
    required this.onUndo,
    required this.onDone,
  });
  final CardItem card;
  final int visit;
  final bool milestone;
  final bool motion;
  final VoidCallback onUndo;
  final VoidCallback onDone;

  @override
  State<_Stamp> createState() => _StampState();
}

class _StampState extends State<_Stamp> with SingleTickerProviderStateMixin {
  // pressed down (0 → 1), held, then lifted away (1 → 0)
  late final AnimationController _a = AnimationController(
      vsync: this, duration: Duration(milliseconds: widget.motion ? 260 : 1));
  Timer? _hold;
  bool _undone = false;

  // a real stamp never lands quite straight: the tilt and offset change
  // from visit to visit, but stay the same for the same visit
  late final math.Random _r = math.Random(widget.visit * 7919 + widget.card.id.hashCode);
  late final double _turn = -0.16 + _r.nextDouble() * 0.12;
  late final double _dx = _r.nextDouble() * 10;

  @override
  void initState() {
    super.initState();
    _a.forward();
    _hold = Timer(Duration(seconds: widget.milestone ? 5 : 3), _lift);
  }

  Future<void> _lift() async {
    if (!mounted) return;
    await _a.animateBack(0, duration: Duration(milliseconds: widget.motion ? 420 : 1));
    widget.onDone();
  }

  void _tap() {
    if (_undone) return;
    _hold?.cancel();
    widget.onUndo();
    buzz('tick');
    setState(() => _undone = true);
    _hold = Timer(const Duration(milliseconds: 900), _lift);
  }

  @override
  void dispose() {
    _hold?.cancel();
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = readable(widget.card.main);
    final now = DateTime.now();
    final date = '${now.day} ${_months[now.month - 1]}';
    final line1 = _undone ? 'VOID' : (widget.milestone ? '${_ordinal(widget.visit)} VISIT' : date);
    final line2 = _undone ? 'NOT COUNTED' : (widget.milestone ? widget.card.name.toUpperCase() : 'VISIT ${widget.visit}');
    final top = MediaQuery.of(context).padding.top + 70;
    return Positioned(
      top: top,
      right: 22 + _dx,
      child: AnimatedBuilder(
        animation: _a,
        builder: (context, child) {
          final v = Curves.easeOutBack.transform(_a.value.clamp(0.0, 1.0));
          // pressed in: comes down from slightly bigger, and lands
          final scale = 1.35 - 0.35 * v;
          return Opacity(
            opacity: _a.value.clamp(0.0, 1.0),
            child: Transform.rotate(
              angle: _turn,
              child: Transform.scale(scale: scale, child: child),
            ),
          );
        },
        child: GestureDetector(
          onTap: _tap,
          child: Container(
            padding: EdgeInsets.all(widget.milestone ? 3 : 0),
            decoration: widget.milestone
                ? BoxDecoration(
                    border: Border.all(color: ink.withValues(alpha: 0.85), width: 1.5),
                    borderRadius: BorderRadius.circular(6))
                : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.45),
                border: Border.all(color: ink.withValues(alpha: 0.9), width: 2),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(line1, style: pixel(widget.milestone ? 12 : 11, color: ink, spacing: 1)),
                const SizedBox(height: 2),
                Text(line2, style: pixel(8, color: ink.withValues(alpha: 0.8), spacing: 1)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
