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
      'edition': s.opt('memberEdition'),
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

/// Draw on the back of your card with a finger. Kept until you clear it.
class _Scratch extends StatefulWidget {
  const _Scratch({required this.look, required this.ink, this.onChanged});
  final Map<String, dynamic> look;
  final Color ink;
  final ValueChanged<Map<String, dynamic>>? onChanged;

  @override
  State<_Scratch> createState() => _ScratchState();
}

class _ScratchState extends State<_Scratch> {
  late List<List<double>> _strokes = _read();

  List<List<double>> _read() {
    final v = widget.look['scratch'];
    if (v is! List) return [];
    return [
      for (final s in v)
        if (s is List) s.whereType<num>().map((e) => e.toDouble()).toList()
    ];
  }

  int get _points => _strokes.fold(0, (a, s) => a + s.length ~/ 2);

  void _add(Offset p, Size size, {bool start = false}) {
    if (_points > 3000) return;
    final x = (p.dx / size.width).clamp(0.0, 1.0), y = (p.dy / size.height).clamp(0.0, 1.0);
    setState(() {
      if (start || _strokes.isEmpty) _strokes.add([]);
      _strokes.last.addAll([double.parse(x.toStringAsFixed(3)), double.parse(y.toStringAsFixed(3))]);
    });
  }

  void _save() => widget.onChanged?.call({...widget.look, 'scratch': _strokes});

  @override
  Widget build(BuildContext context) {
    final editable = widget.onChanged != null;
    return LayoutBuilder(builder: (context, box) {
      final size = Size(box.maxWidth, box.maxHeight);
      return Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            onPanStart: editable ? (d) => _add(d.localPosition, size, start: true) : null,
            onPanUpdate: editable ? (d) => _add(d.localPosition, size) : null,
            onPanEnd: editable ? (_) => _save() : null,
            child: CustomPaint(painter: _InkPainter(_strokes, widget.ink)),
          ),
        ),
        if (_strokes.isEmpty)
          IgnorePointer(
            child: Center(
              child: Text(editable ? 'DRAW HERE' : 'SCRATCHPAD', style: pixel(9, color: alpha(widget.ink, 0.5))),
            ),
          ),
        if (editable && _strokes.isNotEmpty)
          Positioned(
            right: 10,
            bottom: 8,
            child: GestureDetector(
              onTap: () {
                buzz('tick');
                setState(() => _strokes = []);
                _save();
              },
              child: Text('CLEAR', style: pixel(8, color: alpha(widget.ink, 0.8))),
            ),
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

/// Tilt the phone to roll the ball into the hole. Uses the same tilt as the
/// card, so the card itself is the board.
class _TiltGame extends StatefulWidget {
  const _TiltGame({required this.color, required this.ink, required this.store});
  final Color color;
  final Color ink;
  final Store store;

  @override
  State<_TiltGame> createState() => _TiltGameState();
}

class _TiltGameState extends State<_TiltGame> with SingleTickerProviderStateMixin {
  late final Ticker _t = createTicker(_step);
  final _r = math.Random();
  Offset _ball = const Offset(0.5, 0.5), _v = Offset.zero, _hole = const Offset(0.8, 0.6);
  Offset _tilt = Offset.zero;
  int _score = 0;
  Duration _last = Duration.zero;
  Timer? _idle;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tilt = TiltScope.of(context);
    if (!_t.isActive && _tilt.distance > 0.01) _t.start();
    // stop the loop after a few still seconds; the next tilt starts it again
    _idle?.cancel();
    _idle = Timer(const Duration(seconds: 4), () {
      if (_t.isActive) _t.stop();
      _last = Duration.zero;
    });
  }

  void _step(Duration now) {
    final dt = _last == Duration.zero ? 0.016 : ((now - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = now;
    if (!mounted || !Perf.visible(context)) return;
    var v = (_v + Offset(-_tilt.dx, -_tilt.dy) * 2.4 * dt) * 0.985;
    var b = _ball + v * dt * 3;
    if (b.dx < 0.04 || b.dx > 0.96) v = Offset(-v.dx * 0.6, v.dy);
    if (b.dy < 0.08 || b.dy > 0.92) v = Offset(v.dx, -v.dy * 0.6);
    b = Offset(b.dx.clamp(0.04, 0.96), b.dy.clamp(0.08, 0.92));
    setState(() {
      _ball = b;
      _v = v;
      if ((_ball - _hole).distance < 0.06) {
        _score++;
        buzz('click');
        _hole = Offset(0.12 + _r.nextDouble() * 0.76, 0.2 + _r.nextDouble() * 0.6);
        final best = widget.store.number('memberGameBest');
        if (_score > best) widget.store.put('memberGameBest', _score);
      }
    });
  }

  @override
  void dispose() {
    _idle?.cancel();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.store.flag('tilt') && widget.store.flag('motion');
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth, h = box.maxHeight;
      return Stack(children: [
        Positioned(
          left: 12,
          top: 2,
          child: Text(on ? 'TILT TO SINK IT · $_score · BEST ${widget.store.number('memberGameBest')}' : 'TURN ON TILT TO PLAY',
              style: pixel(7, color: alpha(widget.ink, 0.75))),
        ),
        Positioned(
          left: _hole.dx * w - 9,
          top: _hole.dy * h - 9,
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF09090B),
              border: Border.all(color: alpha(widget.ink, 0.35), width: 1.5),
            ),
          ),
        ),
        Positioned(
          left: _ball.dx * w - 7,
          top: _ball.dy * h - 7,
          child: Container(
            width: 14,
            height: 14,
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
    });
  }
}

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

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final look = widget.look ?? memberLookOf(s);
    final item = memberItem(s, look);
    final tilt = s.flag('tilt') && s.flag('motion');
    final scratching = _back && (look['back'] ?? 'engrave') == 'scratch';
    return GestureDetector(
      onDoubleTap: () {
        buzz('click');
        setState(() => _back = !_back);
      },
      child: TiltCard(
        enabled: tilt,
        card: item,
        radius: 21,
        edge: item.main,
        depth: 8,
        // drawing on the scratchpad shouldn't turn the card
        drag: !scratching,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: _back ? math.pi : 0),
          duration: const Duration(milliseconds: 520),
          curve: Curves.easeInOutBack,
          builder: (context, v, _) => Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0014)
              ..rotateY(v),
            child: v > math.pi / 2
                ? Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(math.pi),
                    child: AspectRatio(
                      aspectRatio: 1.586,
                      child: MemberBack(
                        store: s,
                        look: look,
                        onChanged: widget.onLook ??
                            (l) {
                              s.put('memberLook', l);
                            },
                      ),
                    ),
                  )
                : widget.front,
          ),
        ),
      ),
    );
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
