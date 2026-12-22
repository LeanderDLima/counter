import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as dui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'faces.dart';
import 'pixel.dart';
import 'platform.dart';
import 'seats.dart';
import 'store.dart';
import 'theme.dart';
import 'today.dart' show paperOf;
import 'widgets.dart';

// ---------------------------------------------------------------------------
// Share as a picture. Drawn on the phone from the same card you dressed up, so
// it looks like yours. A ticket's barcode, its number and the booking
// reference are never drawn: anyone could walk in with them.
// ---------------------------------------------------------------------------

/// What's switched on, and whether the picture is square.
class PicOptions {
  const PicOptions(this.on, this.square);
  final Set<String> on;
  final bool square;
  bool has(String k) => on.contains(k);
}

/// One look of a picture.
class PicStyle {
  const PicStyle(this.name, this.build);
  final String name;

  /// Draws it at its own size, [picW] wide.
  final Widget Function(PicOptions o) build;
}

const picW = 360.0;

class PicturePage extends StatefulWidget {
  const PicturePage({
    super.key,
    required this.store,
    required this.styles,
    required this.fileName,
    this.toggles = const [],
    this.shapes = false,
  });
  final Store store;
  final List<PicStyle> styles;
  final String fileName;

  /// (id, label, on to start with)
  final List<(String, String, bool)> toggles;

  /// Offer tall (stories) and square (chats).
  final bool shapes;

  @override
  State<PicturePage> createState() => _PicturePageState();
}

class _PicturePageState extends State<PicturePage> {
  late final _on = {for (final t in widget.toggles) if (t.$3) t.$1};
  late final _keys = [for (final _ in widget.styles) GlobalKey()];
  final _pages = PageController(viewportFraction: 0.86);
  int _i = 0;
  bool _square = false;
  bool _busy = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<Uint8List?> _png() async {
    final b = _keys[_i].currentContext?.findRenderObject();
    if (b is! RenderRepaintBoundary) return null;
    // 1080 wide, which is what stories and chats show
    final img = await b.toImage(pixelRatio: 1080 / picW);
    final data = await img.toByteData(format: dui.ImageByteFormat.png);
    img.dispose();
    return data?.buffer.asUint8List();
  }

  Future<void> _go(Future<void> Function(Uint8List png, String name) use) async {
    if (_busy) return;
    setState(() => _busy = true);
    buzz('click');
    try {
      final png = await _png();
      final safe = widget.fileName.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim();
      if (png != null) await use(png, 'COUNTER ${safe.isEmpty ? 'picture' : safe}.png');
    } catch (_) {
      if (mounted) say(context, '> COULDN\'T MAKE THE PICTURE. TRY AGAIN.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _share() => _go((png, name) async {
        final f = File('${(await getTemporaryDirectory()).path}/$name');
        await f.writeAsBytes(png);
        await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'image/png')]));
      });

  Future<void> _save() => _go((png, name) async {
        final uri = await FilePicker.saveFile(fileName: name, bytes: png);
        if (uri != null && mounted) say(context, '> PICTURE SAVED.');
      });

  Widget _pill(String label, bool on, VoidCallback onTap, {bool check = false}) {
    final fg = on ? onColor(widget.store.tint) : Pal.ink;
    return Semantics(
      button: true,
      selected: on,
      child: Pressable(
        onTap: () {
          buzz('tick');
          onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: on ? widget.store.tint : Pal.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: on ? widget.store.tint : Pal.line),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (check) ...[
              Icon(on ? Icons.check_rounded : Icons.add_rounded, size: 14, color: fg),
              const SizedBox(width: 6),
            ],
            Text(label, style: pixel(9, color: fg)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = PicOptions(_on, _square);
    return Scaffold(
      backgroundColor: Pal.bg,
      appBar: AppBar(backgroundColor: Pal.bg, title: Text('SHARE AS A PICTURE', style: pixel(12))),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: PageView(
              controller: _pages,
              onPageChanged: (i) => setState(() => _i = i),
              children: [
                for (final (i, s) in widget.styles.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    child: FittedBox(
                      child: RepaintBoundary(
                        key: _keys[i],
                        // the picture is the same on every phone, whatever the text size
                        child: MediaQuery.withNoTextScaling(
                          child: SizedBox(width: picW, child: s.build(o)),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Column(children: [
              Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                if (widget.styles.length > 1)
                  for (final (i, s) in widget.styles.indexed)
                    _pill(s.name, i == _i, () {
                      if (widget.store.flag('motion')) {
                        _pages.animateToPage(i, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
                      } else {
                        _pages.jumpToPage(i);
                      }
                    }),
              ]),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                if (widget.shapes) _pill('SQUARE', _square, () => setState(() => _square = !_square), check: true),
                for (final (id, label, _) in widget.toggles)
                  _pill(label, _on.contains(id),
                      () => setState(() => _on.contains(id) ? _on.remove(id) : _on.add(id)),
                      check: true),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                SizedBox(width: 96, child: SoftButton(label: 'Save', height: 56, onPressed: _busy ? null : _save)),
                const SizedBox(width: 10),
                Expanded(child: BigButton(label: 'Share', height: 56, color: widget.store.tint, onPressed: _share)),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// A ticket as a picture, in three looks.
void openTicketPicture(BuildContext context, Store store, CardItem c) {
  buzz('click');
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ticketPicture(store, c)));
}

Widget ticketPicture(Store store, CardItem c) => PicturePage(
      store: store,
      fileName: c.name,
      shapes: true,
      toggles: [
        if (c.s('venue').isNotEmpty) ('place', 'PLACE', true),
        if (seatListOf(c).isNotEmpty) ('seat', 'SEAT', false),
        ('app', 'COUNTER NAME', true),
      ],
      styles: [
        PicStyle('TICKET', (o) => _TicketPic(store, c, o)),
        PicStyle('POSTER', (o) => _PosterPic(store, c, o)),
        PicStyle('RECEIPT', (o) => _ReceiptPic(store, c, o)),
      ],
    );

String _going(CardItem c) {
  final w = c.date('when');
  return w != null && w.isBefore(DateTime.now()) ? 'I WAS THERE' : 'I\'M GOING';
}

String _day(DateTime d) => '${daysShort[d.weekday - 1]} ${d.day} ${monthsShort[d.month - 1]}'.toUpperCase();

double _tall(PicOptions o) => o.square ? picW : picW * 16 / 9;

/// Your ticket, just as you dressed it, on a dark wash of its own colour.
class _TicketPic extends StatelessWidget {
  const _TicketPic(this.store, this.c, this.o);
  final Store store;
  final CardItem c;
  final PicOptions o;

  @override
  Widget build(BuildContext context) {
    final w = c.date('when');
    final fg = subInk(c);
    final glow = readable(c.main);
    final seats = o.has('seat') ? seatListOf(c).join(' · ') : '';
    final r = cornerOf(c, 24);
    final head = o.square ? 132.0 : 190.0;
    return SizedBox(
      height: _tall(o),
      child: Stack(children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color.lerp(c.main, Colors.black, 0.55)!,
                  Color.lerp(c.second, Colors.black, 0.82)!,
                  const Color(0xFF08070A),
                ],
                stops: const [0, 0.55, 1],
              ),
            ),
          ),
        ),
        const Positioned.fill(child: Dither(opacity: 0.16, cell: 3)),
        Padding(
          padding: EdgeInsets.fromLTRB(26, o.square ? 18 : 34, 26, o.square ? 16 : 30),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_going(c), style: pixel(o.square ? 14 : 20, color: Colors.white)),
            Expanded(
              child: Center(
                child: Transform.rotate(
                  angle: o.square ? -0.035 : -0.06,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(r),
                      boxShadow: [BoxShadow(color: alpha(Colors.black, 0.55), blurRadius: 34, offset: const Offset(0, 18))],
                    ),
                    child: ClipPath(
                      clipper: TicketClipper(notchY: head + 7, radius: r, notch: 9),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        SizedBox(
                          height: head,
                          child: CardSurface(
                            card: c,
                            store: store,
                            radius: 0,
                            animate: false,
                            corners: BorderRadius.vertical(top: Radius.circular(r)),
                            child: Padding(
                              padding: const EdgeInsets.all(18),
                              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Tag(ticketKindOf(c).label, color: alpha(Colors.black, 0.35), fg: Colors.white),
                                    const Spacer(),
                                    Text(c.name,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: nameStyle(c, o.square ? 27 : 32, nameInk(c))),
                                  ]),
                                ),
                                if (showsLogo(c)) ticketIcon(c, o.square ? 52 : 66, fg),
                              ]),
                            ),
                          ),
                        ),
                        Container(
                          height: 14,
                          color: Pal.surface,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            for (var i = 0; i < 27; i++) Container(width: 5, height: 2, color: Pal.faint),
                          ]),
                        ),
                        Container(
                          color: Pal.surface,
                          padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            if (w != null)
                              Row(children: [
                                Expanded(child: Text(_day(w), maxLines: 1, style: mono(30, color: Colors.white, height: 1))),
                                Text(clockLabel(w), style: mono(30, color: glow, height: 1)),
                              ]),
                            if (o.has('place') || seats.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text([if (o.has('place')) c.s('venue'), if (seats.isNotEmpty) seats].join(' · ').toUpperCase(),
                                  maxLines: 2, overflow: TextOverflow.ellipsis, style: pixel(9, color: Pal.muted, height: 1.4)),
                            ],
                          ]),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
            if (o.has('app')) Text('COUNTER', style: pixel(11, color: alpha(Colors.white, 0.6))),
          ]),
        ),
      ]),
    );
  }
}

/// The name broken into at most three lines (more only for very long names),
/// to set it huge. A match breaks before the "vs".
String posterLines(String name) {
  final sides = name.trim().split(RegExp(r'\s+(?=vs?\.?\s)', caseSensitive: false));
  if (sides.length == 2 && sides.every((x) => x.length <= 16)) return sides.join('\n');
  final words = name.trim().split(RegExp(r'\s+'));
  final longest = words.fold<int>(1, (a, w) => math.max(a, w.length));
  for (var wide = longest;; wide++) {
    final lines = <String>[];
    for (final w in words) {
      if (lines.isNotEmpty && lines.last.length + 1 + w.length <= wide) {
        lines.last = '${lines.last} $w';
      } else {
        lines.add(w);
      }
    }
    if (lines.length <= 3 || wide >= 16) return lines.join('\n');
  }
}

/// The whole picture is the ticket's own finish, with the name as big as it goes.
class _PosterPic extends StatelessWidget {
  const _PosterPic(this.store, this.c, this.o);
  final Store store;
  final CardItem c;
  final PicOptions o;

  @override
  Widget build(BuildContext context) {
    final w = c.date('when');
    final ink = nameInk(c), fg = subInk(c);
    final seats = o.has('seat') ? seatListOf(c).join(' · ') : '';
    final pad = o.square ? 20.0 : 28.0;
    return SizedBox(
      height: _tall(o),
      child: CardSurface(
        card: c,
        store: store,
        radius: 0,
        animate: false,
        // stickers are placed for a card's shape; here they'd land on the name
        decor: false,
        child: Padding(
          padding: EdgeInsets.all(pad),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text(_going(c), style: pixel(o.square ? 12 : 15, color: fg))),
              if (showsLogo(c)) ticketIcon(c, o.square ? 40 : 58, fg),
            ]),
            SizedBox(height: o.square ? 8 : 20),
            Expanded(
              child: FittedBox(
                alignment: o.square ? Alignment.centerLeft : Alignment.bottomLeft,
                child: Text(posterLines(c.name), style: nameStyle(c, 60, ink)),
              ),
            ),
            SizedBox(height: o.square ? 10 : 22),
            Container(height: 3, color: fg),
            SizedBox(height: o.square ? 6 : 12),
            if (w != null)
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text('${two(w.day)}.${two(w.month)}', style: mono(o.square ? 56 : 92, color: fg, height: 0.85)),
                  ),
                ),
                Text(clockLabel(w), style: mono(o.square ? 30 : 40, color: fg, height: 0.95)),
              ]),
            if (o.has('place') || seats.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text([if (o.has('place')) c.s('venue'), if (seats.isNotEmpty) seats].join(' · ').toUpperCase(),
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: pixel(o.square ? 9 : 11, color: fg, height: 1.4)),
            ],
            if (o.has('app')) ...[
              SizedBox(height: o.square ? 8 : 16),
              Text('COUNTER', style: pixel(9, color: alpha(fg, 0.7))),
            ],
          ]),
        ),
      ),
    );
  }
}

/// A till receipt for the night, stamped.
class _ReceiptPic extends StatelessWidget {
  const _ReceiptPic(this.store, this.c, this.o);
  final Store store;
  final CardItem c;
  final PicOptions o;

  static const _ink = Color(0xFF16141A);
  static const _faded = Color(0xFF6E685F);

  @override
  Widget build(BuildContext context) {
    final w = c.date('when');
    final admit = math.max(c.n('admit').toInt(), codesOf(c).length > 1 ? codesOf(c).length : 0);
    final rows = <(String, String)>[
      if (w != null) ('Date', _day(w)),
      if (w != null) ('Starts', clockLabel(w)),
      if (o.has('seat')) ('Seat', seatListOf(c).join(' ')),
      if (admit > 1) ('Admit', '$admit'),
    ];
    final paper = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (o.has('app')) Text('COUNTER', textAlign: TextAlign.center, style: pixel(14, color: _ink)),
      Text(ticketKindOf(c).label.toUpperCase(), textAlign: TextAlign.center, style: mono(18, color: _faded)),
      const SizedBox(height: 10),
      Text(c.name.toUpperCase(),
          textAlign: TextAlign.center, maxLines: 4, overflow: TextOverflow.ellipsis, style: mono(44, color: _ink, height: 0.9)),
      const SizedBox(height: 12),
      Text('-' * 60, maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: mono(18, color: _faded)),
      const SizedBox(height: 6),
      for (final (l, r) in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l.toUpperCase(), style: mono(24, color: _faded, height: 1.1)),
            const SizedBox(width: 14),
            Expanded(
              child: Text(r.toUpperCase(),
                  textAlign: TextAlign.right, maxLines: 2, overflow: TextOverflow.ellipsis, style: mono(24, color: _ink, height: 1.1)),
            ),
          ]),
        ),
      if (o.has('place'))
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(c.s('venue').toUpperCase(),
              textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: mono(20, color: _ink, height: 1.1)),
        ),
      const SizedBox(height: 6),
      Text('-' * 60, maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: mono(18, color: _faded)),
      const SizedBox(height: 14),
      Center(
        child: Transform.rotate(
          angle: -0.09,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            decoration: BoxDecoration(border: Border.all(color: const Color(0xFFC2333A), width: 3)),
            child: Text(_going(c), style: mono(34, color: const Color(0xFFC2333A), height: 1)),
          ),
        ),
      ),
    ]);
    return Container(
      height: _tall(o),
      color: Color.lerp(c.main, Colors.black, 0.72),
      padding: EdgeInsets.symmetric(horizontal: o.square ? 20 : 34, vertical: o.square ? 14 : 34),
      // shrinks to fit when there's a lot on it, never runs off
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Transform.rotate(
          angle: 0.022,
          child: SizedBox(
            width: 288,
            child: ClipPath(
              clipper: const TornPaper(),
              child: Container(
                color: paperOf(store),
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 34),
                child: paper,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Paper torn off a till roll, top and bottom.
class TornPaper extends CustomClipper<Path> {
  const TornPaper();

  @override
  Path getClip(Size size) {
    const tooth = 10.0, depth = 7.0;
    final p = Path()..moveTo(0, depth);
    for (var x = 0.0; x < size.width; x += tooth) {
      p.lineTo(x + tooth / 2, 0);
      p.lineTo(math.min(x + tooth, size.width), depth);
    }
    p.lineTo(size.width, size.height - depth);
    for (var x = size.width; x > 0; x -= tooth) {
      p.lineTo(x - tooth / 2, size.height);
      p.lineTo(math.max(x - tooth, 0), size.height - depth);
    }
    p.close();
    return p;
  }

  @override
  bool shouldReclip(covariant TornPaper old) => false;
}
