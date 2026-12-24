import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'pixel.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';
import 'platform.dart';

// ---------------------------------------------------------------------------
// Ticket kinds. Each kind asks for its own fields and gets its own extras.
// ---------------------------------------------------------------------------

class TField {
  const TField(this.key, this.label, this.hint, {this.number = false, this.lines = 1});
  final String key;
  final String label;
  final String hint;
  final bool number;
  final int lines;
}

class TicketKind {
  const TicketKind(this.id, this.label, this.icon, this.fields,
      {this.seated = true, this.stage = 'SCREEN', this.runtime = 150, this.doors = 30});
  final String id;
  final String label;
  final IconData icon;
  final List<TField> fields;
  final bool seated;
  final String stage;
  final int runtime;
  final int doors;
}

const ticketKinds = <TicketKind>[
  TicketKind('movie', 'MOVIE', Icons.movie_outlined, [
    TField('screen', 'SCREEN / HALL', 'e.g. MAX 1'),
    TField('format2', 'FORMAT', 'e.g. IMAX, 4DX, MAX 2D'),
    TField('rating', 'RATING · LANGUAGE', 'e.g. PG15 · English'),
    TField('ads', 'TRAILERS BEFORE THE FILM (MIN)', '20', number: true),
    TField('snack', 'SNACKS / COMBO PICKUP', 'e.g. Combo 2 · code 4821'),
  ], runtime: 150, doors: 20),
  TicketKind('concert', 'CONCERT', Icons.music_note_outlined, [
    TField('zone', 'ZONE / SECTION', 'e.g. Floor GA, Block 104, Left'),
    TField('gate', 'GATE / ENTRANCE', 'e.g. Gate 3'),
    TField('support', 'SUPPORT ACT', 'e.g. The Opener'),
    TField('headliner', 'HEADLINER ON AT', 'e.g. 21:15'),
    TField('curfew', 'CURFEW / LAST SONG', 'e.g. 23:00'),
  ], seated: true, stage: 'STAGE', runtime: 240, doors: 90),
  TicketKind('sport', 'SPORT', Icons.sports_soccer_outlined, [
    TField('home', 'HOME TEAM', 'e.g. Home FC'),
    TField('away', 'AWAY TEAM', 'e.g. Away United'),
    TField('comp', 'COMPETITION', 'e.g. National League'),
    TField('stand', 'STAND', 'e.g. North, East upper'),
    TField('gate', 'GATE', 'e.g. Gate C'),
    TField('block', 'BLOCK', 'e.g. 112'),
  ], stage: 'PITCH', runtime: 120, doors: 90),
  TicketKind('theatre', 'THEATRE', Icons.theater_comedy_outlined, [
    TField('level', 'LEVEL', 'Stalls, Circle or Balcony'),
    TField('interval', 'INTERVAL AFTER (MIN)', '60', number: true),
    TField('dress', 'DRESS CODE', 'e.g. Smart casual'),
    TField('cast', 'CAST / COMPANY', 'e.g. Touring cast'),
  ], stage: 'STAGE', runtime: 150, doors: 30),
  TicketKind('event', 'EVENT', Icons.celebration_outlined, [
    TField('zone', 'HALL / ZONE', 'e.g. Hall 4'),
    TField('gate', 'ENTRANCE', 'e.g. North entrance'),
    TField('days', 'DAYS VALID', 'e.g. Fri to Sun'),
    TField('plan', 'TO SEE (ONE PER LINE)', 'Stand A12\nKeynote 14:00', lines: 4),
  ], seated: false, runtime: 300, doors: 0),
  TicketKind('park', 'PARK', Icons.attractions_outlined, [
    TField('closes', 'PARK CLOSES AT', 'e.g. 22:00'),
    TField('express', 'EXPRESS / FAST PASS', 'e.g. Yes, 3 rides'),
    TField('plan', 'MUST-DO RIDES (ONE PER LINE)', 'Formula Rossa\nFlying Aces', lines: 4),
  ], seated: false, runtime: 480, doors: 0),
];

TicketKind ticketKindOf(CardItem c) {
  final id = c.s('kind', 'movie');
  return ticketKinds.firstWhere((k) => k.id == id, orElse: () => ticketKinds.first);
}

/// Every field key any ticket kind uses, plus the shared ones.
final ticketFieldKeys = <String>{
  for (final k in ticketKinds) ...k.fields.map((f) => f.key),
  'venue', 'runtime', 'admit', 'bookedBy', 'doors', 'ref', 'price', 'parking',
};

// ---------------------------------------------------------------------------
// Seats: entered one by one as chips (M-14, M-15), not typed as a sentence.
// ---------------------------------------------------------------------------

List<String> seatListOf(CardItem c) {
  final l = c.data['seatList'];
  if (l is List) return l.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
  return parseSeatText(c.s('seats'));
}

/// One person's way in.
typedef TicketCode = ({String code, String format});

/// Every code on a ticket: the main one, then one for each other person.
List<TicketCode> codesOf(CardItem c) {
  final l = c.data['codes'];
  return [
    (code: c.code, format: c.format),
    if (c.type == 'ticket' && l is List)
      for (final e in l.whereType<Map>())
        if ('${e['c'] ?? ''}'.isNotEmpty) (code: '${e['c']}', format: '${e['f'] ?? 'qr'}'),
  ];
}

/// Whose code this is: their seat when there's one each, or just "2 OF 4".
String codeOwner(CardItem c, int i) {
  final n = codesOf(c).length, seats = seatListOf(c);
  return '${i + 1} OF $n${seats.length == n ? ' · ${seats[i]}' : ''}';
}

/// ‹ 2 OF 4 · M-13 ›
class CodePager extends StatelessWidget {
  const CodePager({super.key, required this.card, required this.index, required this.ink, required this.onGo, this.size = 9, this.seat = true});

  /// Say whose seat it is too (off where the seat is already shown).
  final bool seat;
  final CardItem card;
  final int index;
  final Color ink;
  final double size;
  final ValueChanged<int> onGo;

  @override
  Widget build(BuildContext context) {
    final n = codesOf(card).length;
    Widget arrow(IconData i, String tip, int to) => IconButton(
          tooltip: tip,
          onPressed: to < 0 || to >= n ? null : () => onGo(to),
          icon: Icon(i, size: size * 2.6),
          color: ink,
          disabledColor: alpha(ink, 0.2),
          padding: EdgeInsets.zero,
          constraints: BoxConstraints.tightFor(width: size * 4, height: 40),
        );
    return Row(mainAxisSize: MainAxisSize.min, children: [
      arrow(Icons.chevron_left_rounded, 'The person before', index - 1),
      Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(seat ? codeOwner(card, index).toUpperCase() : '${index + 1} OF $n', maxLines: 1, style: pixel(size, color: ink)),
        ),
      ),
      arrow(Icons.chevron_right_rounded, 'The next person', index + 1),
    ]);
  }
}

/// 'M-12 to M-14', 'M12, M13' → ['M-12', 'M-13', 'M-14'].
List<String> parseSeatText(String s) {
  final re = RegExp(r'([A-Za-z]{1,2})\s*-?\s*(\d{1,3})');
  final found = re.allMatches(s).map((m) => [m.group(1)!.toUpperCase(), m.group(2)!]).toList();
  if (found.length == 2 &&
      RegExp(r'\bto\b|–|—', caseSensitive: false).hasMatch(s) &&
      found[0][0] == found[1][0]) {
    final a = int.parse(found[0][1]), b = int.parse(found[1][1]);
    if (b > a && b - a < 20) {
      return [for (var n = a; n <= b; n++) '${found[0][0]}-$n'];
    }
  }
  return [for (final f in found) '${f[0]}-${f[1]}'];
}

/// Row index (A = 0, or 12 = 11) and seat number of a seat like 'M-14'.
MapEntry<int, int>? seatCell(String seat) {
  final m = RegExp(r'^([A-Za-z]{1,2}|\d{1,3})\s*-\s*(\d{1,3})$').firstMatch(seat.trim());
  if (m == null) return null;
  final r = m.group(1)!.toUpperCase();
  final row = int.tryParse(r) != null
      ? int.parse(r) - 1
      : (r.length == 1 ? r.codeUnitAt(0) - 65 : 26 + r.codeUnitAt(1) - 65);
  return MapEntry(row < 0 ? 0 : row, int.parse(m.group(2)!));
}

String rowLabel(int r) =>
    r < 26 ? String.fromCharCode(65 + r) : 'A${String.fromCharCode(65 + r - 26)}';

class SeatPicker extends StatefulWidget {
  const SeatPicker({super.key, required this.seats, required this.onChanged, required this.color});
  final List<String> seats;
  final ValueChanged<List<String>> onChanged;
  final Color color;

  @override
  State<SeatPicker> createState() => _SeatPickerState();
}

class _SeatPickerState extends State<SeatPicker> {
  final _row = TextEditingController();
  final _num = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.seats.isNotEmpty) {
      final last = seatCell(widget.seats.last);
      if (last != null) _row.text = widget.seats.last.split('-').first;
    }
  }

  @override
  void dispose() {
    _row.dispose();
    _num.dispose();
    super.dispose();
  }

  void _add(String seat) {
    final s = seat.toUpperCase().trim();
    if (seatCell(s) == null || widget.seats.contains(s)) return;
    buzz('tick');
    widget.onChanged([...widget.seats, s]);
  }

  void _addTyped() {
    final r = _row.text.trim().toUpperCase();
    final n = int.tryParse(_num.text.trim());
    if (r.isEmpty || n == null) return;
    _add('$r-$n');
    _num.clear();
  }

  void _next() {
    if (widget.seats.isEmpty) {
      _addTyped();
      return;
    }
    final last = widget.seats.last;
    final c = seatCell(last);
    if (c == null) return;
    final row = last.split('-').first;
    var n = c.value + 1;
    while (widget.seats.contains('$row-$n')) {
      n++;
    }
    _add('$row-$n');
  }

  @override
  Widget build(BuildContext context) {
    final col = widget.color;
    return Container(
      padding: const EdgeInsets.all(14),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Pal.panel,
        borderRadius: BorderRadius.circular(Round.box),
        border: Border.all(color: Pal.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('SEATS · ADD THEM ONE BY ONE', style: pixel(10, color: Pal.muted)),
        const SizedBox(height: 10),
        Row(children: [
          SizedBox(
            width: 78,
            child: TextField(
              controller: _row,
              textCapitalization: TextCapitalization.characters,
              maxLength: 2,
              style: mono(30, color: Colors.white),
              decoration: const InputDecoration(labelText: 'ROW', counterText: '', hintText: 'M'),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 92,
            child: TextField(
              controller: _num,
              keyboardType: TextInputType.number,
              maxLength: 3,
              style: mono(30, color: Colors.white),
              decoration: const InputDecoration(labelText: 'SEAT', counterText: '', hintText: '14'),
              onSubmitted: (_) => _addTyped(),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 56,
              child: FilledButton(
                onPressed: _addTyped,
                style: FilledButton.styleFrom(
                    backgroundColor: col,
                    foregroundColor: onColor(col),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Round.tile))),
                child: Text('+ ADD', style: pixel(12, color: onColor(col))),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in widget.seats)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
              decoration: BoxDecoration(
                color: alpha(col, 0.16),
                borderRadius: BorderRadius.circular(Round.tile),
                border: Border.all(color: alpha(col, 0.6)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(s, style: mono(26, color: Colors.white)),
                InkWell(
                  onTap: () => widget.onChanged(widget.seats.where((x) => x != s).toList()),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.close_rounded, size: 16, color: Pal.muted),
                  ),
                ),
              ]),
            ),
          if (widget.seats.isNotEmpty)
            InkWell(
              onTap: _next,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Round.tile),
                  border: Border.all(color: Pal.line),
                ),
                child: Text('+ NEXT SEAT', style: pixel(9, color: col)),
              ),
            ),
        ]),
        if (widget.seats.isEmpty)
          Text('Type the row and seat, then + ADD. After the first one, + NEXT SEAT adds the one beside it.',
              style: ui(13, color: Pal.muted, height: 1.35)),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Rough venue maps, drawn on the phone from what you typed. Not the real hall.
// ---------------------------------------------------------------------------

class VenueMap extends StatelessWidget {
  const VenueMap({super.key, required this.card, required this.color});
  final CardItem card;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final k = ticketKindOf(card);
    final seats = seatListOf(card);
    final parts = <Widget>[];
    if (k.id == 'sport') {
      parts.add(_Stadium(stand: card.s('stand'), color: color, gate: card.s('gate')));
    } else if (k.id == 'concert') {
      parts.add(_ConcertFloor(zone: card.s('zone'), color: color));
    } else if (k.id == 'theatre') {
      parts.add(_Tiers(level: card.s('level'), color: color));
    }
    if (seats.isNotEmpty && k.seated) {
      if (parts.isNotEmpty) parts.add(const SizedBox(height: 16));
      parts.add(_SeatGrid(seats: seats, color: color, stage: k.stage));
    }
    if (parts.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ...parts,
      const SizedBox(height: 8),
      Text('A ROUGH MAP FROM WHAT YOU TYPED, NOT THE REAL VENUE',
          style: pixel(8, color: Pal.faint)),
    ]);
  }
}

class _SeatGrid extends StatelessWidget {
  const _SeatGrid({required this.seats, required this.color, required this.stage});
  final List<String> seats;
  final Color color;
  final String stage;

  @override
  Widget build(BuildContext context) {
    final mine = seats.map(seatCell).whereType<MapEntry<int, int>>().toList();
    if (mine.isEmpty) return const SizedBox.shrink();
    final rows = mine.map((e) => e.key);
    final nums = mine.map((e) => e.value);
    final maxRow = rows.reduce((a, b) => a > b ? a : b);
    final minRow = rows.reduce((a, b) => a < b ? a : b);
    final firstRow = (maxRow - 7).clamp(0, minRow);
    final lastRow = maxRow + 2;
    final maxSeat = nums.reduce((a, b) => a > b ? a : b);
    final minSeat = nums.reduce((a, b) => a < b ? a : b);
    bool isMine(int r, int n) => mine.any((e) => e.key == r && e.value == n);
    // seats too far apart for one block (A-1 and K-45): one short strip per
    // seat instead, so every seat you typed is lit
    if (maxSeat - minSeat > 20) return _strips(mine, isMine);
    final span = maxSeat - minSeat;
    final cols = (span + 7).clamp(12, 24);
    final shift = math.max(0, minSeat - 1 - (cols - span - 1) ~/ 2);
    final aisles = {cols ~/ 4, cols - cols ~/ 4};
    final rowSet = rows.toSet();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('YOUR SEATS · ${seats.join('  ')}', style: pixel(9, color: Pal.muted)),
      const SizedBox(height: 10),
      CustomPaint(size: const Size(double.infinity, 18), painter: _Arc(color)),
      Text(stage, textAlign: TextAlign.center, style: pixel(8, color: Pal.faint)),
      const SizedBox(height: 10),
      for (var r = firstRow; r <= lastRow; r++)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            SizedBox(
              width: 20,
              child: Text(rowLabel(r),
                  style: mono(16, color: rowSet.contains(r) ? Colors.white : Pal.faint)),
            ),
            for (var i = 1; i <= cols; i++) ...[
              if (aisles.contains(i - 1)) const SizedBox(width: 8),
              Expanded(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Container(
                    margin: const EdgeInsets.all(1.2),
                    decoration: BoxDecoration(
                      color: isMine(r, i + shift) ? color : Pal.surface2,
                      borderRadius: BorderRadius.circular(2),
                      boxShadow: isMine(r, i + shift)
                          ? [BoxShadow(color: alpha(color, 0.6), blurRadius: 8)]
                          : null,
                    ),
                  ),
                ),
              ),
            ],
          ]),
        ),
    ]);
  }
}

extension on _SeatGrid {
  Widget _strips(List<MapEntry<int, int>> mine, bool Function(int, int) isMine) {
    final sorted = [...mine]..sort((a, b) => a.key != b.key ? a.key - b.key : a.value - b.value);
    Widget cell(bool on) => Expanded(
          child: AspectRatio(
            aspectRatio: 1,
            child: Container(
              margin: const EdgeInsets.all(1.2),
              decoration: BoxDecoration(
                color: on ? color : Pal.surface2,
                borderRadius: BorderRadius.circular(2),
                boxShadow: on ? [BoxShadow(color: alpha(color, 0.6), blurRadius: 8)] : null,
              ),
            ),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('YOUR SEATS · ${seats.join('  ')}', style: pixel(9, color: Pal.muted)),
      const SizedBox(height: 10),
      CustomPaint(size: const Size(double.infinity, 18), painter: _Arc(color)),
      Text(stage, textAlign: TextAlign.center, style: pixel(8, color: Pal.faint)),
      const SizedBox(height: 10),
      for (final e in sorted)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            SizedBox(width: 24, child: Text(rowLabel(e.key), style: mono(16, color: Colors.white))),
            for (var n = e.value - 6; n <= e.value + 6; n++) n < 1 ? const Expanded(child: SizedBox()) : cell(isMine(e.key, n)),
            SizedBox(
              width: 54,
              child: Text('SEAT ${e.value}', textAlign: TextAlign.right, style: pixel(8, color: Pal.muted)),
            ),
          ]),
        ),
    ]);
  }
}

class _Arc extends CustomPainter {
  _Arc(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    final path = Path()
      ..moveTo(size.width * 0.08, size.height)
      ..quadraticBezierTo(size.width / 2, -size.height * 0.6, size.width * 0.92, size.height);
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _Arc old) => old.color != color;
}

/// Pitch in the middle, four stands around it, yours lit up.
class _Stadium extends StatelessWidget {
  const _Stadium({required this.stand, required this.color, required this.gate});
  final String stand;
  final Color color;
  final String gate;

  String get _side {
    final s = stand.toLowerCase();
    if (s.contains('north')) return 'N';
    if (s.contains('south')) return 'S';
    if (s.contains('east')) return 'E';
    if (s.contains('west') || s.contains('main')) return 'W';
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final side = _side;
    Widget standBox(String id, String label, {bool vertical = false}) {
      final on = id == side;
      return Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? color : Pal.surface2,
          borderRadius: BorderRadius.circular(6),
          boxShadow: on ? [BoxShadow(color: alpha(color, 0.5), blurRadius: 14)] : null,
        ),
        child: RotatedBox(
          quarterTurns: vertical ? 3 : 0,
          child: Text(on ? 'YOU · $label' : label,
              style: pixel(8, color: on ? onColor(color) : Pal.muted)),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(stand.isEmpty ? 'STADIUM' : 'YOUR STAND · ${stand.toUpperCase()}',
          style: pixel(9, color: Pal.muted)),
      const SizedBox(height: 10),
      AspectRatio(
        aspectRatio: 1.5,
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth, h = box.maxHeight;
          const t = 30.0;
          return Stack(children: [
            Positioned(left: t + 6, right: t + 6, top: 0, height: t, child: standBox('N', 'NORTH')),
            Positioned(left: t + 6, right: t + 6, bottom: 0, height: t, child: standBox('S', 'SOUTH')),
            Positioned(left: 0, top: t + 6, bottom: t + 6, width: t, child: standBox('W', 'WEST', vertical: true)),
            Positioned(right: 0, top: t + 6, bottom: t + 6, width: t, child: standBox('E', 'EAST', vertical: true)),
            Positioned(
              left: t + 12,
              top: t + 12,
              width: w - 2 * (t + 12),
              height: h - 2 * (t + 12),
              child: CustomPaint(painter: _Pitch()),
            ),
          ]);
        }),
      ),
      if (side.isEmpty && stand.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text('TYPE NORTH, SOUTH, EAST OR WEST IN THE STAND TO LIGHT IT UP',
            style: pixel(8, color: Pal.faint)),
      ],
      if (gate.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('ENTER AT ${gate.toUpperCase()}', style: pixel(9, color: color)),
      ],
    ]);
  }
}

class _Pitch extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(6)),
        Paint()..color = const Color(0xFF0F2A1A));
    final line = Paint()
      ..color = const Color(0x66FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRect(r.deflate(6), line);
    canvas.drawLine(Offset(size.width / 2, 6), Offset(size.width / 2, size.height - 6), line);
    canvas.drawCircle(size.center(Offset.zero), size.height * 0.18, line);
    final bw = size.width * 0.12, bh = size.height * 0.45;
    canvas.drawRect(Rect.fromLTWH(6, (size.height - bh) / 2, bw, bh), line);
    canvas.drawRect(Rect.fromLTWH(size.width - 6 - bw, (size.height - bh) / 2, bw, bh), line);
  }

  @override
  bool shouldRepaint(covariant _Pitch old) => false;
}

/// Stage at the top, the floor and side/back sections, yours lit up.
class _ConcertFloor extends StatelessWidget {
  const _ConcertFloor({required this.zone, required this.color});
  final String zone;
  final Color color;

  String get _area {
    final z = zone.toLowerCase();
    if (z.contains('floor') || z.contains('ga') || z.contains('pit') || z.contains('standing')) return 'F';
    if (z.contains('left')) return 'L';
    if (z.contains('right')) return 'R';
    if (z.contains('back') || z.contains('upper') || z.contains('tier') || z.contains('balcony')) return 'B';
    if (z.contains('vip') || z.contains('golden')) return 'V';
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final a = _area;
    Widget box(String id, String label) {
      final on = id == a;
      return Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? color : Pal.surface2,
          borderRadius: BorderRadius.circular(6),
          boxShadow: on ? [BoxShadow(color: alpha(color, 0.5), blurRadius: 14)] : null,
        ),
        child: Text(on ? 'YOU · $label' : label,
            textAlign: TextAlign.center,
            style: pixel(8, color: on ? onColor(color) : Pal.muted)),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(zone.isEmpty ? 'THE ROOM' : 'YOUR ZONE · ${zone.toUpperCase()}',
          style: pixel(9, color: Pal.muted)),
      const SizedBox(height: 10),
      SizedBox(
        height: 210,
        child: Column(children: [
          Container(
            height: 30,
            margin: const EdgeInsets.symmetric(horizontal: 50),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: alpha(Colors.white, 0.9),
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
            ),
            child: Text('STAGE', style: pixel(9, color: Colors.black)),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Row(children: [
              SizedBox(width: 54, child: box('L', 'LEFT')),
              const SizedBox(width: 6),
              Expanded(
                child: Column(children: [
                  SizedBox(height: 34, child: box('V', 'VIP / GOLDEN')),
                  const SizedBox(height: 6),
                  Expanded(child: box('F', 'FLOOR · GA')),
                ]),
              ),
              const SizedBox(width: 6),
              SizedBox(width: 54, child: box('R', 'RIGHT')),
            ]),
          ),
          const SizedBox(height: 6),
          SizedBox(height: 34, child: box('B', 'BACK / UPPER TIER')),
        ]),
      ),
    ]);
  }
}

/// Stage, then stalls, circle and balcony, yours lit up.
class _Tiers extends StatelessWidget {
  const _Tiers({required this.level, required this.color});
  final String level;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final l = level.toLowerCase();
    final on = l.contains('balcony') || l.contains('upper')
        ? 2
        : l.contains('circle') || l.contains('dress') || l.contains('mezz')
            ? 1
            : l.contains('stall') || l.contains('orchestra')
                ? 0
                : -1;
    const names = ['STALLS', 'CIRCLE', 'BALCONY'];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(level.isEmpty ? 'THE HOUSE' : 'YOUR LEVEL · ${level.toUpperCase()}',
          style: pixel(9, color: Pal.muted)),
      const SizedBox(height: 10),
      Container(
        height: 26,
        margin: const EdgeInsets.symmetric(horizontal: 40),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: alpha(Colors.white, 0.9),
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(40)),
        ),
        child: Text('STAGE', style: pixel(9, color: Colors.black)),
      ),
      const SizedBox(height: 8),
      for (var i = 0; i < 3; i++)
        Container(
          height: 34,
          margin: EdgeInsets.fromLTRB(10.0 * i, 0, 10.0 * i, 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on == i ? color : Pal.surface2,
            borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(30), top: Radius.circular(i == 0 ? 4 : 30)),
            boxShadow: on == i ? [BoxShadow(color: alpha(color, 0.5), blurRadius: 14)] : null,
          ),
          child: Text(on == i ? 'YOU · ${names[i]}' : names[i],
              style: pixel(8, color: on == i ? onColor(color) : Pal.muted)),
        ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// A checklist from a list of lines (rides to do, stands to see).
// ---------------------------------------------------------------------------

class PlanChecklist extends StatelessWidget {
  const PlanChecklist({super.key, required this.store, required this.card});
  final Store store;
  final CardItem card;

  @override
  Widget build(BuildContext context) {
    final items = card
        .s('plan')
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (items.isEmpty) return const SizedBox.shrink();
    final done = (card.data['done'] is List)
        ? (card.data['done'] as List).map((e) => e.toString()).toSet()
        : <String>{};
    final col = card.main;
    return Panel(
      title: ticketKindOf(card).id == 'park'
          ? 'RIDES · ${done.length}/${items.length}'
          : 'TO SEE · ${done.length}/${items.length}',
      child: Column(children: [
        for (final it in items)
          InkWell(
            onTap: () {
              buzz('tick');
              store.update(card, (x) {
                final d = (x.data['done'] is List)
                    ? (x.data['done'] as List).map((e) => e.toString()).toSet()
                    : <String>{};
                if (!d.add(it)) d.remove(it);
                x.data['done'] = d.toList();
              });
            },
            child: Container(
              constraints: const BoxConstraints(minHeight: 46),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pal.line))),
              child: Row(children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: done.contains(it) ? col : Colors.transparent,
                    border: Border.all(color: done.contains(it) ? col : Pal.muted, width: 2),
                  ),
                  child: done.contains(it)
                      ? Icon(Icons.check_rounded, size: 14, color: onColor(col))
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(it,
                      style: ui(16,
                          weight: FontWeight.w600,
                          color: done.contains(it) ? Pal.muted : Colors.white)),
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Pixel art for each kind of ticket (16x16). 'a' cells use the accent colour.
// ---------------------------------------------------------------------------

const kindArt = <String, List<String>>{
  'movie': [
    '................',
    '.##############.',
    '.#.##.##.##.##..',
    '.##############.',
    '................',
    '.##############.',
    '.#............#.',
    '.#.aaaaaaaaaa.#.',
    '.#............#.',
    '.#.aaaaaa.....#.',
    '.#............#.',
    '.#.aaaaaaaa...#.',
    '.#............#.',
    '.##############.',
    '................',
    '................',
  ],
  'concert': [
    '................',
    '.......########.',
    '.......########.',
    '.......#......#.',
    '.......#......#.',
    '.......#......#.',
    '.......#......#.',
    '.......#......#.',
    '.......#......#.',
    '....####...####.',
    '...#####..#####.',
    '...#####..#####.',
    '....###....###..',
    '................',
    '..a..........a..',
    '................',
  ],
  'sport': [
    '................',
    '.....######.....',
    '...##..##..##...',
    '..#...####...#..',
    '..#..######..#..',
    '.##...####...##.',
    '.#..#......#..#.',
    '.#.###....###.#.',
    '.#.###....###.#.',
    '.#..#......#..#.',
    '.##...####...##.',
    '..#..######..#..',
    '..#...####...#..',
    '...##..##..##...',
    '.....######.....',
    '................',
  ],
  'theatre': [
    '................',
    '..############..',
    '..#..........#..',
    '..#.###..###.#..',
    '..#.#a#..#a#.#..',
    '..#.###..###.#..',
    '..#..........#..',
    '..#....##....#..',
    '..#..........#..',
    '...#.#....#.#...',
    '...#..####..#...',
    '....#......#....',
    '.....######.....',
    '................',
    '................',
    '................',
  ],
  'event': [
    '................',
    '.......##.......',
    '.......##.......',
    '......####......',
    '......####......',
    '.######aa######.',
    '..############..',
    '...##########...',
    '....########....',
    '....########....',
    '...####..####...',
    '...###....###...',
    '..##........##..',
    '................',
    '................',
    '................',
  ],
  'park': [
    '................',
    '......####......',
    '....##.##.##....',
    '...#...##...#...',
    '..#.#..##..#.#..',
    '..#..#.##.#..#..',
    '.#....####....#.',
    '.#######aa#####.',
    '.#....####....#.',
    '..#..#.##.#..#..',
    '..#.#..##..#.#..',
    '...#..####..#...',
    '....##.##.##....',
    '......#..#......',
    '.....#....#.....',
    '....########....',
  ],
};

List<String> ticketArt(CardItem c) => kindArt[ticketKindOf(c).id] ?? kindArt['movie']!;

/// Your own icon (drawn or from a picture) if the ticket has one, otherwise
/// the pixel art for its kind.
Widget ticketIcon(CardItem c, double size, Color ink) {
  if (hasOwnIcon(c)) return CardChip.of(c, size: size);
  return PixelArt(ticketArt(c), size: size, ink: ink, accent: ink);
}
