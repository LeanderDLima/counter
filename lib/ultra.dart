import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'add_card.dart';
import 'card_view.dart';
import 'extras.dart';
import 'seats.dart';
import 'store.dart';
import 'summary.dart';
import 'theme.dart';
import 'widgets.dart';
import 'platform.dart';

/// ULTRA MINIMAL: black and white, terminal type, only what you need at the
/// counter. No colour, no gradients, no animation.
const _w = Colors.white;
const _b = Colors.black;
const _g = Color(0xFF8A8A8A);

TextStyle _t(double size, {Color color = _w}) => mono(size, color: color, height: 1.1);

class UltraShell extends StatefulWidget {
  const UltraShell({super.key, required this.store});
  final Store store;

  @override
  State<UltraShell> createState() => _UltraShellState();
}

class _UltraShellState extends State<UltraShell> {
  final _q = TextEditingController();
  Timer? _clock;

  Store get store => widget.store;

  @override
  void initState() {
    super.initState();
    _tickOnTheMinute();
  }

  // The clock shows hours and minutes, so it only redraws when the minute
  // changes. In between, nothing on screen moves and the display can idle
  // at its lowest refresh rate. Touches still redraw instantly.
  void _tickOnTheMinute() {
    final now = DateTime.now();
    final next = DateTime(now.year, now.month, now.day, now.hour, now.minute + 1);
    _clock = Timer(next.difference(now), () {
      if (!mounted) return;
      setState(() {});
      _tickOnTheMinute();
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    _q.dispose();
    super.dispose();
  }

  List<CardItem> _list() {
    final q = _q.text.trim().toLowerCase();
    final l = [
      ...store.upcomingTickets,
      ...store.sortedByUse(store.activeCards),
    ];
    if (q.isEmpty) return l;
    return l.where((c) => '${c.name} ${c.note} ${c.code}'.toLowerCase().contains(q)).toList();
  }

  Widget _btn(String label, VoidCallback onTap, {bool solid = false}) => InkWell(
        onTap: () {
          buzz('tick');
          onTap();
        },
        child: Container(
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: solid ? _w : _b,
            border: Border.all(color: _w, width: 2),
          ),
          child: Text(label, style: _t(24, color: solid ? _b : _w)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final list = _list();
        return Scaffold(
          backgroundColor: _b,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Text('COUNTER', style: _t(30)),
                  const Spacer(),
                  Text(clockLabel(now), style: _t(26, color: _g)),
                  const SizedBox(width: 12),
                  // a small way out, up top and out of the way of the list
                  InkWell(
                    onTap: () {
                      buzz('tick');
                      if (store.oneBitFromSaver) {
                        store.leaveSaverOneBit();
                      } else {
                        store.put('ultra', false);
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(border: Border.all(color: _w, width: 2)),
                      child: Text('EXIT', style: _t(20)),
                    ),
                  ),
                ]),
                Container(height: 2, color: _w, margin: const EdgeInsets.symmetric(vertical: 10)),
                Expanded(
                  child: list.isEmpty
                      ? Center(child: Text('NOTHING HERE. [ + ADD ]', style: _t(22, color: _g)))
                      : ListView.separated(
                          itemCount: list.length,
                          separatorBuilder: (_, i) =>
                              Container(height: 1, color: const Color(0xFF2A2A2A)),
                          itemBuilder: (context, i) {
                            final c = list[i];
                            return InkWell(
                              onTap: () {
                                buzz('tick');
                                store.markUsed(c);
                                Navigator.of(context).push(MaterialPageRoute<void>(
                                    builder: (_) => UltraCard(store: store, cardId: c.id)));
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                child: Row(children: [
                                  Text(c.data['pinned'] == true ? '* ' : '  ', style: _t(24)),
                                  Expanded(
                                    child: Text(c.name.toUpperCase(),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: _t(26)),
                                  ),
                                  const SizedBox(width: 10),
                                  Flexible(
                                    child: Text(summaryOf(c),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.right,
                                        style: _t(18, color: alertOf(c) != null ? _w : _g)),
                                  ),
                                ]),
                              ),
                            );
                          },
                        ),
                ),
                // search sits at the bottom, under the thumb: tap and type
                Container(height: 2, color: _w, margin: const EdgeInsets.only(top: 6)),
                TextField(
                  controller: _q,
                  // "Open in search": 1-bit opens with the keyboard already up
                  autofocus: store.flag('openSearch'),
                  onChanged: (_) => setState(() {}),
                  // no blinking cursor: it distracts, and on a 1 Hz screen it keeps forcing redraws
                  showCursor: false,
                  style: _t(26),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    filled: false,
                    prefixText: '> ',
                    prefixStyle: _t(26),
                    hintText: 'search_',
                    hintStyle: _t(26, color: _g),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
                // while typing, the keyboard takes the buttons' place so the bar rests on it
                if (MediaQuery.of(context).viewInsets.bottom == 0) ...[
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(child: _btn('[ + ADD ]', () => openAddCard(context, store), solid: true)),
                    const SizedBox(width: 8),
                    Expanded(child: _btn('[ SCAN ]', () => openAddCard(context, store, scan: true))),
                  ]),
                ],
              ]),
            ),
          ),
        );
      },
    );
  }
}

class UltraCard extends StatefulWidget {
  const UltraCard({super.key, required this.store, required this.cardId});
  final Store store;
  final String cardId;

  @override
  State<UltraCard> createState() => _UltraCardState();
}

class _UltraCardState extends State<UltraCard> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    setCounterScreen(
        bright: widget.store.flag('brightness'), awake: widget.store.flag('awake'));
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    setCounterScreen(bright: false, awake: false);
    super.dispose();
  }

  Widget _act(String label, VoidCallback onTap) => Expanded(
        child: InkWell(
          onTap: () {
            buzz('click');
            onTap();
          },
          child: Container(
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(border: Border.all(color: _w, width: 2)),
            child: Text(label, style: _t(24)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final c = store.byId(widget.cardId);
        if (c == null) return const Scaffold(backgroundColor: _b);
        final actions = <Widget>[];
        switch (c.type) {
          case 'stamps':
            actions.add(_act('[ +1 STAMP ]', () => store.update(c, (x) {
                  final t = x.n('total', 10).toInt();
                  final s = x.n('stamps').toInt();
                  if (s >= t) {
                    x.data['stamps'] = 0;
                    x.data['redeemed'] = x.n('redeemed').toInt() + 1;
                  } else {
                    x.data['stamps'] = s + 1;
                    logStamp(x);
                  }
                })));
            break;
          case 'points':
            actions.add(_act('[ + POINTS ]', () async {
              final v = await numberDialog(context, 'ADD POINTS', '120');
              if (v != null) store.update(c, (x) => x.data['points'] = x.n('points') + v.round());
            }));
            break;
          case 'gift':
            actions.add(_act('[ SPENT ]', () async {
              final v = await numberDialog(context, 'SPENT', '45');
              if (v != null) {
                store.update(c, (x) {
                  final nb = x.n('balance') - v;
                  x.data['balance'] = nb < 0 ? 0 : double.parse(nb.toStringAsFixed(2));
                });
              }
            }));
            break;
        }
        final w = c.date('when');
        final seats = c.type == 'ticket' ? seatListOf(c) : const <String>[];
        return Scaffold(
          backgroundColor: _b,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                InkWell(
                  onTap: () => Navigator.of(context).pop(),
                  child: Text('< BACK', style: _t(24)),
                ),
                const SizedBox(height: 20),
                Text(c.name.toUpperCase(), style: _t(44)),
                Text(summaryOf(c), style: _t(22, color: _g)),
                if (alertOf(c) != null) Text('! ${alertOf(c)}', style: _t(22)),
                const Spacer(),
                if (c.code.isNotEmpty)
                  Container(
                    color: _w,
                    padding: const EdgeInsets.all(12),
                    child: BarcodeView(
                      code: c.code,
                      format: c.format,
                      height: isSquare(c.format) ? 240 : 120,
                      quiet: store.number('quiet').toDouble(),
                      hideNumber: store.flag('hideNumbers'),
                    ),
                  ),
                if (c.type == 'ticket') ...[
                  const SizedBox(height: 14),
                  if (w != null) Text(dateTimeLabel(w), style: _t(26)),
                  if (w != null && w.isAfter(DateTime.now()))
                    Text('T-MINUS ${countdown(w.difference(DateTime.now()))}', style: _t(26, color: _g)),
                  if (seats.isNotEmpty) Text('SEATS ${seats.join(' ')}', style: _t(30)),
                  if (c.s('venue').isNotEmpty) Text(c.s('venue').toUpperCase(), style: _t(22, color: _g)),
                ],
                const Spacer(),
                if (actions.isNotEmpty) Row(children: actions),
              ]),
            ),
          ),
        );
      },
    );
  }
}
