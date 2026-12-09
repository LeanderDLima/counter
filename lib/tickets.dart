import 'dart:async';

import 'package:flutter/material.dart';

import 'add_card.dart';
import 'card_view.dart';
import 'pixel.dart';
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

class _TicketsPageState extends State<TicketsPage> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && widget.store.upcomingTickets.isNotEmpty) setState(() {});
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
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final up = store.upcomingTickets;
        final past = store.pastTickets;
        return SafeArea(
          bottom: false,
          child: ListView(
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
                if (past.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text('FILED AWAY', style: pixel(10, color: Pal.muted)),
                  const SizedBox(height: 10),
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
                              CardChip(type: 'ticket', a: c.main, b: c.second, size: 42),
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
      PixelArt(cardTypes[5].art, size: 140, ink: Pal.ink, accent: store.accent),
      const SizedBox(height: 16),
      Text('No tickets yet',
          style: ui(24, weight: FontWeight.w800, color: Colors.white)),
      const SizedBox(height: 6),
      Text('Add one and you get a live countdown, your seats, and a stub to show at the door.',
          textAlign: TextAlign.center,
          style: ui(15, color: Pal.muted, height: 1.4)),
      const SizedBox(height: 20),
      BigButton(
          label: 'Add a ticket',
          color: store.accent,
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
    final fg = onColor(c.main);
    final big = d == null
        ? '--:--:--'
        : d.isNegative
            ? 'ON NOW'
            : d.inHours >= 48
                ? '${d.inDays} DAYS'
                : countdown(d);
    return Pressable(
      onTap: () => openCard(context, store, c),
      child: Column(children: [
        SizedBox(
          height: 150,
          child: LiveGradient(
            a: c.main,
            b: c.second,
            pattern: c.s('pattern', 'dots'),
            dither: store.flag('dither'),
            animate: store.flag('motion'),
            borderRadius: 24,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Tag('${store.tagOf(c)} · TICKET',
                          color: alpha(Colors.black, 0.35), fg: Colors.white),
                      const Spacer(),
                      Text(c.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: ui(24,
                              weight: FontWeight.w800, color: fg, height: 1.05)),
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
                PixelArt(cardTypes[5].art, size: 64, ink: fg, accent: fg),
              ]),
            ),
          ),
        ),
        // perforation
        SizedBox(
          height: 14,
          child: Row(children: [
            Container(
                width: 14,
                height: 14,
                decoration: const BoxDecoration(
                    color: Colors.black, shape: BoxShape.circle)),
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
            Container(
                width: 14,
                height: 14,
                decoration: const BoxDecoration(
                    color: Colors.black, shape: BoxShape.circle)),
          ]),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          decoration: BoxDecoration(
            color: Pal.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: alpha(c.main, 0.4)),
          ),
          child: Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d != null && d.isNegative ? 'STARTED' : 'STARTS IN',
                      style: pixel(9, color: c.main)),
                  const SizedBox(height: 2),
                  Text(big, style: mono(44, color: Colors.white)),
                ],
              ),
            ),
            if (w != null)
              Text(dateTimeLabel(w),
                  textAlign: TextAlign.right, style: pixel(9, color: Pal.muted)),
          ]),
        ),
      ]),
    );
  }
}
