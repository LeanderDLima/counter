import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'editions.dart';
import 'faces.dart';
import 'perf.dart';
import 'pixel.dart';
import 'platform.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

/// Your member card's own looks, kept in settings (so they travel in an
/// export): colour, finish, texture, shine, seal, stickers, a picture, how
/// your name and number are set, what the stats strip shows, and its back.
Map<String, dynamic> memberLookOf(Store s) {
  final v = s.settings['memberLook'];
  return v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
}

/// The member card as a card, so it can wear every finish and edition.
CardItem memberItem(Store s, [Map<String, dynamic>? look, String? pattern]) {
  final l = look ?? memberLookOf(s);
  final col = l['color'];
  return CardItem(
    id: 'me',
    type: 'member',
    name: s.memberName,
    code: '',
    format: 'qr',
    color: col is int ? col : s.tint.toARGB32(),
    data: {
      'pattern': pattern ?? s.pattern,
      'finish': l['finish'] ?? 'gradient',
      if (l['texture'] != null) 'texture': l['texture'],
      if (l['shine'] != null) 'shine': l['shine'],
      if (l['light'] != null) 'light': l['light'],
      if (l['thick'] != null) 'thick': l['thick'],
      // the one being tried in the editor, or the saved one
      'edition': l['edition'] ?? s.opt('memberEdition'),
      'seal': l['seal'] ?? 'none',
      if (l['stickers'] is List) 'stickers': l['stickers'],
      if (l['bg'] is String && (l['bg'] as String).isNotEmpty) 'bg': l['bg'],
    },
    created: 0,
  );
}

/// Which stats the strip on the card shows.
const memberStats = <String, String>{
  'cards': 'Cards',
  'shown': 'Times shown',
  'milestones': 'Milestones',
  'since': 'Member since',
};

List<String> memberStatsOf(Map<String, dynamic> l) {
  final v = l['stats'];
  return v is List ? v.map((e) => e.toString()).toList() : const ['cards', 'shown', 'milestones', 'since'];
}

// ---------------------------------------------------------------------------
// Milestones: no tiers and no ranks. Everyone's wallet is offline and their
// own; these just mark your own firsts, and nobody else ever sees them.
// ---------------------------------------------------------------------------

class Milestone {
  const Milestone(this.id, this.title, this.how, this.got);
  final String id;
  final String title;
  final String how;
  final bool got;
}

List<Milestone> milestonesOf(Store s) {
  final cards = s.all.length;
  final shows = s.all.fold<int>(0, (a, c) => a + c.uses);
  final kept = s.all.where((c) => c.type == 'ticket' && c.isPast).length;
  final rewards = s.all.fold<int>(0, (a, c) => a + c.n('redeemed').toInt());
  final since = s.memberSince == 0 ? DateTime.now() : DateTime.fromMillisecondsSinceEpoch(s.memberSince);
  final days = DateTime.now().difference(since).inDays;
  final types = s.all.map((c) => c.type).toSet().length;
  final styled = s.all.any((c) => c.s('edition', 'base') != 'base' || c.s('finish', 'gradient') != 'gradient');
  return [
    Milestone('first', 'First card', 'Add a card', cards >= 1),
    Milestone('ten', 'Full wallet', 'Keep 10 cards', cards >= 10),
    Milestone('shown25', 'Regular', 'Show cards 25 times', shows >= 25),
    Milestone('shown100', 'Hundred', 'Show cards 100 times', shows >= 100),
    Milestone('reward', 'On the house', 'Redeem a stamp card', rewards >= 1),
    Milestone('kept', 'Keepsake', 'Keep a ticket in your scrapbook', kept >= 1),
    Milestone('mix', 'Mixed bag', 'Have four kinds of card', types >= 4),
    Milestone('style', 'Dressed up', 'Give a card a finish or an edition', styled),
    Milestone('year', 'One year', 'A year with COUNTER', days >= 365),
  ];
}

const _star = [
  '...#...',
  '..###..',
  '#######',
  '.#####.',
  '.##.##.',
  '.#...#.',
  '.......',
];

/// A little pixel badge for a milestone.
class MilestoneBadge extends StatelessWidget {
  const MilestoneBadge({super.key, required this.got, required this.color, this.size = 12});
  final bool got;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      PixelArt(_star, size: size, ink: got ? color : alpha(color, 0.22), accent: color);
}

// ---------------------------------------------------------------------------
// The back of the member card
// ---------------------------------------------------------------------------

const memberBacks = <String, String>{
  'plain': 'Plain',
  'engrave': 'Engraving',
  'scratch': 'Scratchpad',
  'game': 'Tilt game',
};

class MemberBack extends StatelessWidget {
  const MemberBack({super.key, required this.store, required this.look, this.onChanged});
  final Store store;
  final Map<String, dynamic> look;

  /// Saves the look (the scratchpad keeps what you draw).
  final ValueChanged<Map<String, dynamic>>? onChanged;

  @override
  Widget build(BuildContext context) {
    final item = memberItem(store, look);
    final kind = (look['back'] ?? 'engrave').toString();
    final ink = subInk(item);
    // the back is the same material, without the stickers and seal
    final plain = memberItem(store, look)
      ..data.remove('stickers')
      ..data['seal'] = 'none';
    return ClipRRect(
      borderRadius: BorderRadius.circular(21),
      child: Stack(fit: StackFit.expand, children: [
        CardSurface(card: plain, store: store, radius: 21, decor: false, animate: false),
        const ColoredBox(color: Color(0x40000000)),
        // the magnetic stripe every card has on its back
        const Positioned(left: 0, right: 0, top: 18, height: 30, child: ColoredBox(color: Color(0xE6101014))),
        Positioned(
          left: 0,
          right: 0,
          top: 56,
          bottom: 0,
          child: switch (kind) {
            'scratch' => _Scratch(
                look: look,
                ink: ink,
                onChanged: onChanged,
              ),
            'game' => _TiltGame(color: item.main, ink: ink, store: store),
            'plain' => const SizedBox.shrink(),
            _ => _Engraving(text: (look['engrave'] ?? '').toString(), ink: ink, since: store.memberSince),
          },
        ),
      ]),
    );
  }
}

class _Engraving extends StatelessWidget {
  const _Engraving({required this.text, required this.ink, required this.since});
  final String text;
  final Color ink;
  final int since;

  @override
  Widget build(BuildContext context) {
    final d = since == 0 ? DateTime.now() : DateTime.fromMillisecondsSinceEpoch(since);
    final t = text.trim().isEmpty ? 'KEPT OFFLINE SINCE ${monthsShort[d.month - 1]} ${d.year}' : text.trim();
    // cut into the surface: a dark edge above, a light edge below
    Text cut(Color c, Offset o) => Text(t.toUpperCase(),
        textAlign: TextAlign.center,
        maxLines: 3,
        style: mono(26, color: c, height: 1.05).copyWith(
          shadows: [Shadow(color: c, offset: o)],
        ));
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: Stack(children: [
          Transform.translate(offset: const Offset(0, 1), child: cut(alpha(Colors.white, 0.28), Offset.zero)),
          Transform.translate(offset: const Offset(0, -1), child: cut(alpha(Colors.black, 0.55), Offset.zero)),
          cut(alpha(ink, 0.55), Offset.zero),
        ]),
      ),
    );
  }
}

/// Draw on the back of your card with a finger, like a little notepad: up to
/// five pages, flipped over the top with the arrows. Kept until you clear them.
class _Scratch extends StatefulWidget {
  const _Scratch({required this.look, required this.ink, this.onChanged});
  final Map<String, dynamic> look;
  final Color ink;
  final ValueChanged<Map<String, dynamic>>? onChanged;

  @override
  State<_Scratch> createState() => _ScratchState();
}

class _ScratchState extends State<_Scratch> {
  static const _maxPages = 5;
  late List<List<List<double>>> _pages = _read();
  int _page = 0;
  bool _forward = true;

  List<List<double>> _strokesOf(Object? v) => v is List
      ? [
          for (final s in v)
            if (s is List) s.whereType<num>().map((e) => e.toDouble()).toList()
        ]
      : [];

  List<List<List<double>>> _read() {
    final p = widget.look['pages'];
    if (p is List && p.isNotEmpty) return [for (final page in p) _strokesOf(page)];
    // the first version kept one page under 'scratch'
    return [_strokesOf(widget.look['scratch'])];
  }

  List<List<double>> get _strokes => _pages[_page];

  int get _points => _strokes.fold(0, (a, s) => a + s.length ~/ 2);

  void _add(Offset p, Size size, {bool start = false}) {
    if (_points > 3000) return;
    final x = (p.dx / size.width).clamp(0.0, 1.0), y = (p.dy / size.height).clamp(0.0, 1.0);
    setState(() {
      if (start || _strokes.isEmpty) _strokes.add([]);
      _strokes.last.addAll([double.parse(x.toStringAsFixed(3)), double.parse(y.toStringAsFixed(3))]);
    });
  }

  void _save() {
    // empty pages at the end aren't worth keeping
    final keep = [..._pages];
    while (keep.length > 1 && keep.last.isEmpty) {
      keep.removeLast();
    }
    widget.onChanged?.call({...widget.look, 'pages': keep}..remove('scratch'));
  }

  void _turn(int to) {
    if (to < 0 || to >= _maxPages) return;
    buzz('tick');
    setState(() {
      _forward = to > _page;
      while (_pages.length <= to) {
        _pages.add([]);
      }
      _page = to;
    });
  }

  @override
  Widget build(BuildContext context) {
    final editable = widget.onChanged != null;
    final ink = widget.ink;
    return LayoutBuilder(builder: (context, box) {
      final size = Size(box.maxWidth, box.maxHeight);
      final sheet = KeyedSubtree(
        key: ValueKey(_page),
        child: Stack(children: [
          Positioned.fill(
            child: GestureDetector(
              onPanStart: editable ? (d) => _add(d.localPosition, size, start: true) : null,
              onPanUpdate: editable ? (d) => _add(d.localPosition, size) : null,
              onPanEnd: editable ? (_) => _save() : null,
              child: CustomPaint(painter: _InkPainter(_strokes, ink)),
            ),
          ),
          if (_strokes.isEmpty)
            IgnorePointer(
              child: Center(
                child: Text(editable ? 'DRAW HERE' : 'SCRATCHPAD', style: pixel(9, color: alpha(ink, 0.5))),
              ),
            ),
        ]),
      );
      return Stack(children: [
        // a page turns over the top, like a reporter's notepad
        Positioned.fill(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 420),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, anim) {
              final incoming = child.key == ValueKey(_page);
              return AnimatedBuilder(
                animation: anim,
                child: child,
                builder: (context, child) {
                  final t = 1 - anim.value; // 0 when settled
                  // the old page lifts away over the top; the new one is underneath
                  final lifting = incoming ? !_forward : _forward;
                  final angle = lifting ? -t * math.pi / 2 : 0.0;
                  return Opacity(
                    opacity: incoming && !lifting ? anim.value.clamp(0.4, 1.0) : 1,
                    child: Transform(
                      alignment: Alignment.topCenter,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.002)
                        ..rotateX(angle),
                      child: child,
                    ),
                  );
                },
              );
            },
            child: sheet,
          ),
        ),
        if (editable)
          Positioned(
            left: 10,
            right: 10,
            bottom: 6,
            child: Row(children: [
              GestureDetector(
                onTap: () => _turn(_page - 1),
                child: Text('<', style: pixel(10, color: alpha(ink, _page > 0 ? 0.85 : 0.25))),
              ),
              const SizedBox(width: 10),
              Text('${_page + 1}/${math.max(_pages.length, _page + 1)}', style: pixel(8, color: alpha(ink, 0.7))),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () => _turn(_page + 1),
                child: Text('>', style: pixel(10, color: alpha(ink, _page < _maxPages - 1 ? 0.85 : 0.25))),
              ),
              const Spacer(),
              if (_strokes.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    buzz('tick');
                    setState(() => _pages[_page] = []);
                    _save();
                  },
                  child: Text('CLEAR', style: pixel(8, color: alpha(ink, 0.8))),
                ),
            ]),
          ),
      ]);
    });
  }
}

class _InkPainter extends CustomPainter {
  _InkPainter(this.strokes, this.ink);
  final List<List<double>> strokes;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = ink
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final s in strokes) {
      if (s.length < 2) continue;
      final path = Path()..moveTo(s[0] * size.width, s[1] * size.height);
      for (var i = 2; i + 1 < s.length; i += 2) {
        path.lineTo(s[i] * size.width, s[i + 1] * size.height);
      }
      if (s.length == 2) path.lineTo(s[0] * size.width + 0.1, s[1] * size.height);
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant _InkPainter old) => true;
}

/// Mini golf on the back of your card: tilt the phone to roll the ball into
/// the hole. Each hole adds a wall to bounce off; the ball leaves a short trail,
/// drops into the cup, and a new hole pops up with its flag.
class _TiltGame extends StatefulWidget {
  const _TiltGame({required this.color, required this.ink, required this.store});
  final Color color;
  final Color ink;
  final Store store;

  @override
  State<_TiltGame> createState() => _TiltGameState();
}

class _TiltGameState extends State<_TiltGame> with TickerProviderStateMixin {
  late final Ticker _t = createTicker(_step);
  // the ball dropping into the cup, then the next hole popping up
  late final AnimationController _sink =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  late final AnimationController _pop =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 420), value: 1);
  final _r = math.Random();
  Offset _ball = const Offset(0.2, 0.55), _v = Offset.zero, _hole = const Offset(0.8, 0.55);
  final List<Offset> _trail = [];
  List<Rect> _walls = [];
  Offset _tilt = Offset.zero;
  int _score = 0;
  Duration _last = Duration.zero;
  int _lastBump = 0;
  Timer? _idle;
  // the tilt when the game last went to sleep: only a real change wakes it,
  // not the sensor's tiny wobble
  Offset _sleptAt = Offset.zero;
  // time since the ball last visibly moved, and a step budget for ~60 a second
  double _still = 0, _acc = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tilt = TiltScope.of(context);
    if (!_t.isActive && (_tilt - _sleptAt).distance > 0.02) {
      _last = Duration.zero;
      _still = 0;
      _t.start();
    }
  }

  void _sleep() {
    if (_t.isActive) _t.stop();
    _sleptAt = _tilt;
    _last = Duration.zero;
  }

  /// A new hole: somewhere away from the ball, with a wall or two in between.
  void _newHole() {
    Offset spot() => Offset(0.12 + _r.nextDouble() * 0.76, 0.22 + _r.nextDouble() * 0.6);
    var h = spot();
    for (var i = 0; i < 12 && (h - _ball).distance < 0.4; i++) {
      h = spot();
    }
    _hole = h;
    final n = math.min(1 + _score ~/ 3, 3);
    final walls = <Rect>[];
    for (var i = 0; i < 40 && walls.length < n; i++) {
      final vertical = _r.nextBool();
      final w = vertical ? 0.035 : 0.22 + _r.nextDouble() * 0.12;
      final hh = vertical ? 0.3 + _r.nextDouble() * 0.2 : 0.06;
      final rect = Rect.fromLTWH(0.08 + _r.nextDouble() * (0.84 - w), 0.18 + _r.nextDouble() * (0.74 - hh), w, hh);
      // never on the hole or the ball
      if (rect.inflate(0.07).contains(_hole) || rect.inflate(0.07).contains(_ball)) continue;
      walls.add(rect);
    }
    _walls = walls;
    _pop.forward(from: 0);
  }

  void _step(Duration now) {
    final dt0 = _last == Duration.zero ? 0.016 : ((now - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = now;
    if (!mounted || !Perf.visible(context)) {
      _sleep();
      return;
    }
    if (_sink.isAnimating) return;
    // at most ~60 steps a second, even on a 120 Hz screen: the ball moves the
    // same, the phone does half the work
    _acc += dt0;
    if (_acc < 1 / 62) return;
    final dt = _acc.clamp(0.0, 0.05);
    _acc = 0;
    // tip the phone right and the ball rolls right: the card's tilt reading
    // runs the other way round on the x axis, so it's flipped here
    var v = (_v + Offset(-_tilt.dx, _tilt.dy) * 2.4 * dt) * 0.985;
    var b = _ball + v * dt * 3;
    var bumped = false;
    if (b.dx < 0.04 || b.dx > 0.96) {
      v = Offset(-v.dx * 0.6, v.dy);
      bumped = true;
    }
    if (b.dy < 0.12 || b.dy > 0.92) {
      v = Offset(v.dx, -v.dy * 0.6);
      bumped = true;
    }
    b = Offset(b.dx.clamp(0.04, 0.96), b.dy.clamp(0.12, 0.92));
    // walls: push the ball back out the way it came in, and bounce
    for (final w in _walls) {
      final hit = w.inflate(0.025);
      if (!hit.contains(b)) continue;
      final fromX = _ball.dx < hit.left || _ball.dx > hit.right;
      if (fromX) {
        v = Offset(-v.dx * 0.55, v.dy);
        b = Offset(_ball.dx, b.dy);
      } else {
        v = Offset(v.dx, -v.dy * 0.55);
        b = Offset(b.dx, _ball.dy);
      }
      bumped = true;
    }
    if (bumped && v.distance > 0.12 && now.inMilliseconds - _lastBump > 140) {
      _lastBump = now.inMilliseconds;
      buzz('tick');
    }
    // only redraw when the ball has visibly moved; resting against a wall or
    // sitting still costs nothing, and after a moment of stillness the game sleeps
    if ((b - _ball).distance < 0.0008) {
      _v = v;
      _still += dt;
      if (_still > 1.5) _sleep();
      return;
    }
    _still = 0;
    setState(() {
      _ball = b;
      _v = v;
      _trail.add(b);
      if (_trail.length > 10) _trail.removeAt(0);
    });
    // close enough and slow enough: it drops in
    if ((_ball - _hole).distance < 0.05 && _v.distance < 0.9) {
      _score++;
      buzz('click');
      final best = widget.store.number('memberGameBest');
      if (_score > best) widget.store.put('memberGameBest', _score);
      _sink.forward(from: 0).whenComplete(() {
        if (!mounted) return;
        setState(() {
          _v = Offset.zero;
          _trail.clear();
          _newHole();
        });
        _sink.value = 0;
      });
    }
  }

  @override
  void dispose() {
    _idle?.cancel();
    _t.dispose();
    _sink.dispose();
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.store.flag('tilt') && widget.store.flag('motion');
    final ink = widget.ink;
    // its own layer: a moving ball never redraws the card's surface under it
    return RepaintBoundary(child: LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth, h = box.maxHeight;
      return AnimatedBuilder(
        animation: Listenable.merge([_sink, _pop]),
        builder: (context, _) {
          final sink = _sink.value;
          final pop = Curves.elasticOut.transform(_pop.value);
          // the ball slides to the centre of the cup and shrinks away
          final ball = Offset.lerp(_ball, _hole, sink)!;
          final size = 14 * (1 - sink * 0.85);
          return Stack(clipBehavior: Clip.none, children: [
            // the scoreboard, lit up in the card's black stripe
            Positioned(
              left: 14,
              right: 14,
              top: -38,
              height: 30,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: math.max(w - 28, 250),
                  child: Row(children: [
                    Text(on ? 'HOLE ${_score + 1}' : 'TURN ON TILT TO PLAY', style: mono(26, color: _led, height: 1)),
                    const Spacer(),
                    if (on) ...[
                      Text('SUNK $_score', style: mono(26, color: Pal.ink, height: 1)),
                      const SizedBox(width: 14),
                      Text('BEST ${widget.store.number('memberGameBest')}', style: mono(26, color: _led, height: 1)),
                    ],
                  ]),
                ),
              ),
            ),
            // walls
            for (final r in _walls)
              Positioned(
                left: r.left * w,
                top: r.top * h,
                width: r.width * w,
                height: r.height * h,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: alpha(ink, 0.28),
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(color: alpha(ink, 0.45)),
                  ),
                ),
              ),
            // the cup, with its flag
            Positioned(
              left: _hole.dx * w - 10,
              top: _hole.dy * h - 10,
              child: Transform.scale(
                scale: pop,
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: Stack(clipBehavior: Clip.none, children: [
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF09090B),
                        border: Border.all(color: alpha(ink, 0.4), width: 1.5),
                      ),
                    ),
                    Positioned(left: 9, bottom: 10, child: Container(width: 1.5, height: 20, color: alpha(ink, 0.8))),
                    Positioned(left: 10.5, bottom: 22, child: Container(width: 9, height: 6, color: widget.color)),
                  ]),
                ),
              ),
            ),
            // the trail
            for (var i = 0; i < _trail.length; i++)
              Positioned(
                left: _trail[i].dx * w - 2,
                top: _trail[i].dy * h - 2,
                child: Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: alpha(ink, 0.05 + 0.25 * i / _trail.length)),
                ),
              ),
            Positioned(
              left: ball.dx * w - size / 2,
              top: ball.dy * h - size / 2,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-0.4, -0.4),
                    colors: [Colors.white, Color.lerp(widget.color, Colors.white, 0.3)!, widget.color],
                    stops: const [0, 0.35, 1],
                  ),
                  boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 4, offset: Offset(1, 2))],
                ),
              ),
            ),
          ]);
        },
      );
    }));
  }
}

/// Scoreboard amber.
const _led = Color(0xFFFFC145);

/// The member card you hold in Settings: tilts as one object, follows your
/// finger, and flips over with a double tap to show its back.
class MemberCardHolder extends StatefulWidget {
  const MemberCardHolder({super.key, required this.store, required this.front, this.look, this.onLook});
  final Store store;
  final Widget front;

  /// A look being edited (the editor's preview); otherwise the saved one.
  final Map<String, dynamic>? look;
  final ValueChanged<Map<String, dynamic>>? onLook;

  @override
  State<MemberCardHolder> createState() => _MemberCardHolderState();
}

class _MemberCardHolderState extends State<MemberCardHolder> {
  bool _back = false;

  // scrolled out of sight: no tilt sensor, no animations
  bool _seen = true;
  ScrollPosition? _pos;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final p = Scrollable.maybeOf(context)?.position;
    if (!identical(p, _pos)) {
      _pos?.removeListener(_check);
      _pos = p?..addListener(_check);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  void _check() {
    if (!mounted) return;
    final box = context.findRenderObject();
    final view = Scrollable.maybeOf(context)?.context.findRenderObject();
    if (box is! RenderBox || view is! RenderBox || !box.attached || !view.attached || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero, ancestor: view).dy;
    final seen = top + box.size.height > 0 && top < view.size.height;
    if (seen != _seen) setState(() => _seen = seen);
  }

  @override
  void dispose() {
    _pos?.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final look = widget.look ?? memberLookOf(s);
    final item = memberItem(s, look);
    final tilt = s.flag('tilt') && s.flag('motion');
    final scratching = _back && (look['back'] ?? 'engrave') == 'scratch';
    return TickerMode(enabled: _seen, child: GestureDetector(
      onDoubleTap: () {
        buzz('click');
        setState(() => _back = !_back);
      },
      // the whole card turns over, its side and shine with it, like the
      // cards in the wallet: one object, not a face spinning on a base
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: _back ? math.pi : 0),
        duration: const Duration(milliseconds: 560),
        curve: Curves.easeInOutCubic,
        builder: (context, v, _) {
          // past edge-on it's the back coming round, upright again
          final a = v > math.pi / 2 ? v - math.pi : v;
          // it lifts off the table a little as it turns, then settles; at
          // rest there's no turn at all, so the tilt's depth isn't doubled
          final lift = 1 + 0.06 * math.sin(v);
          return Transform(
            alignment: Alignment.center,
            transform: a.abs() < 0.0001
                ? Matrix4.identity()
                : (Matrix4.identity()
                  ..setEntry(3, 2, 0.0014)
                  ..multiply(Matrix4.diagonal3Values(lift, lift, 1))
                  ..rotateY(a)),
            child: TiltCard(
              enabled: tilt,
              card: item,
              radius: 21,
              edge: item.main,
              depth: 8,
              // drawing on the scratchpad shouldn't turn the card
              drag: !scratching,
              child: v > math.pi / 2
                  ? AspectRatio(
                      aspectRatio: 1.586,
                      child: MemberBack(
                        store: s,
                        look: look,
                        onChanged: widget.onLook ??
                            (l) {
                              s.put('memberLook', l);
                            },
                      ),
                    )
                  : widget.front,
            ),
          );
        },
      ),
    ));
  }
}

/// Everything the member card face needs, from the store, with any edits in
/// progress laid over the top.
MemberProfile memberProfileOf(
  Store s, {
  Map<String, dynamic>? look,
  String? name,
  Set<int>? signature,
  int? dob,
  String? city,
  int? avatar,
  String? pattern,
  int? sigColor,
  String? sigStyle,
}) {
  final l = look ?? memberLookOf(s);
  final ms = milestonesOf(s);
  final d = dob ?? s.dob;
  return MemberProfile(
    color: memberItem(s, l).main,
    name: name ?? s.memberName,
    signature: signature ?? s.signature,
    since: s.memberSince == 0 ? DateTime.now() : DateTime.fromMillisecondsSinceEpoch(s.memberSince),
    dob: d == 0 ? null : DateTime.fromMillisecondsSinceEpoch(d),
    city: city ?? s.city,
    avatar: avatar ?? s.avatar,
    pattern: pattern ?? s.pattern,
    sigColor: sigColor ?? s.sigColor,
    sigStyle: sigStyle ?? s.sigStyle,
    edition: s.opt('memberEdition'),
    cards: s.all.length,
    shows: s.all.fold<int>(0, (a, c) => a + c.uses),
    look: memberItem(s, l, pattern),
    store: s,
    holder: (l['holder'] ?? 'classic').toString(),
    numberStyle: (l['number'] ?? 'classic').toString(),
    tag: (l['tag'] ?? '').toString(),
    stats: memberStatsOf(l),
    milestones: ms.where((m) => m.got).length,
    milestonesTotal: ms.length,
  );
}
