import 'dart:async';

import 'package:flutter/material.dart';

import 'add_card.dart';
import 'card_view.dart';
import 'pixel.dart';
import 'calendar.dart';
import 'faces.dart';
import 'material.dart';
import 'perf.dart';
import 'seats.dart';
import 'store.dart';
import 'theme.dart';
import 'types.dart';
import 'widgets.dart';

class TicketsPage extends StatefulWidget {
  const TicketsPage({super.key, required this.store});
  final Store store;

  @override
  State<TicketsPage> createState() => _TicketsPageState();
}

/// Ticks once a second while a countdown is showing seconds.
final _secondHand = ValueNotifier<int>(0);

class _TicketsPageState extends State<TicketsPage> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || widget.store.upcomingTickets.isEmpty || !Perf.visible(context)) return;
      if (Perf.shouldTick(t.tick, widget.store.upcomingTickets.map((c) => c.date('when')))) {
        // only the countdown digits redraw; the page and its stubs stay put
        _secondHand.value++;
      }
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ShownBuilder(
      listenable: store,
      builder: (context, _) {
        final up = store.upcomingTickets;
        final past = store.pastTickets;
        return SafeArea(
          bottom: false,
          child: ListView(
            // a screen or so ahead: stubs are drawn into their pictures just
            // before they scroll in, a few at a time, instead of every stub at
            // once when the tab opens (which is what made it stutter)
            cacheExtent: 900,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 30),
            children: [
              Row(children: [
                Expanded(
                  child: Text('Tickets',
                      style: ui(34,
                          weight: FontWeight.w800,
                          color: Colors.white,
                          spacing: -1)),
                ),
                IconButton(
                  tooltip: 'Add a ticket',
                  onPressed: () => openAddCard(context, store, type: 'ticket'),
                  icon: PixelArt(iconPlus, size: 20, ink: Pal.ink),
                ),
              ]),
              Text('Cinema, concerts, events. They file themselves away after.',
                  style: ui(15, color: Pal.muted)),
              const SizedBox(height: 18),
              CalendarStrip(store: store),
              if (up.isEmpty && past.isEmpty)
                _empty(context, store)
              else ...[
                if (up.isNotEmpty) ...[
                  Text('UP NEXT', style: pixel(10, color: Pal.muted)),
                  const SizedBox(height: 10),
                  for (final c in up)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _Stub(store: store, c: c),
                    ),
                ],
                if (past.isEmpty) ...[
                  const SizedBox(height: 10),
                  Text('KEPT FOR GOOD · 0', style: pixel(10, color: Pal.muted)),
                  const SizedBox(height: 6),
                  Text('> NOTHING TORN YET.', style: mono(20, color: Pal.faint)),
                ],
                if (past.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: Text('KEPT FOR GOOD · ${past.length}', style: pixel(10, color: Pal.muted))),
                    GestureDetector(
                      onTap: () => store.put('scrapbook', !store.flag('scrapbook')),
                      child: Text(store.flag('scrapbook') ? 'LIST' : 'SCRAPBOOK',
                          style: pixel(9, color: store.tint)),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  // a page of kraft paper with the stubs taped in, two to a row.
                  // Each row is its own piece of the list, so only the rows near
                  // the screen are built and drawn, however many tickets you keep
                  if (store.flag('scrapbook'))
                    for (var r = 0; r < (past.length + 1) ~/ 2; r++)
                      RepaintBoundary(
                        child: ClipRRect(
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(r == 0 ? 18 : 0),
                            bottom: Radius.circular(r == (past.length + 1) ~/ 2 - 1 ? 18 : 0),
                          ),
                          child: Stack(children: [
                            // the paper and its grain, drawn once per row and kept
                            const Positioned.fill(
                              child: IgnorePointer(
                                child: Stack(fit: StackFit.expand, children: [
                                  ColoredBox(color: Color(0xFF2A2520)),
                                  TextureLayer('grain'),
                                ]),
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                  14, r == 0 ? 12 : 9, 14, r == (past.length + 1) ~/ 2 - 1 ? 16 : 9),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                if (r == 0) ...[
                                  Text('NOTHING HERE CAN BE CHANGED · EACH ONE IS KEPT AS IT WAS',
                                      style: pixel(7, color: const Color(0xFFB9AE9C))),
                                  const SizedBox(height: 12),
                                ],
                                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  for (var i = r * 2; i < r * 2 + 2 && i < past.length; i++) ...[
                                    if (i.isOdd) const SizedBox(width: 14),
                                    _MiniStub(store: store, c: past[i], tilt: (i % 3 - 1) * 0.04),
                                  ],
                                ]),
                              ]),
                            ),
                          ]),
                        ),
                      ),
                  if (!store.flag('scrapbook'))
                  for (final c in past)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Pressable(
                        onTap: () => openCard(context, store, c),
                        child: Opacity(
                          opacity: 0.6,
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Pal.surface,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Row(children: [
                              CardChip.of(c, size: 42),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(c.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: ui(16, weight: FontWeight.w700)),
                                    if (c.date('when') != null)
                                      Text(dateTimeLabel(c.date('when')!),
                                          style: pixel(8, color: Pal.muted)),
                                  ],
                                ),
                              ),
                            ]),
                          ),
                        ),
                      ),
                    ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _empty(BuildContext context, Store store) {
    return Column(children: [
      const SizedBox(height: 30),
      PixelArt(kindArt["movie"]!, size: 140, ink: Pal.ink, accent: store.tint),
      const SizedBox(height: 16),
      Text('No tickets on file.',
          style: ui(24, weight: FontWeight.w800, color: Colors.white)),
      const SizedBox(height: 6),
      Text('Add one and COUNTER counts down to it, keeps your seats, and files the stub in your scrapbook after.',
          textAlign: TextAlign.center,
          style: ui(15, color: Pal.muted, height: 1.4)),
      const SizedBox(height: 20),
      BigButton(
          label: 'Add a ticket',
          color: store.tint,
          onPressed: () => openAddCard(context, store, type: 'ticket')),
    ]);
  }
}

/// A ticket stub: gradient face, perforation, countdown.
class _Stub extends StatelessWidget {
  const _Stub({required this.store, required this.c});
  final Store store;
  final CardItem c;

  @override
  Widget build(BuildContext context) {
    final w = c.date('when');
    final d = w?.difference(DateTime.now());
    final fg = subInk(c);
    String bigNow() {
      final d = w?.difference(DateTime.now());
      return d == null
          ? '--:--:--'
          : d.isNegative
              ? 'ON NOW'
              : d.inHours >= 48
                  ? '${d.inDays} DAYS'
                  : countdown(d);
    }

    return Pressable(
      onTap: () => openCard(context, store, c),
      // the whole stub, cut-outs and all, is drawn once as a picture and never
      // retaken for the clock: the countdown digits are drawn live on top
      child: Stack(children: [
      StillPicture(
      key: ValueKey('${c.id}|${cardSig(c)}|${d != null && d.isNegative}'),
      child: ClipPath(
      clipper: TicketClipper(notchY: 157, radius: cornerOf(c, 24), notch: 9),
      child: Column(children: [
        SizedBox(
          height: 150,
          // the card's own face: picture, finish, edition and stickers, same as everywhere else
          child: CardSurface(
            card: c,
            store: store,
            radius: 0,
            // still, like the wallet's cards: a shimmer here would retake the
            // stub's picture every frame. It moves on the ticket's own page.
            animate: false,
            // rounded on top like the stub, so a glass rim follows the corner
            corners: BorderRadius.vertical(top: Radius.circular(cornerOf(c, 24))),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Tag(store.labelOf(c, ticketKindOf(c).label),
                          color: alpha(Colors.black, 0.35), fg: Colors.white),
                      const Spacer(),
                      Text(c.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: nameStyle(c, 24, nameInk(c))),
                      const SizedBox(height: 4),
                      Text(
                          [
                            if (c.s('venue').isNotEmpty) c.s('venue'),
                            if (c.s('seats').isNotEmpty) c.s('seats'),
                          ].join(' · ').toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: pixel(8, color: fg)),
                    ],
                  ),
                ),
                if (showsLogo(c)) ticketIcon(c, 64, fg),
              ]),
            ),
          ),
        ),
        // perforation (the holes are cut out by the clipper)
        Container(
          height: 14,
          color: Pal.surface,
          child: Row(children: [
            const SizedBox(width: 16),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: List.generate(
                    (box.maxWidth / 10).floor(),
                    (_) => Container(width: 5, height: 2, color: Pal.line),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
          ]),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          color: Pal.surface,
          child: Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d != null && d.isNegative ? 'STARTED' : 'STARTS IN',
                      style: pixel(9, color: c.main)),
                  const SizedBox(height: 2),
                  // room for the live digits laid on top
                  Text('0', style: mono(44, color: Colors.transparent)),
                ],
              ),
            ),
            if (w != null)
              Text(dateTimeLabel(w),
                  textAlign: TextAlign.right, style: pixel(9, color: Pal.muted)),
          ]),
        ),
      ]),
      ),
      ),
      Positioned(
        left: 16,
        bottom: 14,
        child: IgnorePointer(
          child: ValueListenableBuilder<int>(
            valueListenable: _secondHand,
            builder: (context, _, __) => Text(bigNow(), style: mono(44, color: Colors.white)),
          ),
        ),
      ),
      ]),
    );
  }
}


/// A small kept stub for the scrapbook, slightly askew like it was taped in:
/// halftone print on top, a perforated tear, grainy paper, a punched hole,
/// a USED stamp and your note in pen.
class _MiniStub extends StatelessWidget {
  const _MiniStub({required this.store, required this.c, required this.tilt});
  final Store store;
  final CardItem c;
  final double tilt;

  @override
  Widget build(BuildContext context) {
    final w = c.date('when');
    final fg = subInk(c);
    const paper = Color(0xFFFBF3E4);
    const ink = Color(0xFF2B4C9B); // biro blue
    const red = Color(0xFFC8423A);
    final note = c.s('memory').isNotEmpty ? c.s('memory') : c.note.trim().split('\n').first;
    final drawn = memoryDrawOf(c);
    final seats = seatListOf(c).isEmpty ? c.s('venue') : seatListOf(c).join(' ');
    return Transform.rotate(
      angle: tilt,
      child: Pressable(
        onTap: () => openCard(context, store, c),
        child: SizedBox(
          width: (MediaQuery.of(context).size.width - 78) / 2,
          height: 168,
          // a kept stub never changes, so it's one picture
          child: StillPicture(
          key: ValueKey('${c.id}|${cardSig(c)}'),
          child: ClipPath(
            clipper: TicketClipper(notchY: 104, radius: cornerOf(c, 16), notch: 7),
            child: Column(children: [
              SizedBox(
                height: 104,
                child: Stack(fit: StackFit.expand, children: [
                  CardSurface(
                    card: c,
                    store: store,
                    radius: 0,
                    corners: BorderRadius.vertical(top: Radius.circular(cornerOf(c, 16))),
                    animate: false,
                    decor: false,
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          ticketIcon(c, 22, fg),
                          const Spacer(),
                          // printed label
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            color: alpha(Colors.black, 0.35),
                            child: Text(ticketKindOf(c).label.toUpperCase(), style: pixel(6, color: Colors.white)),
                          ),
                        ]),
                        const Spacer(),
                        Text(c.name.toUpperCase(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: mono(21, color: fg, height: 0.95)),
                      ]),
                    ),
                  ),
                  // printed in halftone, like a real ticket
                  const TextureLayer('halftone'),
                ]),
              ),
              Expanded(
                child: Stack(fit: StackFit.expand, children: [
                  const ColoredBox(color: paper),
                  const TextureLayer('grain'),
                  // the tear: a dotted perforation along the top
                  Positioned(
                    left: 10,
                    right: 10,
                    top: 0,
                    child: LayoutBuilder(
                      builder: (context, box) => Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: List.generate(
                            (box.maxWidth / 7).floor(), (_) => Container(width: 3, height: 2, color: const Color(0xFFD9CDB8))),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(w == null ? '' : dateLabel(w).toUpperCase(), style: pixel(7, color: Colors.black)),
                      const SizedBox(height: 2),
                      Text(seats,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: pixel(7, color: const Color(0xFF6F6B66))),
                      const SizedBox(height: 2),
                      // the small print: which ticket of the year, how many it let in
                      Text(ticketFinePrint(store, c, opened: false),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: pixel(5, color: const Color(0xFF8C867E))),
                      const Spacer(),
                      // your line in pen, drawn or written; or the printed fine print
                      Padding(
                        padding: const EdgeInsets.only(right: 44),
                        child: drawn.isNotEmpty
                            ? Transform.rotate(
                                angle: -0.04,
                                child: CustomPaint(size: const Size(64, 20), painter: SignaturePainter(drawn, color: ink)))
                            : note.isNotEmpty
                                ? Text(note,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: mono(15, color: ink, height: 1))
                                : Text('VOID AFTER USE · NO RE-ENTRY',
                                    maxLines: 1,
                                    style: pixel(5, color: const Color(0xFF8C867E))),
                      ),
                    ]),
                  ),
                  // punched by the usher
                  // a real hole: the scrapbook page shows through, the paper's
                  // cut edge catches the light and a shadow falls inside
                  const Positioned(
                    right: 9,
                    top: 9,
                    child: CustomPaint(size: Size(13, 13), painter: _PunchHole()),
                  ),
                  // the USED stamp, a little crooked
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: Transform.rotate(
                      angle: -0.22,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(border: Border.all(color: alpha(red, 0.75), width: 1.2)),
                        child: Text('USED', style: pixel(7, color: alpha(red, 0.8))),
                      ),
                    ),
                  ),
                ]),
              ),
            ]),
          ),
          ),
        ),
      ),
    );
  }
}


/// A hole punched through the stub: the kraft page seen through it, a shadow
/// inside from the paper's thickness, and a pale cut edge on the far side.
class _PunchHole extends CustomPainter {
  const _PunchHole();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    // the cut edge of the paper, a hair larger than the hole
    canvas.drawCircle(c.translate(0.4, 0.6), r, Paint()..color = const Color(0xFFE3D6BF));
    // the page underneath
    canvas.drawCircle(c, r - 0.6, Paint()..color = const Color(0xFF2A2520));
    // the paper's own shadow inside the hole, heavier towards the top left
    canvas.drawCircle(
      c,
      r - 0.6,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.55, -0.6),
          radius: 1.0,
          colors: const [Color(0x00000000), Color(0x00000000), Color(0x99000000)],
          stops: const [0, 0.45, 1],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    // a fleck of grain from the page
    canvas.drawCircle(c.translate(1.5, 1.2), 0.7, Paint()..color = const Color(0x33FFFFFF));
  }

  @override
  bool shouldRepaint(covariant _PunchHole old) => false;
}
