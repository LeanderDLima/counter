import 'package:flutter/material.dart';

import 'faces.dart';
import 'pixel.dart';
import 'store.dart';
import 'summary.dart';
import 'theme.dart';
import 'types.dart';
import 'widgets.dart';

/// The card number as it would be embossed on plastic: last 8, in fours.
String embossedOf(CardItem c) {
  final d = c.code.replaceAll(RegExp(r'\s'), '');
  if (d.isEmpty) return '';
  final tail = d.length > 8 ? d.substring(d.length - 8) : d;
  final groups = <String>[];
  for (var i = 0; i < tail.length; i += 4) {
    final end = i + 4 < tail.length ? i + 4 : tail.length;
    groups.add(tail.substring(i, end));
  }
  return '${d.length > 8 ? '•••• ' : ''}${groups.join(' ')}';
}

/// The front of a card, the same everywhere it shows: the card page and the
/// Cards list draw this one widget, so they can't drift apart.
///
/// Sizes are set for a card about 360 wide and scale with the real width.
class CardFace extends StatelessWidget {
  const CardFace({
    super.key,
    required this.card,
    required this.store,
    this.showIcon = true,
    this.label,
    this.animate,
    this.shadow = true,
  });

  final CardItem card;
  final Store store;

  /// The logo (or type icon) in the top right. Off in the Cards list: you see
  /// it when you open the card.
  final bool showIcon;

  /// Replaces the tag in the top left (the Cards stack puts the name there,
  /// since that's the only part of a tucked-in card you can see).
  final String? label;

  final bool? animate;

  /// The coloured glow under the card (the card page has room for it).
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final c = card;
    final t = typeOf(c.type);
    final fg = faceInk(c);
    final made = DateTime.fromMillisecondsSinceEpoch(c.created);
    final hide = store.flag('hideNumbers');
    final emb = embossedOf(c);

    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth.isFinite ? box.maxWidth : 360.0;
      final s = (w / 360).clamp(0.6, 1.4);
      // raised digits: a light edge on top, a shadow under, like embossed plastic
      TextStyle emboss(double size) => mono(size * s, color: alpha(fg, 0.92)).copyWith(
            letterSpacing: 2,
            shadows: [
              Shadow(color: alpha(Colors.white, 0.45), offset: const Offset(-0.6, -0.8)),
              Shadow(color: alpha(Colors.black, 0.55), offset: const Offset(0.8, 1.1), blurRadius: 0.6),
            ],
          );
      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(cornerOf(c, 16)),
          // a crisp card edge: dark outline, like a real card against a table
          border: Border.all(color: alpha(Colors.black, 0.65), width: 1.5),
          boxShadow: shadow
              ? [BoxShadow(color: alpha(c.main, 0.3), blurRadius: 50, offset: const Offset(0, 20))]
              : null,
        ),
        child: AspectRatio(
          aspectRatio: 1.586, // a real card: 85.6 x 54 mm
          child: CardSurface(
            card: c,
            store: store,
            radius: cornerOf(c, 15),
            animate: animate,
            child: Stack(children: [
              // glossy plastic: a soft diagonal shine and a lit top edge
              if (store.flag('gloss'))
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(cornerOf(c, 15)),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          stops: const [0, 0.35, 0.36, 1],
                          colors: [
                            alpha(Colors.white, 0.16),
                            alpha(Colors.white, 0.04),
                            Colors.transparent,
                            alpha(Colors.black, 0.12)
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              // the light rim just inside the edge, brightest along the top. Painted as a
              // rounded line: a border with four different colours can't be rounded,
              // so it came out square and cut the card's corners
              if (store.flag('gloss'))
                Positioned.fill(
                  child: IgnorePointer(child: CustomPaint(painter: _RimPainter(cornerOf(c, 15)))),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(20 * s, 18 * s, 20 * s, 16 * s),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Tag(label ?? store.labelOf(c, t.label),
                              color: alpha(Colors.black, 0.35), fg: Colors.white),
                          const Spacer(),
                          Text(c.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: nameStyle(c, 40 * s, nameInk(c))),
                          SizedBox(height: 6 * s),
                          Text(summaryOf(c),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: pixel(9, color: fg)),
                          if (emb.isNotEmpty && store.flag('emboss')) ...[
                            SizedBox(height: 10 * s),
                            Row(children: [
                              Expanded(
                                child: Text(hide ? '•••• ••••' : emb,
                                    maxLines: 1, overflow: TextOverflow.clip, style: emboss(22)),
                              ),
                              Text(
                                  'MEMBER SINCE\n${two(made.month)}/${(made.year % 100).toString().padLeft(2, '0')}',
                                  textAlign: TextAlign.right,
                                  style: pixel(6, color: alpha(fg, 0.7), height: 1.4)),
                            ]),
                          ],
                        ],
                      ),
                    ),
                    if (showIcon && store.flag('faceLogo') && c.data['hideLogo'] != true)
                      Align(
                        alignment: Alignment.topRight,
                        child: hasOwnIcon(c)
                            ? CardChip.of(c, size: 64 * s)
                            : PixelArt(t.art, size: 56 * s, ink: fg, accent: fg),
                      ),
                  ],
                ),
              ),
            ]),
          ),
        ),
      );
    });
  }
}


class _RimPainter extends CustomPainter {
  _RimPainter(this.radius);
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [alpha(Colors.white, 0.45), alpha(Colors.white, 0.16), alpha(Colors.black, 0.3)],
        stops: const [0, 0.5, 1],
      ).createShader(rect);
    canvas.drawRRect(RRect.fromRectAndRadius(rect.deflate(1), Radius.circular(radius - 1 < 0 ? 0 : radius - 1)), p);
  }

  @override
  bool shouldRepaint(_RimPainter old) => old.radius != radius;
}
