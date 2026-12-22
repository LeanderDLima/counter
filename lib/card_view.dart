import 'dart:math' as math;
import 'dart:async';
import 'dart:convert';
import 'dart:ui' as dui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:android_intent_plus/android_intent.dart';
import 'package:share_plus/share_plus.dart';

import 'add_card.dart';
import 'card_face.dart';
import 'files.dart';
import 'sounds.dart';
import 'stamps.dart';
import 'seats.dart';
import 'sharepic.dart';
import 'editions.dart' show TiltScope;
import 'extras.dart';
import 'faces.dart';
import 'material.dart' show TextureLayer;
import 'fields.dart';
import 'perf.dart';
import 'reminders.dart';
import 'platform.dart';
import 'fullscreen.dart';
import 'store.dart';
import 'summary.dart';
import 'theme.dart';
import 'types.dart';
import 'widgets.dart';

/// Talks to MainActivity: brightness up and screen awake while a barcode
/// is showing, back to normal when you leave.
const _screen = MethodChannel('counter/screen');

Future<void> setCounterScreen(
    {required bool bright, required bool awake, bool dim = false, double? level}) async {
  try {
    await _screen.invokeMethod<void>('counterMode', <String, Object>{
      'bright': bright,
      'awake': awake,
      'dim': dim,
      if (level != null) 'level': level,
    });
  } catch (_) {}
}

/// Ticket timing, worked out on the phone from the date and runtime.
class ShowTimes {
  ShowTimes(CardItem c)
      : start = c.date('when'),
        runtime = Duration(
            minutes: c.n('runtime', c.type == 'ticket' ? ticketKindOf(c).runtime : 150).toInt()),
        doorsBefore = Duration(
            minutes: c.n('doors', c.type == 'ticket' ? ticketKindOf(c).doors : 30).toInt());
  final DateTime? start;
  final Duration runtime;
  final Duration doorsBefore;
  DateTime? get doors => start?.subtract(doorsBefore);
  DateTime? get end => start?.add(runtime);

  /// 0 awaiting doors, 1 doors open, 2 on now, 3 ended
  int stage(DateTime now) {
    if (start == null) return 0;
    if (now.isBefore(doors!)) return 0;
    if (now.isBefore(start!)) return 1;
    if (now.isBefore(end!)) return 2;
    return 3;
  }
}

/// Opens a card with a soft zoom, fade and blur.
Future<void> openCard(BuildContext context, Store store, CardItem c) {
  final motion = store.flag('motion');
  sfx('open');
  return Navigator.of(context).push(PageRouteBuilder<void>(
    transitionDuration: Duration(milliseconds: motion ? 420 : 0),
    reverseTransitionDuration: Duration(milliseconds: motion ? 300 : 0),
    pageBuilder: (context, a, b) => CardView(store: store, cardId: c.id),
    transitionsBuilder: (context, a, b, child) {
      final v = Curves.easeOutCubic.transform(a.value);
      final pulse = math.sin(a.value * math.pi);
      return Stack(children: [
        // the screen 'reacts': a wash of the card's colour blooms and fades
        Positioned.fill(
          child: IgnorePointer(
            child: Opacity(
              opacity: (pulse * 0.9).clamp(0.0, 1.0),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    radius: 0.35 + 1.3 * a.value,
                    colors: [c.main, alpha(c.second, 0.6), Colors.transparent],
                    stops: const [0, 0.5, 1],
                  ),
                ),
              ),
            ),
          ),
        ),
        Opacity(
          opacity: v,
          child: Transform.scale(
            scale: 0.92 + 0.08 * v,
            child: ImageFiltered(
              enabled: v < 0.98,
              imageFilter:
                  dui.ImageFilter.blur(sigmaX: 12 * (1 - v), sigmaY: 12 * (1 - v)),
              child: child,
            ),
          ),
        ),
      ]);
    },
  ));
}

class CardView extends StatefulWidget {
  const CardView({super.key, required this.store, required this.cardId});
  final Store store;
  final String cardId;

  @override
  State<CardView> createState() => _CardViewState();
}

class _CardViewState extends State<CardView> with SingleTickerProviderStateMixin {
  // a soft swell of the card's colour in the background, behind everything,
  // for a new stamp, a redeem or tapping the code
  late final AnimationController _glow =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  void _swell() {
    if (store.flag('motion')) _glow.forward(from: 0);
  }

  bool _big = false;
  bool _flipped = false;

  /// Whose code is showing, on a group ticket.
  int _person = 0;
  /// R-01: this card's own reminders, just above its files. Only on cards
  /// that have a date to be reminded about. Pick the timing from chips, see
  /// on a little timeline when you'll hear about it, and keep a note in pen.
  List<Widget> _remindPanel(CardItem c) {
    // the date this card's reminders are about, and what it's called
    final (DateTime? target, String what) = switch (c.type) {
      'ticket' => (c.date('when'), 'STARTS'),
      'points' || 'gift' => (c.date('expiry'), 'EXPIRES'),
      'member' => (c.date('renews'), 'RENEWS'),
      'id' => c.date('due') != null ? (c.date('due'), 'DUE') : (c.date('idExpiry'), 'EXPIRES'),
      _ => (null, ''),
    };
    final ticket = c.type == 'ticket';
    final has = target != null;
    final mode = c.data['remind']; // null = usual, 'off', or its own days
    final off = mode == 'off';
    final usual = store.number('remindDays');
    final hour = store.number('remindHour').toInt();
    final minute = store.number('remindMinute').toInt();
    final on = store.flag('reminders');

    // when the first reminder about it arrives, worked out the same way the
    // scheduler does
    final now = DateTime.now();
    var remindAt = now;
    if (target != null) {
      if (ticket) {
        remindAt = store.flag('ticketEve')
            ? DateTime(target.year, target.month, target.day - 1, 19)
            : target.subtract(Duration(minutes: c.n('doors', 30).toInt() + 30));
      } else {
        final days = mode is int ? mode : usual;
        remindAt = DateTime(target.year, target.month, target.day - days, hour, minute);
      }
    }
    final missed = remindAt.isBefore(now);
    final mine = customRemindersOf(c);

    void pick(Object? v) {
      buzz('tick');
      store.update(c, (x) {
        if (v == null) {
          x.data.remove('remind');
        } else {
          x.data['remind'] = v;
        }
      });
    }

    Widget chip(String label, Object? v) {
      final sel = mode == v;
      return GestureDetector(
        onTap: () => pick(v),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: sel ? store.tint : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: sel ? store.tint : Pal.line),
          ),
          child: Text(label, style: pixel(8, color: sel ? onColor(store.tint) : Pal.ink)),
        ),
      );
    }

    String day(DateTime d) => '${daysShort[d.weekday - 1]} ${d.day} ${monthsShort[d.month - 1]}'.toUpperCase();
    final note = c.s('remindNote');

    final ownNext = mine.map((r) => nextOccurrence(r, now)).whereType<DateTime>().toList()..sort();

    // one line from now to the furthest thing ahead, with a mark for each
    // reminder (yours in the card's colour, the card's own one outlined) and
    // the date itself in white at the end
    Widget timeline() {
      final built = has && !off && !missed ? remindAt : null;
      final marks = <DateTime>[...ownNext, if (built != null) built, if (target != null) target]..sort();
      if (marks.isEmpty) return const SizedBox.shrink();
      final end = marks.last;
      final total = end.difference(now).inMinutes;
      double at(DateTime t) => total <= 0 ? 1 : (t.difference(now).inMinutes / total).clamp(0.0, 1.0);
      Widget dot(double x, double w, Widget box) => Positioned(left: x * (w - 12), top: 0, child: box);
      final next = marks.first;
      return AnimatedOpacity(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        opacity: !on ? 0.4 : 1,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            height: 12,
            child: LayoutBuilder(builder: (context, box) {
              final w = box.maxWidth;
              return Stack(clipBehavior: Clip.none, children: [
                Positioned(left: 0, right: 0, top: 5, child: Container(height: 2, color: Pal.line)),
                // now, where the line starts
                Positioned(left: 0, top: 2, child: Container(width: 2, height: 8, color: Pal.muted)),
                for (final t in ownNext) dot(at(t), w, Container(width: 12, height: 12, color: c.main)),
                if (built != null)
                  dot(at(built), w,
                      Container(width: 12, height: 12, decoration: BoxDecoration(border: Border.all(color: c.main, width: 2)))),
                if (target != null) dot(at(target), w, Container(width: 12, height: 12, color: Colors.white)),
              ]);
            }),
          ),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Text(
                  'NEXT\n${day(next)} · ${clockLabel(next)}',
                  style: pixel(7, color: Pal.muted, height: 1.6)),
            ),
            Text(target != null ? '$what\n${day(target)}' : 'LAST\n${day(end)}',
                textAlign: TextAlign.right, style: pixel(7, color: Colors.white, height: 1.6)),
          ]),
          if (has && (off || missed)) ...[
            const SizedBox(height: 4),
            Text(off ? 'THE CARD\'S OWN REMINDER IS OFF' : 'THE CARD\'S OWN REMINDER HAS PASSED',
                style: pixel(7, color: Pal.faint)),
          ],
        ]),
      );
    }

    // folded by default: one line, so the panel never becomes a wall of
    // settings at the bottom of the card. Tap to open it
    if (!_remindOpen) {
      final parts = <String>[
        if (!on)
          'OFF IN SETTINGS'
        else if (has && !off && !missed)
          'NEXT ${day(remindAt)} · ${clockLabel(remindAt)}'
        else if (ownNext.isNotEmpty)
          'NEXT ${day(ownNext.first)} · ${clockLabel(ownNext.first)}'
        else if (has && off)
          'OFF FOR THIS CARD'
        else
          'NONE YET',
        if (mine.isNotEmpty) '${mine.length} OF YOURS',
      ];
      return [
        const SizedBox(height: 12),
        GestureDetector(
          onTap: () {
            buzz('tick');
            setState(() => _remindOpen = true);
          },
          child: Panel(
            tag: 'R-01',
            title: 'REMINDERS',
            trailing: const Icon(Icons.expand_more_rounded, color: Pal.faint, size: 20),
            child: Text('> ${parts.join(' · ')}', style: mono(18, color: Pal.muted)),
          ),
        ),
      ];
    }

    return [
      const SizedBox(height: 12),
      Panel(
        tag: 'R-01',
        title: 'REMINDERS',
        trailing: GestureDetector(
          onTap: () => setState(() => _remindOpen = false),
          child: const Icon(Icons.expand_less_rounded, color: Pal.faint, size: 20),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (has) ...[
          // the timing, picked directly
          Wrap(spacing: 6, runSpacing: 6, children: [
            chip('OFF', 'off'),
            chip(ticket ? 'ON' : 'USUAL · ${usual}D', null),
            if (!ticket) ...[
              for (final d in const [1, 3, 7, 14, 30]) chip('${d}D', d),
            ],
          ]),
          const SizedBox(height: 16),
          // everything ahead on one line: now, your reminders, the card's own
          // reminder and the date it's about
          timeline(),
          if (!off) ...[
            const SizedBox(height: 14),
            // your own words on the reminder, written in pen like a ticket stub
            GestureDetector(
              onTap: () async {
                final v = await textDialog(context, 'REMINDER NOTE', 'Bring the receipt', initial: note);
                if (v == null) return;
                store.update(c, (x) {
                  if (v.trim().isEmpty) {
                    x.data.remove('remindNote');
                  } else {
                    x.data['remindNote'] = v.trim();
                  }
                });
              },
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF4F1EA),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('ON THE REMINDER', style: pixel(6, color: const Color(0xFF8A8478))),
                  const SizedBox(height: 4),
                  Text(note.isEmpty ? 'tap to add a note' : note,
                      style: mono(20, color: note.isEmpty ? const Color(0xFFB5AE9F) : const Color(0xFF2B4C9B))),
                  Container(height: 1, color: const Color(0xFFCFC8B8)),
                ]),
              ),
            ),
          ],
          ],
          if (!has && ownNext.isNotEmpty) ...[timeline(), const SizedBox(height: 4)],
          // reminders you add yourself, on any card: a date and time, once or
          // repeating, with your own words
          if (mine.isNotEmpty) ...[
            SizedBox(height: has ? 18 : 0),
            Text('ALSO REMIND ME', style: pixel(7, color: Pal.muted)),
            const SizedBox(height: 6),
            for (final r in mine)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _editReminder(c, r),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(children: [
                    Container(width: 8, height: 8, color: c.main),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${r['note'] ?? ''}'.trim().isEmpty ? 'Reminder' : '${r['note']}',
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: ui(15, weight: FontWeight.w700, color: Colors.white)),
                        Text(_reminderWhen(r), style: pixel(7, color: Pal.muted, height: 1.6)),
                      ]),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: Pal.faint, size: 18),
                  ]),
                ),
              ),
          ],
          SizedBox(height: has || mine.isNotEmpty ? 10 : 0),
          GestureDetector(
            onTap: () => _editReminder(c, null),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text('+ ADD A REMINDER', style: pixel(8, color: store.tint)),
            ),
          ),
          const SizedBox(height: 12),
          Text(
              !on
                  ? '> REMINDERS ARE OFF IN SETTINGS > NOTIFICATIONS.'
                  : [
                      if (!ticket && has) 'ARRIVES AT ${clockLabel(DateTime(2000, 1, 1, hour, minute))}',
                      if (store.flag('quietNights'))
                        'QUIET ${clockLabel(DateTime(2000, 1, 1, store.number('quietFrom'), store.number('quietFromMinute')))}–${clockLabel(DateTime(2000, 1, 1, store.number('quietTo'), store.number('quietToMinute')))}',
                      ticket ? 'TICKETS CHANNEL' : 'DATES CHANNEL',
                    ].join(' · '),
              style: (on ? pixel(7, color: Pal.faint) : mono(16, color: Pal.muted))),
        ]),
      ),
    ];
  }

  /// '2 JAN · 09:00 · EVERY MONTH', with the next time it goes off.
  String _reminderWhen(Map<String, dynamic> r) {
    final next = nextOccurrence(r, DateTime.now());
    final rep = const {'week': 'EVERY WEEK', 'month': 'EVERY MONTH', 'year': 'EVERY YEAR'}['${r['repeat']}'] ?? 'ONCE';
    if (next == null) return 'PASSED · $rep';
    return '${daysShort[next.weekday - 1]} ${next.day} ${monthsShort[next.month - 1].toUpperCase()} · ${clockLabel(next)} · $rep';
  }

  /// Add or change a reminder of your own: a date, a time, how often, a note.
  Future<void> _editReminder(CardItem c, Map<String, dynamic>? r) async {
    final now = DateTime.now();
    var at = r == null
        ? DateTime(now.year, now.month, now.day + 1, 9)
        : DateTime.fromMillisecondsSinceEpoch((r['at'] as num?)?.toInt() ?? now.millisecondsSinceEpoch);
    var repeat = '${r?['repeat'] ?? 'once'}';
    final note = TextEditingController(text: '${r?['note'] ?? ''}');
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Pal.surface,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        Widget opt(String label, String v) => GestureDetector(
              onTap: () => set(() => repeat = v),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: repeat == v ? store.tint : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: repeat == v ? store.tint : Pal.line),
                ),
                child: Text(label, style: pixel(8, color: repeat == v ? onColor(store.tint) : Pal.ink)),
              ),
            );
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(r == null ? 'NEW REMINDER · ${c.name.toUpperCase()}' : 'REMINDER · ${c.name.toUpperCase()}',
                style: pixel(9, color: Pal.muted)),
            const SizedBox(height: 14),
            TextField(
              controller: note,
              autofocus: r == null,
              textCapitalization: TextCapitalization.sentences,
              style: ui(17, color: Colors.white),
              decoration: const InputDecoration(hintText: 'What for? e.g. Use the voucher before Friday'),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final d = await showDatePicker(
                        context: ctx,
                        initialDate: at,
                        firstDate: DateTime(now.year - 1),
                        lastDate: DateTime(now.year + 10));
                    if (d != null) set(() => at = DateTime(d.year, d.month, d.day, at.hour, at.minute));
                  },
                  child: Text(dateLabel(at)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final t = await showTimePicker(context: ctx, initialTime: TimeOfDay.fromDateTime(at));
                    if (t != null) set(() => at = DateTime(at.year, at.month, at.day, t.hour, t.minute));
                  },
                  child: Text(clockLabel(at)),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            Wrap(spacing: 6, runSpacing: 6, children: [
              opt('ONCE', 'once'),
              opt('EVERY WEEK', 'week'),
              opt('EVERY MONTH', 'month'),
              opt('EVERY YEAR', 'year'),
            ]),
            const SizedBox(height: 18),
            Row(children: [
              if (r != null)
                TextButton(
                  onPressed: () => Navigator.pop(ctx, 'delete'),
                  child: Text('DELETE', style: pixel(10, color: Pal.warn)),
                ),
              const Spacer(),
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'save'),
                child: Text('SAVE', style: pixel(10, color: store.tint)),
              ),
            ]),
          ]),
        );
      }),
    );
    if (result == null) return;
    buzz('tick');
    store.update(c, (x) {
      final l = customRemindersOf(x);
      final id = '${r?['id'] ?? now.microsecondsSinceEpoch}';
      l.removeWhere((e) => '${e['id']}' == id);
      if (result == 'save') {
        l.add({'id': id, 'at': at.millisecondsSinceEpoch, 'repeat': repeat, 'note': note.text.trim()});
        l.sort((a, b) => ((a['at'] as num?) ?? 0).compareTo((b['at'] as num?) ?? 0));
      }
      if (l.isEmpty) {
        x.data.remove('reminders');
      } else {
        x.data['reminders'] = l;
      }
    });
    // switching reminders on is part of adding one, if they were off
    if (result == 'save' && !store.flag('reminders')) {
      await store.put('reminders', true);
      await Reminders.i.askPermission();
    }
  }

  /// The flip's own turn. At rest (either face up) it's no transform at all,
  /// so it never adds a second perspective on top of the tilt's, which made a
  /// tilted card swell off the screen.
  Matrix4 _turn(double v) {
    final a = v > math.pi / 2 ? v - math.pi : v;
    if (a.abs() < 0.0001) return Matrix4.identity();
    return Matrix4.identity()
      ..setEntry(3, 2, 0.0014)
      ..rotateY(a);
  }

  void _flip() {
    setState(() => _flipped = !_flipped);
    if (!store.flag('hintFlipDone')) store.put('hintFlipDone', true);
  }

  // your first card's page carries two quiet hints, guidance rather than
  // decoration; each fades once you've done it, and both stop after a few visits
  bool _hinting = false;
  // the card's REMINDERS panel: folded to one line until you open it
  bool _remindOpen = false;
  bool get _flipHint => _hinting && !store.flag('hintFlipDone');
  bool get _codeHint => _hinting && !store.flag('hintCodeDone');

  Widget _hint(String text, bool show) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 500),
        transitionBuilder: (child, a) =>
            FadeTransition(opacity: a, child: SizeTransition(sizeFactor: a, child: child)),
        child: show
            ? Padding(
                key: ValueKey(text),
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(text, textAlign: TextAlign.center, style: pixel(9, color: Pal.muted)),
              )
            : const SizedBox(width: double.infinity),
      );
  bool _dimmed = false;
  bool _payHeld = false;
  Timer? _tick;

  Store get store => widget.store;

  @override
  void initState() {
    super.initState();
    final c = store.byId(widget.cardId);
    if (store.opt('hintCard') == widget.cardId && store.number('hintVisits') < 5) {
      _hinting = true;
      store.put('hintVisits', store.number('hintVisits') + 1);
    }
    _dimmed = c != null &&
        c.type == 'ticket' &&
        ShowTimes(c).stage(DateTime.now()) == 2;
    setCounterScreen(
        bright: store.flag('brightness') && !_dimmed,
        awake: store.flag('awake'),
        dim: _dimmed);
    _payHeld = PayBlock.hold(store);
    if (_dimmed) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _askDim());
    }
    if (c != null && c.type == 'ticket') {
      _tick = Timer.periodic(const Duration(seconds: 1), (t) {
        final cc = store.byId(widget.cardId);
        if (mounted && Perf.shouldTick(t.tick, [cc?.date('when'), ShowTimes(cc ?? c).end])) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _glow.dispose();
    _tick?.cancel();
    if (_payHeld) PayBlock.release();
    setCounterScreen(bright: false, awake: false);
    super.dispose();
  }

  /// Everything that decides how the card looks. When an edit changes it, the
  /// card on this page is built from scratch, so nothing old lingers until
  /// the app restarts.
  /// Counters (stamps, points, balance…) are left out, so a +1 doesn't reset the tilt.
  String _lookSig(CardItem c) {
    const counters = {'stamps', 'redeemed', 'points', 'balance', 'spends', 'history', 'dimAsked', 'stampLog'};
    final look = {for (final e in c.data.entries) if (!counters.contains(e.key)) e.key: e.value};
    return '${c.name}|${c.code}|${c.format}|${c.color}|${c.color2}|${look.toString().hashCode}';
  }

  void _tapFeedback() {
    haptic(store.flag('haptics'));
    sfx('tap');
  }

  Future<void> _askDim() async {
    if (!mounted) return;
    final c = store.byId(widget.cardId);
    if (c == null || c.data['dimAsked'] == c.n('when')) return;
    store.update(c, (x) => x.data['dimAsked'] = x.n('when'));
    final keep = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('IN THE MIDDLE OF THE SHOW?', style: pixel(13)),
        content: Text(
            'Looks like ${c.name} is on right now, so we dimmed your screen to keep the row behind you happy.',
            style: ui(15, color: Pal.muted, height: 1.4)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Normal brightness')),
          FilledButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Keep it dim')),
        ],
      ),
    );
    if (keep == false && mounted) {
      setState(() => _dimmed = false);
      setCounterScreen(bright: store.flag('brightness'), awake: store.flag('awake'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final c = store.byId(widget.cardId);
        if (c == null) return const Scaffold(body: SizedBox.shrink());
        final t = typeOf(c.type);
        final a = c.main, b = c.second;
        final alert = alertOf(c);
        return Scaffold(
          extendBodyBehindAppBar: true,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            leadingWidth: 120,
            leading: TextButton.icon(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 16),
              label: Text('BACK', style: pixel(11)),
            ),
            actions: [
              if (store.flag('brightness') || _dimmed)
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Center(
                      child: _LiveChip(
                          color: a,
                          label: _dimmed ? 'DIMMED · SHOW ON' : 'BRIGHTNESS MAX')),
                ),
            ],
          ),
          body: Stack(children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 560,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-0.6, -0.95),
                    radius: 1.2,
                    colors: [alpha(a, 0.5), alpha(b, 0.15), Colors.black],
                    stops: const [0, 0.5, 1],
                  ),
                ),
              ),
            ),
            // the background swell: behind the card and every panel
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _glow,
                  builder: (context, _) {
                    final v = math.sin(_glow.value * math.pi);
                    if (v <= 0.001) return const SizedBox.shrink();
                    return Opacity(
                      opacity: v * 0.6,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: const Alignment(0, -0.2),
                            radius: 0.5 + 0.9 * _glow.value,
                            colors: [a, alpha(b, 0.5), Colors.transparent],
                            stops: const [0, 0.45, 1],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 40, 16, 40),
                children: [
                  if (c.type == 'ticket')
                    GestureDetector(
                      onDoubleTap: () {
                        buzz('click');
                        _flip();
                      },
                      // the whole ticket turns over, its shape, notches, texture and
                      // shine with it, so the back is the same object, not a panel on top
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: _flipped ? math.pi : 0),
                        duration: const Duration(milliseconds: 520),
                        curve: Curves.easeInOutBack,
                        builder: (context, v, _) => Transform(
                          alignment: Alignment.center,
                          // past edge-on it's the back coming round: the same turn, but the
                          // card itself is upright again, so tilting works as normal
                          transform: _turn(v),
                          child: TiltCard(
                            // a fresh card after an edit, not the old one's cached layers
                            key: ValueKey('look-${_lookSig(c)}'),
                            enabled: store.flag('tilt') && store.flag('motion'),
                            card: c,
                            radius: cornerOf(c, 26),
                            // it's one card: the side is its own colour from both faces
                            edge: c.main,
                            depth: 6,
                            clipper: TicketClipper(notchY: 179, radius: cornerOf(c, 26)),
                            child: v > math.pi / 2
                                ? Stack(children: [
                                    Visibility(
                                        visible: false,
                                        maintainSize: true,
                                        maintainAnimation: true,
                                        maintainState: true,
                                        child: _stub(c)),
                                    // the back keeps the ticket's shape: rounded corners and notches
                                    Positioned.fill(
                                      child: ClipPath(
                                        clipper: TicketClipper(notchY: 179, radius: cornerOf(c, 26)),
                                        child: _back(c, fill: true),
                                      ),
                                    ),
                                  ])
                                : _stub(c),
                          ),
                        ),
                      ),
                    )
                  else ...[
                    GestureDetector(
                      onDoubleTap: () {
                        buzz('click');
                        _flip();
                      },
                      // the whole card turns over, texture, shine and side with it
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: _flipped ? math.pi : 0),
                        duration: const Duration(milliseconds: 520),
                        curve: Curves.easeInOutBack,
                        builder: (context, v, _) => Transform(
                          alignment: Alignment.center,
                          // past edge-on it's the back coming round: the same turn, but the
                          // card itself is upright again, so tilting works as normal
                          transform: _turn(v),
                          child: TiltCard(
                            // a fresh card after an edit, not the old one's cached layers
                            key: ValueKey('look-${_lookSig(c)}'),
                            enabled: store.flag('tilt') && store.flag('motion'),
                            card: c,
                            radius: cornerOf(c, 16),
                            // it's one card: the side is its own colour from both faces
                            edge: c.main,
                            child: v > math.pi / 2 ? _back(c) : _face(c, t),
                          ),
                        ),
                      ),
                    ),
                    // room for the card to tilt towards you without running into the code
                    SizedBox(height: _flipHint ? 16 : 26),
                    _hint('IT HAS A BACK · DOUBLE-TAP', _flipHint),
                    if (_flipHint) const SizedBox(height: 6),
                    _tapFull(c, BarcodeView(
                      code: c.code,
                      format: c.format,
                      height: _big ? 140 : 96,
                      numberSize: _big ? 22 : 15,
                      quiet: store.number('quiet').toDouble(),
                      hideNumber: store.flag('hideNumbers'),
                      rotate: store.opt('rotate') == 'on',
                      ink: codeInkOf(c),
                      paper: codePaperOf(c),
                      onNumberTap: () => showCashierNumber(context, c.code, codeInkOf(c), codePaperOf(c)),
                    )),
                    _hint('TAP THE CODE FOR THE CASHIER', _codeHint),
                    FieldsPanel(store: store, card: c, onlyBig: true),
                  ],
                  // a ticket is tall, and tilted towards you it grows at the bottom,
                  // so it gets room before the buttons
                  if (c.type == 'ticket') ...[
                    const SizedBox(height: 22),
                    _hint('TAP THE CODE FOR THE CASHIER', _codeHint),
                    _hint('IT HAS A BACK · DOUBLE-TAP', _flipHint),
                  ],
                  if (alert != null) ...[
                    const SizedBox(height: 10),
                    // the most useful line on the page (renews soon, expiring, due),
                    // so it reads first after the code: a solid strip, bigger type
                    // (rounded by clipping: a one-sided border can't carry a radius itself)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                        decoration: BoxDecoration(
                          color: alpha(Pal.warn, 0.16),
                          border: const Border(left: BorderSide(color: Pal.warn, width: 4)),
                        ),
                        child: Row(children: [
                          Container(width: 8, height: 8, color: Pal.warn),
                          const SizedBox(width: 12),
                          Expanded(child: Text(alert, style: pixel(14, color: Pal.warn))),
                        ]),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(children: [
                    ...[
                      Expanded(
                          child: SoftButton(
                              label: 'Flip',
                              onPressed: () {
                                buzz('click');
                                _flip();
                              })),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                        child: SoftButton(
                            label: 'Copy',
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: codesOf(c)[_person.clamp(0, codesOf(c).length - 1)].code));
                              say(context, '> COPIED. PASTE AWAY.');
                            })),
                    // a ticket in the scrapbook is kept as it was, for good
                    if (!c.isPast) ...[
                      const SizedBox(width: 8),
                      Expanded(
                          child: SoftButton(
                              label: 'Edit',
                              onPressed: () =>
                                  openAddCard(context, store, editing: c))),
                    ],
                  ]),
                  if (c.type == 'ticket') ...[
                    const SizedBox(height: 10),
                    Row(children: [
                      Icon(c.isPast ? Icons.lock_rounded : Icons.lock_clock_outlined, size: 14, color: Pal.muted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                            c.isPast
                                ? 'IN YOUR SCRAPBOOK · KEPT AS IT WAS, CAN\'T BE EDITED'
                                : 'GOES INTO YOUR SCRAPBOOK ${CardItem.archiveHours}H AFTER IT STARTS. AFTER THAT IT CAN\'T BE EDITED, SO ADD WHAT YOU WANT TO REMEMBER NOW',
                            style: pixel(8, color: Pal.muted)),
                      ),
                    ]),
                  ],
                  const SizedBox(height: 14),
                  ..._typePanels(c),
                  FieldsPanel(store: store, card: c),
                  if (c.note.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Panel(
                        tag: 'N-01',
                        title: 'NOTE',
                        child: Text(c.note, style: ui(16, height: 1.4))),
                  ],
                  ..._remindPanel(c),
                  const SizedBox(height: 12),
                  FilesPanel(store: store, card: c),
                  if (store.flag('raw')) ...[
                    const SizedBox(height: 12),
                    _raw(c),
                  ],
                ],
              ),
            ),
          ]),
        );
      },
    );
  }

  /// The back of the card: magnetic stripe, your notes, stats, signature.
  Widget _back(CardItem c, {bool fill = false}) {
    final made = DateTime.fromMillisecondsSinceEpoch(c.created);
    final text = c.s('backText').isNotEmpty ? c.s('backText') : c.note.trim().split('\n').first;
    final ticket = c.type == 'ticket';
    final white = alpha(Colors.white, 0.75);
    // the code, big, for a cashier to type; masked if you hide numbers
    final raw = ticket && c.s('ref').isNotEmpty ? c.s('ref') : c.code;
    final shown = raw.isEmpty
        ? '----'
        : store.flag('hideNumbers') && raw.length > 4
            ? '•••• ${raw.substring(raw.length - 4)}'
            : groupedCode(raw);
    void copy() {
      if (raw.isEmpty) return;
      buzz('tick');
      Clipboard.setData(ClipboardData(text: raw));
      say(context, ticket && c.s('ref').isNotEmpty ? '> BOOKING REF COPIED. PASTE AWAY.' : '> COPIED. PASTE AWAY.');
    }

    final number = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: copy,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(
            ticket && c.s('ref').isNotEmpty
                ? 'BOOKING REF · TAP TO COPY'
                : ticket
                    ? 'TICKET NO. · TAP TO COPY'
                    : 'CARD NO. · TAP TO COPY',
            style: pixel(6, color: white)),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(shown, maxLines: 1, style: mono(26, color: Colors.white, spacing: 1.5)),
        ),
      ]),
    );

    // cards: the issuer's line under the number, in small print: how often
    // it comes out and when it last did
    final times = c.log.map(DateTime.fromMillisecondsSinceEpoch).toList()..sort();
    String? every;
    if (times.length >= 3) {
      final days = times.last.difference(times.first).inHours / 24 / (times.length - 1);
      every = days < 1.5 ? 'MOST DAYS' : 'EVERY ~${days.round()} DAYS';
    }
    final statsLine = [
      'SHOWN ${c.uses}×',
      if (every != null) every,
      if (times.isNotEmpty) 'LAST ${times.last.day} ${monthsShort[times.last.month - 1].toUpperCase()}',
    ].join(' · ');

    // what this kind of card is for, said the way its back would say it:
    // a points card's balance, a gift card's remaining, a membership's plan
    final kindNow = summaryOf(c);
    final kindLine = kindNow.isEmpty
        ? ''
        : '${const {'points': 'BALANCE', 'stamps': 'STAMPS', 'member': 'MEMBERSHIP', 'gift': 'REMAINING', 'id': 'ACCESS'}[c.type] ?? 'STATUS'} · $kindNow'
            .toUpperCase();

    // VALID THRU, only when the card really has a date it runs out
    final thru = c.date('renews') ?? c.date('expiry') ?? c.date('idExpiry') ?? c.date('stampsExpire');

    // the box beside the signature where a real card prints its CVV: here,
    // how many times it's come out this month, as three digits
    final now = DateTime.now();
    final monthUses = times.where((t) => t.year == now.year && t.month == now.month).length;
    final cvv = monthUses.clamp(0, 999).toString().padLeft(3, '0');

    // cards: your name embossed like the cardholder name on a real card,
    // raised out of the plastic: lit along the top, shadowed underneath
    Widget embossed() {
      final who = store.memberName.trim().toUpperCase();
      if (who.isEmpty) return const SizedBox.shrink();
      return Text(who,
          maxLines: 1,
          overflow: TextOverflow.fade,
          softWrap: false,
          style: mono(20, color: alpha(Colors.white, 0.82)).copyWith(letterSpacing: 2.6, shadows: const [
            Shadow(color: Color(0xB3000000), offset: Offset(0.6, 1.3)),
            Shadow(color: Color(0x66FFFFFF), offset: Offset(-0.4, -0.7)),
          ]));
    }

    // COUNTER's mark, small in the corner like an issuer's, pressed in
    Widget wordmark() {
      final face = alpha(Colors.white, 0.3);
      const shadows = [
        Shadow(color: Color(0x99000000), offset: Offset(0, -0.8)),
        Shadow(color: Color(0x33FFFFFF), offset: Offset(0, 0.8)),
      ];
      return Row(mainAxisSize: MainAxisSize.min, children: [
        const CustomPaint(size: Size(9, 9), painter: _EngravedC()),
        const SizedBox(width: 4),
        Text('COUNTER', style: pixel(6, color: face).copyWith(shadows: shadows, letterSpacing: 1.6)),
      ]);
    }

    // cards: this month on a little paper sticker stuck to the back, a box
    // inked in for every day the card came out (printed, not punched, so
    // nothing goes through to the front)
    Widget punches() {
      final now = DateTime.now();
      final days = DateTime(now.year, now.month + 1, 0).day;
      final shown = {
        for (final t in c.log)
          if (DateTime.fromMillisecondsSinceEpoch(t).year == now.year &&
              DateTime.fromMillisecondsSinceEpoch(t).month == now.month)
            DateTime.fromMillisecondsSinceEpoch(t).day
      };
      // the sticker is printed in the card's own colours: pale paper from its
      // two colours, ink from a deep shade of its main one
      final paper = Color.lerp(c.main, Colors.white, 0.84)!;
      final paper2 = Color.lerp(c.second, Colors.white, 0.84)!;
      final ink = Color.lerp(c.main, Colors.black, 0.72)!;
      // the same small wonkiness every time for this card
      final rnd = math.Random(c.id.hashCode);
      final jitter = [rnd.nextDouble() * 4 - 1, rnd.nextDouble() * 3, rnd.nextDouble() * 5 - 1.5];
      final tilt = rnd.nextDouble() * 0.04 - 0.024;
      // drawn once as a picture (grain, sheen and all), so tilting the card
      // only moves it; a new one when the card or the day changes
      return StillPicture(
        key: ValueKey('sticker|${c.id}|${c.main.toARGB32()}|${c.second.toARGB32()}|${shown.length}|${now.day}'),
        // a margin inside the picture so the shadows aren't cut off at its edge
        child: Padding(
        padding: const EdgeInsets.all(6),
        child: Transform.rotate(
        angle: tilt,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            boxShadow: const [
              BoxShadow(color: Color(0x55000000), blurRadius: 3, offset: Offset(0, 1.5)),
              // one corner not quite pressed down: a little more shadow under it
              BoxShadow(color: Color(0x40000000), blurRadius: 4, offset: Offset(5, 3.5), spreadRadius: -4),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: Stack(children: [
              Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [paper, paper2])))),
              // paper grain, faint enough that the colour still shows
              const Positioned.fill(child: Opacity(opacity: 0.35, child: TextureLayer('grain'))),
              // a matte sheen along the top edge: paper, not the card's gloss
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.center,
                      colors: [Color(0x2EFFFFFF), Color(0x00FFFFFF)],
                    ),
                  ),
                ),
              ),
              // the lifted corner catches a touch more light
              const Positioned(
                right: 0,
                bottom: 0,
                width: 14,
                height: 10,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomRight,
                      end: Alignment.topLeft,
                      colors: [Color(0x33FFFFFF), Color(0x00FFFFFF)],
                    ),
                  ),
                ),
              ),
              Padding(
          padding: const EdgeInsets.fromLTRB(8, 5, 8, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              width: 16 * 10 + 15 * 3,
              child: Row(children: [
                Text('${monthsShort[now.month - 1].toUpperCase()} ${now.year}', style: pixel(6, color: ink)),
                const Spacer(),
                Text('${shown.length} ${shown.length == 1 ? 'DAY' : 'DAYS'}', style: pixel(6, color: alpha(ink, 0.6))),
              ]),
            ),
            const SizedBox(height: 4),
            // two rows (1-16, 17-end), each printed a hair out of line, the way
            // a cheap sticker printer drifts; different on every card
            Builder(builder: (context) {
              const gap = 3.0, sz = 10.0;
              Widget row(int from, int to, double dx) => Transform.translate(
                    offset: Offset(dx, 0),
                    child: Row(children: [
                      for (var d = from; d <= to; d++) ...[
                        if (d > from) const SizedBox(width: gap),
                        Container(
                          width: sz,
                          height: sz,
                          decoration: BoxDecoration(
                            // inked in, in the card's colour; otherwise a printed box
                            color: shown.contains(d) ? c.main : null,
                            border: Border.all(
                                color: d == now.day ? ink : alpha(ink, 0.28), width: d == now.day ? 1.2 : 0.8),
                          ),
                        ),
                      ],
                    ]),
                  );
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                row(1, 16, jitter[0]),
                SizedBox(height: 3 + jitter[1] * 0.4),
                row(17, days, jitter[2]),
              ]);
            }),
          ]),
              ),
            ]),
          ),
        ),
        ),
        ),
      );
    }

    // tickets: how to get in, in one line
    final st = ShowTimes(c);
    final getIn = [
      if (c.s('gate').isNotEmpty) 'GATE ${c.s('gate')}',
      if (c.s('screen').isNotEmpty) c.s('screen'),
      if (st.doors != null) 'DOORS ${clockLabel(st.doors!)}',
      if (c.s('parking').isNotEmpty) c.s('parking'),
    ].join(' · ').toUpperCase();

    // tickets: one line to remember it by, written in pen, so once
    final memory = c.s('memory');
    final drawn = memoryDrawOf(c);
    final written = memory.isNotEmpty || drawn.isNotEmpty;
    Widget pen() => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: written ? null : () => _writeInPen(c),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(written ? 'TO REMEMBER IT BY' : 'TO REMEMBER IT BY · IN PEN, SO ONCE',
                style: pixel(5, color: alpha(Colors.white, 0.6))),
            const SizedBox(height: 3),
            Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), color: const Color(0xFFF4F1EA)),
              child: CustomPaint(
                painter: _SigStripes(alpha(c.main, 0.22)),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: drawn.isNotEmpty
                      ? CustomPaint(
                          size: const Size(96, 30),
                          painter: SignaturePainter(drawn, color: const Color(0xFF2B4C9B)))
                      : Text(memory.isEmpty ? 'tap to draw or write' : memory,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: mono(17, color: memory.isEmpty ? const Color(0x661B2A6B) : const Color(0xFF2B4C9B))),
                ),
              ),
            ),
          ]),
        );

    // a ticket's back is laid out like its front: the printed top (its
    // colours, no picture, no card stripe), the same perforation, then the
    // paper stub, where you write in pen on a ruled line
    if (ticket && fill) {
      final ink2 = codeInkOf(c), paper2 = codePaperOf(c);
      final fine = [
        ticketFinePrint(store, c),
        if (c.date('when') != null) 'BOOKED ${c.date('when')!.difference(made).inDays.clamp(0, 9999)} DAYS AHEAD',
      ].where((x) => x.isNotEmpty).join(' · ');
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: double.infinity,
          height: 170,
          child: _backSurface(c,
              radius: 0,
              child: Stack(children: [
                Positioned.fill(child: ColoredBox(color: alpha(Colors.black, 0.45))),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    number,
                    if (getIn.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(getIn, maxLines: 2, overflow: TextOverflow.ellipsis, style: pixel(7, color: white, height: 1.5)),
                    ],
                    const SizedBox(height: 6),
                    Text(fine, maxLines: 2, style: pixel(6, color: alpha(Colors.white, 0.55), height: 1.7)),
                    const Spacer(),
                    Text('THIS TICKET HAS NEVER LEFT YOUR PHONE · NO SERVERS WERE HARMED',
                        maxLines: 1, overflow: TextOverflow.clip, style: pixel(5, color: alpha(Colors.white, 0.4))),
                  ]),
                ),
              ])),
        ),
        // the perforation, where it is on the front
        SizedBox(
          height: 18,
          child: ColoredBox(
            color: paper2,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: LayoutBuilder(
                builder: (context, box) => Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: List.generate((box.maxWidth / 10).floor(),
                      (_) => Container(width: 5, height: 2, color: alpha(ink2, 0.25))),
                ),
              ),
            ),
          ),
        ),
        // the back of the stub: plain paper, one ruled line for your pen
        Expanded(
          child: ColoredBox(
            color: paper2,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: written ? null : () => _writeInPen(c),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(written ? 'TO REMEMBER IT BY' : 'TO REMEMBER IT BY · IN PEN, SO ONCE',
                        style: pixel(6, color: alpha(ink2, 0.55))),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: 40,
                      child: Stack(children: [
                        Positioned(left: 0, right: 0, bottom: 4, child: Container(height: 1, color: alpha(ink2, 0.22))),
                        Align(
                          alignment: Alignment.bottomLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: drawn.isNotEmpty
                                ? Transform.rotate(
                                    angle: -0.03,
                                    child: CustomPaint(
                                        size: const Size(110, 32),
                                        painter: SignaturePainter(drawn, color: const Color(0xFF2B4C9B))))
                                : Text(memory.isEmpty ? 'tap to draw or write' : memory,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: mono(20,
                                        color: memory.isEmpty ? alpha(ink2, 0.3) : const Color(0xFF2B4C9B))),
                          ),
                        ),
                      ]),
                    ),
                  ]),
                ),
                const Spacer(),
                Row(children: [
                  Text('KEEP THIS STUB', style: pixel(6, color: alpha(ink2, 0.45))),
                  const Spacer(),
                  Text('COUNTER', style: pixel(6, color: alpha(ink2, 0.35)).copyWith(letterSpacing: 2)),
                ]),
              ]),
            ),
          ),
        ),
      ]);
    }

    final back = _backSurface(c,
        child: Stack(children: [
          Positioned.fill(child: ColoredBox(color: alpha(Colors.black, 0.55))),
          // the magnetic stripe, with a faint sheen
          Positioned(
            left: 0,
            right: 0,
            top: 16,
            height: 28,
            child: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF1A181E), Color(0xFF0B0A0D), Color(0xFF16141A)],
                  stops: [0, 0.55, 1],
                ),
              ),
            ),
          ),
          // a card's back, laid out like a real one: stripe, signature strip with
          // its little code box and hologram, the number and the code, the
          // sticker and your name, the fine print last
          if (!ticket)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 50, 16, 9),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(
                    child: Container(
                      height: 28,
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), color: const Color(0xFFF4F1EA)),
                      child: CustomPaint(
                        painter: _SigStripes(alpha(c.main, 0.22)),
                        child: Stack(children: [
                          Positioned(
                            left: 0,
                            top: 0,
                            child: Text('AUTHORISED SIGNATURE', style: pixel(4, color: alpha(const Color(0xFF1B2A6B), 0.45))),
                          ),
                          if (store.signature.isNotEmpty)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: CustomPaint(
                                size: const Size(84, 24),
                                painter: SignaturePainter(store.signature,
                                    color: store.sigColor != 0 ? Color(store.sigColor) : const Color(0xFF1B2A6B),
                                    style: store.sigStyle),
                              ),
                            ),
                        ]),
                      ),
                    ),
                  ),
                  Container(
                    width: 34,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFFFFFF),
                      borderRadius: BorderRadius.horizontal(right: Radius.circular(3)),
                    ),
                    child: Text(cvv, style: mono(14, color: const Color(0xFF1B2A6B))),
                  ),
                  const SizedBox(width: 8),
                  // COUNTER's own hologram: the pixel C, shifting colour as you tilt
                  Builder(builder: (context) {
                    final t = TiltScope.of(context);
                    return CustomPaint(size: const Size(22, 22), painter: _HoloC(t.dx * 2.2 + t.dy * 1.4));
                  }),
                ]),
                const SizedBox(height: 9),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      number,
                      const SizedBox(height: 3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(statsLine, maxLines: 1, style: pixel(6, color: alpha(Colors.white, 0.6))),
                      ),
                      if (kindLine.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(kindLine, maxLines: 1, style: pixel(6, color: Colors.white)),
                        ),
                      ],
                    ]),
                  ),
                  if (c.code.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    // the code itself, small, like the barcode on the back of a real
                    // loyalty card; tap it for the full screen
                    Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                      GestureDetector(
                        onTap: () {
                          buzz('tick');
                          openFullCode(context, store, c);
                        },
                        child: SizedBox(
                          width: isSquare(c.format) ? 42 : 104,
                          height: 42,
                          child: MiniCode(code: c.code, format: c.format, ink: codeInkOf(c), paper: codePaperOf(c)),
                        ),
                      ),
                      if (thru != null) ...[
                        const SizedBox(height: 4),
                        Text('VALID THRU ${two(thru.month)}/${two(thru.year % 100)}',
                            style: pixel(6, color: alpha(Colors.white, 0.75))),
                      ],
                    ]),
                  ],
                ]),
                const Spacer(),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Transform.translate(offset: const Offset(-6, 0), child: punches()),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.bottomRight,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                        wordmark(),
                        const SizedBox(height: 6),
                        embossed(),
                      ]),
                    ),
                  ),
                ]),
                const SizedBox(height: 7),
                // the fine print, last, as on a real card; your own back text takes its place
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                      text.isNotEmpty
                          ? text.toUpperCase()
                          : 'IF FOUND, IT\'S ALREADY BACK ON YOUR PHONE · NO SERVERS WERE HARMED · ISSUED ${monthsShort[made.month - 1].toUpperCase()} ${made.year}',
                      maxLines: 1,
                      style: pixel(5, color: alpha(Colors.white, 0.45))),
                ),
              ]),
            )
          else ...[
          // the small print, in COUNTER's voice
          Positioned(
            left: 16,
            right: 16,
            top: 48,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                  'THIS TICKET HAS NEVER LEFT YOUR PHONE · NO SERVERS WERE HARMED',
                  maxLines: 1,
                  style: pixel(5, color: alpha(Colors.white, 0.4))),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 62, 16, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              number,
              const SizedBox(height: 4),
              if (getIn.isNotEmpty)
                Text(getIn, maxLines: 2, overflow: TextOverflow.ellipsis, style: pixel(7, color: white, height: 1.5)),
              const SizedBox(height: 8),
              // the small print of a real ticket: its number of the year, how
              // early you booked, how often you looked at it
              Text(
                  [
                    ticketFinePrint(store, c),
                    if (c.date('when') != null)
                      'BOOKED ${c.date('when')!.difference(made).inDays.clamp(0, 9999)} DAYS AHEAD',
                  ].where((x) => x.isNotEmpty).join(' · '),
                  maxLines: 2,
                  style: pixel(6, color: alpha(Colors.white, 0.55), height: 1.7)),
              const Spacer(),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: pen()),
              ]),
            ]),
          ),
          ],
        ]),
      );
    return fill ? back : AspectRatio(aspectRatio: 1.586, child: back);
  }

  /// What the back is made of. A solid card is printed separately on each
  /// side, so its picture isn't on the back: just its colours and finish. A
  /// glass or frosted card is see-through, so the picture on the front shows
  /// through, mirrored and softened by the plastic.
  Widget _backSurface(CardItem c, {required Widget child, double? radius}) {
    final r = radius ?? cornerOf(c, 15);
    final f = finishOf(c);
    if (f == 'glass' || f == 'frost') {
      return ClipRRect(
        borderRadius: BorderRadius.circular(r),
        child: Stack(fit: StackFit.expand, children: [
          Transform.flip(
            flipX: true,
            child: ImageFiltered(
              imageFilter: dui.ImageFilter.blur(sigmaX: f == 'frost' ? 7 : 3, sigmaY: f == 'frost' ? 7 : 3),
              child: CardSurface(card: c, store: store, radius: r, decor: false, animate: false),
            ),
          ),
          child,
        ]),
      );
    }
    // the card without its picture, made once per version of the card
    final cur = _plainBacks.putIfAbsent('${c.id}|${cardSig(c)}', () {
      final p = c.copy();
      p.data..remove('bg')..remove('bgSrc')..remove('bgPx');
      return p;
    });
    return CardSurface(card: cur, store: store, radius: r, decor: false, child: child);
  }

  final _plainBacks = <String, CardItem>{};

  /// Writing on a ticket, in pen: draw on the pixel pad, or type instead.
  /// Either way it's kept for good.
  Future<void> _writeInPen(CardItem c) async {
    var cells = <int>{};
    final result = await showModalBottomSheet<Object>(
      context: context,
      backgroundColor: Pal.surface,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('TO REMEMBER IT BY', style: pixel(10, color: store.tint)),
              const SizedBox(height: 4),
              Text('In pen, so it stays as you leave it.', style: ui(15, color: Pal.muted)),
              const SizedBox(height: 14),
              AspectRatio(
                aspectRatio: sigCols / sigRows,
                child: SignaturePad(
                  cells: cells,
                  ink: const Color(0xFF2B4C9B),
                  paper: const Color(0xFFF4F1EA),
                  hint: 'DRAW OR SCRIBBLE',
                  onChanged: (v) => set(() => cells = v),
                ),
              ),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: SoftButton(label: 'Type instead', onPressed: () => Navigator.pop(ctx, 'type'))),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: store.tint, padding: const EdgeInsets.symmetric(vertical: 15)),
                    onPressed: cells.isEmpty ? null : () => Navigator.pop(ctx, cells.toList()),
                    child: Text('KEEP IT', style: pixel(11, color: Colors.black)),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
    if (!mounted || result == null) return;
    if (result == 'type') {
      final v = await textDialog(context, 'ONE LINE TO REMEMBER IT BY', 'Best night of the year');
      if (v == null || v.isEmpty) return;
      buzz('click');
      store.update(c, (x) => x.data['memory'] = v);
    } else if (result is List) {
      buzz('click');
      store.update(c, (x) => x.data['memoryDraw'] = result);
    }
  }

  /// The front: the same face the Cards list draws, with the logo.
  Widget _face(CardItem c, CardType t) => CardFace(card: c, store: store);

  List<Widget> _typePanels(CardItem c) {
    switch (c.type) {
      case 'points':
        return [
          _points(c),
          RewardLadder(card: c),
          const SizedBox(height: 12),
          PointsCalc(card: c, store: store),
          PointsHistory(card: c),
          ActivityGrid(card: c),
        ];
      case 'stamps':
        // the stamp card switched off: just the favourite, if there is one
        if (c.data['stampsOff'] == true) return [UsualOrder(card: c)];
        return [UsualOrder(card: c), const SizedBox(height: 12), _stamps(c), StampPace(card: c), WeekdayHeat(card: c)];
      case 'member':
        return [
          _member(c),
          GymWeek(store: store, card: c),
          const SizedBox(height: 12),
          MemberValue(store: store, card: c),
          ActivityGrid(card: c),
        ];
      case 'gift':
        return [..._gift(c), const SizedBox(height: 12), SplitBill(card: c)];
      case 'id':
        return [_id(c), IdExpiry(card: c), ActivityGrid(card: c)];
      case 'ticket':
        return [
          _ticket(c),
          const SizedBox(height: 12),
          TicketExtras(store: store, card: c),
          _actions(c),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SoftButton(
                label: _isOver(c) ? 'Share "I was there" as a picture' : 'Share "I\'m going" as a picture',
                onPressed: () => openTicketPicture(context, store, c)),
          ),
          const SizedBox(height: 12),
          _details(c),
        ];
      default:
        return const [];
    }
  }

  Widget _bar(double frac, Color color, {int segments = 24}) {
    final f = frac.clamp(0.0, 1.0);
    final on = (f * segments).round();
    return Row(
      children: List.generate(
        segments,
        (i) => Expanded(
          child: AnimatedContainer(
            duration: Duration(milliseconds: 200 + i * 12),
            height: 14,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            color: i < on ? color : Pal.line,
          ),
        ),
      ),
    );
  }

  Widget _big2(String value, String unit, {Color color = Colors.white}) =>
      Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: mono(72, color: color)),
            ),
          ),
          const SizedBox(width: 8),
          Text(unit, style: pixel(12, color: Pal.muted)),
        ],
      );

  /// Four nodes at 25/50/75/100% of something.
  Widget _quarterTrack(double frac, Color color, List<TrackNode> nodes) {
    final f = frac.clamp(0.0, 1.0);
    final reached = (f * 4).floor() - 1;
    final partial = f * 4 - (reached + 1);
    return PixelTrack(
      nodes: nodes,
      reached: reached.clamp(-1, 3),
      partial: partial,
      color: color,
      motion: store.flag('motion'),
    );
  }

  // ---------- points ----------
  Widget _points(CardItem c) {
    final pts = c.n('points');
    final rate = c.n('rate', 0);
    final goal = c.n('goal');
    final exp = c.date('expiry');
    return Panel(
      tag: 'V-01',
      title: "WHAT IT'S WORTH",
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _big2(fmtNum(pts), 'PTS'),
        if (rate > 0)
          Text('≈ ${aed(pts / rate)}  ·  ${fmtRate(rate)} PTS = $currencyLabel 1',
              style: ui(15, color: Pal.muted)),
        if (goal > 0) ...[
          const SizedBox(height: 18),
          _quarterTrack(pts / goal, c.main, [
            TrackNode(iconCoin, groupDigits(goal * 0.25)),
            TrackNode(iconCoin, groupDigits(goal * 0.5)),
            TrackNode(iconCoin, groupDigits(goal * 0.75)),
            TrackNode(iconChest, 'REWARD'),
          ]),
          const SizedBox(height: 8),
          Text(
              pts >= goal
                  ? 'REWARD UNLOCKED · ${c.s('goalLabel', 'NEXT REWARD').toUpperCase()}'
                  : '${fmtNum(goal - pts)} TO ${c.s('goalLabel', 'NEXT REWARD').toUpperCase()}',
              style: pixel(10, color: c.main)),
        ],
        if (exp != null) ...[
          const SizedBox(height: 14),
          Text('EXPIRES ${dateLabel(exp)} · ${inDays(daysUntil(exp))}',
              style: pixel(10,
                  color: daysUntil(exp) <= 30 ? Pal.warn : Pal.muted)),
        ],
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: BigButton(
              label: '+ Add points',
              color: c.main,
              height: 52,
              onPressed: () async {
                final v = await numberDialog(context, 'ADD POINTS', 'e.g. 120');
                if (v != null) {
                  _tapFeedback();
                  final add = (v * 100).round() / 100;
                  store.update(c, (x) {
                    x.data['points'] = ((x.n('points') + add) * 100).round() / 100;
                    logPoints(x, add);
                  });
                }
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SoftButton(
              label: '– Use points',
              height: 52,
              onPressed: () async {
                final v = await numberDialog(context, 'USE POINTS', 'e.g. 500');
                if (v != null) {
                  _tapFeedback();
                  store.update(c, (x) {
                    final n = ((x.n('points') - v) * 100).round() / 100;
                    x.data['points'] = n < 0 ? 0 : n;
                    logPoints(x, -((v * 100).round() / 100));
                  });
                }
              },
            ),
          ),
        ]),
      ]),
    );
  }

  // ---------- stamps ----------
  Widget _stamps(CardItem c) {
    final s = c.n('stamps').toInt();
    final total = c.n('total', 10).toInt().clamp(1, 30);
    final rewardOn = c.data['rewardOn'] != false;
    final ready = s >= total;
    final reward = c.s('reward', 'Free reward');
    final ends = c.date('stampsExpire');
    final terms = c.s('stampTerms').trim();
    return Panel(
      tag: 'S-01',
      title: rewardOn ? 'STAMP CARD · ${reward.toUpperCase()}' : 'STAMP CARD',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // the framed stamps and the chest can be switched off for a plain counter
        if (c.data['bookHide'] != true) StampBookFrame(
          child: StampPass(
            stamps: s,
            total: total,
            redeemed: c.n('redeemed').toInt(),
            color: c.main,
            design: stampOf(c.n('stampDesign').toInt()),
            motion: store.flag('motion'),
            chest: rewardOn,
          ),
        ),
        const SizedBox(height: 16),
        Text(
            !rewardOn
                ? (ready ? 'CARD FULL' : '$s OF $total')
                : ready
                    ? 'REWARD READY'
                    : 'FREE IN ${total - s}',
            style: mono(44, color: ready ? c.main : Colors.white)),
        Text(
            rewardOn
                ? '$s OF $total STAMPS · REDEEMED ${c.n('redeemed').toInt()} TIME${c.n('redeemed').toInt() == 1 ? '' : 'S'}'
                : 'STAMPS · NO REWARD ON THIS CARD',
            style: pixel(9, color: Pal.muted)),
        if (ends != null || terms.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
              [
                if (ends != null) 'STAMPS EXPIRE ${dateLabel(ends).toUpperCase()}',
                if (terms.isNotEmpty) terms.toUpperCase(),
              ].join(' · '),
              style: pixel(8, color: ends != null && ends.isBefore(DateTime.now()) ? Pal.warn : Pal.faint)),
        ],
        const SizedBox(height: 16),
        if (ready)
          BigButton(
            label: rewardOn ? 'Redeem: $reward' : 'Start a new card',
            color: c.main,
            height: 56,
            onPressed: () {
              buzz('heavy');
              if (rewardOn) sfx('chest');
              _swell();
              store.update(c, (x) {
                x.data['stamps'] = 0;
                x.data['redeemed'] = x.n('redeemed').toInt() + 1;
              });
            },
          )
        else
          Row(children: [
            Expanded(
              flex: 3,
              child: BigButton(
                label: '+1 stamp',
                color: c.main,
                height: 56,
                onPressed: () {
                  buzz('click');
                  sfx('stamp');
                  _swell();
                  store.update(c, (x) {
                    x.data['stamps'] = x.n('stamps').toInt() + 1;
                    logStamp(x);
                  });
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SoftButton(
                label: '–1',
                height: 56,
                onPressed: s == 0
                    ? null
                    : () {
                        _tapFeedback();
                        store.update(
                            c, (x) => x.data['stamps'] = x.n('stamps').toInt() - 1);
                      },
              ),
            ),
          ]),
      ]),
    );
  }

  // ---------- membership ----------
  Widget _member(CardItem c) {
    final visits = c.visitsThisMonth();
    final renews = c.date('renews');
    final now = DateTime.now();
    final days = List.generate(14, (i) {
      final d = DateTime(now.year, now.month, now.day).subtract(Duration(days: 13 - i));
      final hit = c.log.any((t) {
        final x = DateTime.fromMillisecondsSinceEpoch(t);
        return x.year == d.year && x.month == d.month && x.day == d.day;
      });
      return MapEntry(d, hit);
    });
    final plan = c.s('plan');
    return Panel(
      tag: 'M-01',
      title: plan.isEmpty ? 'MEMBERSHIP' : plan,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _big2('$visits', 'VISITS · ${monthsShort[now.month - 1]}'),
        const SizedBox(height: 14),
        _quarterTrack(visits / 16, c.main, [
          TrackNode(typeOf('member').icon, '4'),
          TrackNode(typeOf('member').icon, '8'),
          TrackNode(typeOf('member').icon, '12'),
          TrackNode(iconChest, '16 · BEAST'),
        ]),
        const SizedBox(height: 16),
        Row(
          children: [
            for (final e in days)
              Expanded(
                child: Column(children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOutCubic,
                    height: 22,
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    color: e.value ? c.main : Pal.line,
                  ),
                  const SizedBox(height: 4),
                  Text(daysShort[e.key.weekday - 1][0],
                      style: pixel(7, color: Pal.faint)),
                ]),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text('LAST 14 DAYS · COUNTED EACH TIME YOU SHOW THIS CARD',
            style: pixel(8, color: Pal.muted)),
        if (renews != null) ...[
          const SizedBox(height: 14),
          Text('RENEWS ${dateLabel(renews)} · ${inDays(daysUntil(renews))}',
              style: pixel(10,
                  color: daysUntil(renews) <= 14 ? Pal.warn : Pal.ink)),
        ],
      ]),
    );
  }

  // ---------- gift ----------
  List<Widget> _gift(CardItem c) {
    final bal = c.n('balance');
    final start = c.n('start');
    final exp = c.date('expiry');
    final pin = c.s('pin');
    final spends = (c.data['spends'] is List)
        ? List<dynamic>.from(c.data['spends'] as List)
        : <dynamic>[];
    return [
      Panel(
        tag: 'G-01',
        title: 'BALANCE',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _big2(bal.toStringAsFixed(2), currencyLabel),
          if (start > 0) ...[
            const SizedBox(height: 12),
            _bar(bal / start, c.main),
            const SizedBox(height: 8),
            Text('${aed(start - bal)} SPENT OF ${aed(start)}',
                style: pixel(9, color: Pal.muted)),
          ],
          if (exp != null) ...[
            const SizedBox(height: 10),
            Text('VALID TO ${dateLabel(exp)} · ${inDays(daysUntil(exp))}',
                style: pixel(10,
                    color: daysUntil(exp) <= 30 ? Pal.warn : Pal.muted)),
          ],
          if (pin.isNotEmpty) ...[
            const SizedBox(height: 14),
            _PinRow(pin: pin),
          ],
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              flex: 3,
              child: BigButton(
                label: 'Log a spend',
                color: c.main,
                height: 52,
                onPressed: () async {
                  final v = await numberDialog(context, 'SPENT ($currencyLabel)', 'e.g. 45.50');
                  if (v != null && v > 0) {
                    _tapFeedback();
                    store.update(c, (x) {
                      final nb = x.n('balance') - v;
                      x.data['balance'] = nb < 0 ? 0 : double.parse(nb.toStringAsFixed(2));
                      final l = (x.data['spends'] is List)
                          ? List<dynamic>.from(x.data['spends'] as List)
                          : <dynamic>[];
                      l.add({'a': v, 't': DateTime.now().millisecondsSinceEpoch});
                      x.data['spends'] = l;
                    });
                  }
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: SoftButton(
                label: 'Top up',
                height: 52,
                onPressed: () async {
                  final v = await numberDialog(context, 'TOP UP ($currencyLabel)', 'e.g. 100');
                  if (v != null && v > 0) {
                    _tapFeedback();
                    store.update(c, (x) {
                      x.data['balance'] = double.parse((x.n('balance') + v).toStringAsFixed(2));
                      if (x.n('start') < x.n('balance')) x.data['start'] = x.data['balance'];
                    });
                  }
                },
              ),
            ),
          ]),
        ]),
      ),
      if (spends.isNotEmpty) ...[
        const SizedBox(height: 12),
        Panel(
          tag: 'G-02',
          title: 'SPENDS',
          child: Column(
            children: [
              for (final s in spends.reversed.take(8))
                if (s is Map)
                  Container(
                    constraints: const BoxConstraints(minHeight: 40),
                    decoration: const BoxDecoration(
                        border: Border(top: BorderSide(color: Pal.line))),
                    child: Row(children: [
                      Expanded(
                        child: Text(
                            dateLabel(DateTime.fromMillisecondsSinceEpoch(
                                (s['t'] as num? ?? 0).toInt())),
                            style: pixel(9, color: Pal.muted)),
                      ),
                      Text('– ${aed((s['a'] as num? ?? 0))}',
                          style: mono(24, color: Colors.white)),
                    ]),
                  ),
            ],
          ),
        ),
      ],
    ];
  }

  // ---------- id ----------
  Widget _id(CardItem c) {
    final due = c.date('due');
    final label = c.s('dueLabel');
    return Panel(
      tag: 'I-01',
      title: 'DUE DATES',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (due == null)
          Text('NOTHING DUE', style: mono(40, color: Pal.muted))
        else ...[
          _big2(inDays(daysUntil(due)), label.isEmpty ? 'DUE' : label.toUpperCase(),
              // the card's own colour; the warning strip above already says it's soon
              color: daysUntil(due) <= 3 ? readable(c.main) : Colors.white),
          Text(dateLabel(due), style: pixel(10, color: Pal.muted)),
          const SizedBox(height: 16),
          () {
            final d = daysUntil(due);
            final reached = d > 7 ? -1 : d > 3 ? 0 : d > 1 ? 1 : d > 0 ? 2 : 3;
            return PixelTrack(
              nodes: [
                TrackNode(iconCalendar, '7 DAYS'),
                TrackNode(iconCalendar, '3 DAYS'),
                TrackNode(iconCalendar, 'TOMORROW'),
                TrackNode(iconExit, 'DUE'),
              ],
              reached: reached,
              color: readable(c.main),
              motion: store.flag('motion'),
            );
          }(),
        ],
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: SoftButton(
              label: due == null ? 'Set a due date' : 'Change',
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: due ?? DateTime.now().add(const Duration(days: 14)),
                  firstDate: DateTime.now().subtract(const Duration(days: 365)),
                  lastDate: DateTime.now().add(const Duration(days: 3650)),
                );
                if (d == null || !mounted) return;
                final l = await textDialog(context, 'WHAT IS DUE?', 'e.g. 2 books',
                    initial: label);
                store.update(c, (x) {
                  x.data['due'] = d.millisecondsSinceEpoch;
                  x.data['dueLabel'] = l ?? label;
                });
              },
            ),
          ),
          if (due != null) ...[
            const SizedBox(width: 8),
            Expanded(
              child: SoftButton(
                label: 'Done',
                onPressed: () => store.update(c, (x) {
                  x.data.remove('due');
                  x.data.remove('dueLabel');
                }),
              ),
            ),
          ],
        ]),
      ]),
    );
  }

  // ---------- ticket stub (like the design) ----------
  /// Tap the code itself to show it full screen (there's no Full button any more).
  Widget _tapFull(CardItem c, Widget code) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          buzz('tick');
          _swell();
          if (!store.flag('hintCodeDone')) {
            store.put('hintCodeDone', true);
            setState(() {});
          }
          openFullCode(context, store, c, person: _person, onPerson: (i) {
            if (mounted) setState(() => _person = i);
          });
        },
        // group tickets: swipe to the next person
        onHorizontalDragEnd: codesOf(c).length < 2
            ? null
            : (d) {
                final v = d.primaryVelocity ?? 0;
                if (v.abs() < 120) return;
                final to = _person + (v < 0 ? 1 : -1);
                if (to < 0 || to >= codesOf(c).length) return;
                buzz('click');
                setState(() => _person = to);
              },
        child: code,
      );

  Widget _stub(CardItem c) {
    final fg = subInk(c);
    final w = c.date('when');
    final admit = c.n('admit').toInt();
    final ink = codeInkOf(c), paper = codePaperOf(c);
    final codes = codesOf(c);
    if (_person >= codes.length) _person = 0;
    final now = codes[_person];
    final square = isSquare(now.format);
    final hasCode = now.code.trim().isNotEmpty;
    final pager = codes.length < 2
        ? null
        : CodePager(card: c, index: _person, ink: ink, onGo: (i) {
            buzz('click');
            setState(() => _person = i);
          });
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('SHOW AT THE DOOR', style: pixel(8, color: alpha(ink, 0.6))),
        const SizedBox(height: 4),
        // on a group ticket, the seat of whoever's code is showing
        Text(
            seatListOf(c).isEmpty
                ? c.name
                : codes.length > 1 && seatListOf(c).length == codes.length
                    ? seatListOf(c)[_person]
                    : seatListOf(c).join(' · '),
            style: ui(24, weight: FontWeight.w800, color: ink, height: 1.05)),
        const SizedBox(height: 4),
        Text(
            [
              if (c.s('screen').isNotEmpty) c.s('screen'),
              if (w != null) '${two(w.hour)}:${two(w.minute)}',
            ].join(' · '),
            style: ui(14, color: alpha(ink, 0.65))),
      ],
    );
    return ClipPath(
      clipper: TicketClipper(notchY: 179, radius: cornerOf(c, 26)),
      child: Column(children: [
        SizedBox(
          height: 170,
          child: ClipRRect(
            borderRadius: BorderRadius.vertical(top: Radius.circular(cornerOf(c, 26))),
            child: CardSurface(
              card: c,
              store: store,
              radius: 0,
              // the gold rim follows the ticket's rounded top
              corners: BorderRadius.vertical(top: Radius.circular(cornerOf(c, 26))),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Tag('${store.labelOf(c, ticketKindOf(c).label)}${admit > 0 ? ' · ADMIT $admit' : ''}',
                            color: alpha(Colors.black, 0.35), fg: Colors.white),
                        const Spacer(),
                        Text(c.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: nameStyle(c, 32, nameInk(c))),
                        const SizedBox(height: 6),
                        Text('AUTO-ARCHIVES AFTER THE SHOW', style: pixel(7, color: fg)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Align(
                    alignment: Alignment.topRight,
                    child: showsLogo(c) ? ticketIcon(c, 72, fg) : const SizedBox.shrink(),
                  ),
                ]),
              ),
            ),
          ),
        ),
        // perforation
        SizedBox(
          height: 18,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(child: ColoredBox(color: paper)),
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: LayoutBuilder(
                  builder: (context, box) => Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate((box.maxWidth / 10).floor(),
                        (_) => Container(width: 5, height: 2, color: alpha(ink, 0.25))),
                  ),
                ),
              ),
            ),
          ]),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 6, 16, 16),
          decoration: BoxDecoration(
            color: paper,
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(cornerOf(c, 26))),
          ),
          child: !hasCode
              ? info
              : square
                  ? Row(children: [
                      SizedBox(
                        width: 132,
                        child: _tapFull(c, BarcodeView(
                          code: now.code,
                          format: now.format,
                          height: 60,
                          numberSize: 8,
                          quiet: 4,
                          ink: ink,
                          paper: paper,
                          hideNumber: true,
                        )),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          info,
                          if (pager != null) pager,
                        ]),
                      ),
                    ])
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      info,
                      const SizedBox(height: 10),
                      _tapFull(c, BarcodeView(
                        code: now.code,
                        format: now.format,
                        height: _big ? 120 : 80,
                        quiet: 6,
                        ink: ink,
                        paper: paper,
                        hideNumber: store.flag('hideNumbers'),
                      )),
                      if (pager != null) Center(child: pager),
                    ]),
        ),
      ]),
    );
  }

  bool _isOver(CardItem c) => c.date('when')?.isBefore(DateTime.now()) ?? false;

  Widget _actions(CardItem c) {
    final w = c.date('when');
    final venue = c.s('venue');
    Widget tile(IconData icon, String label, Color tint, VoidCallback onTap) => Expanded(
          child: Pressable(
            onTap: () {
              _tapFeedback();
              onTap();
            },
            child: Container(
              height: 84,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [alpha(tint, 0.42), alpha(tint, 0.10)],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: alpha(tint, 0.6)),
                boxShadow: [BoxShadow(color: alpha(tint, 0.22), blurRadius: 18, offset: const Offset(0, 8))],
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
                  child: Icon(icon, color: onColor(tint), size: 19),
                ),
                const SizedBox(height: 7),
                Text(label, style: ui(13, weight: FontWeight.w800, color: Colors.white)),
              ]),
            ),
          ),
        );
    void nope(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    return Row(children: [
      tile(Icons.place_outlined, 'Directions', c.main, () async {
        if (venue.isEmpty) {
          nope('ADD A VENUE FIRST (EDIT TICKET)');
          return;
        }
        try {
          await AndroidIntent(
                  action: 'action_view', data: Uri.encodeFull('geo:0,0?q=$venue'))
              .launch();
        } catch (_) {
          nope('NO MAPS APP FOUND');
        }
      }),
      const SizedBox(width: 8),
      tile(Icons.calendar_month_outlined, 'Calendar', Color.lerp(c.main, c.second, 0.5)!, () async {
        if (w == null) {
          nope('SET A DATE FIRST (EDIT TICKET)');
          return;
        }
        final end = ShowTimes(c).end ?? w.add(const Duration(hours: 2));
        try {
          await AndroidIntent(
            action: 'android.intent.action.INSERT',
            data: 'content://com.android.calendar/events',
            arguments: <String, dynamic>{
              'title': c.name,
              'beginTime': w.millisecondsSinceEpoch,
              'endTime': end.millisecondsSinceEpoch,
              'eventLocation': venue,
              'description': [
                if (seatListOf(c).isNotEmpty) 'Seats: ${seatListOf(c).join(', ')}',
                if (c.s('ref').isNotEmpty) 'Booking ref: ${c.s('ref')}',
                'Added from COUNTER',
              ].join('\n'),
            },
          ).launch();
        } catch (_) {
          nope('NO CALENDAR APP FOUND');
        }
      }),
      const SizedBox(width: 8),
      tile(Icons.ios_share_rounded, 'Share', c.second, () async {
        final text = [
          c.name,
          if (w != null) dateTimeLabel(w),
          if (venue.isNotEmpty) venue,
          if (seatListOf(c).isNotEmpty) 'Seats ${seatListOf(c).join(', ')}',
        ].join('\n');
        try {
          await SharePlus.instance.share(ShareParams(text: text));
        } catch (_) {}
      }),
    ]);
  }

  Widget _details(CardItem c) {
    final w = c.date('when');
    final rows = <List<String>>[
      if (c.n('admit') > 0) ['Admit', '${c.n('admit').toInt()}'],
      ['Event', c.name],
      if (c.s('format2').isNotEmpty) ['Format', c.s('format2')],
      if (w != null) ['Date', dateLabel(w)],
      if (w != null) ['Time', '${two(w.hour)}:${two(w.minute)}'],
      if (c.n('runtime') > 0) ['Runtime', '${c.n('runtime').toInt()} min'],
      if (c.s('venue').isNotEmpty) ['Venue', c.s('venue')],
      if (c.s('screen').isNotEmpty) ['Screen', c.s('screen')],
      if (c.s('seats').isNotEmpty) ['Seats', c.s('seats')],
      if (c.s('rating').isNotEmpty) ['Rating · language', c.s('rating')],
      if (c.s('bookedBy').isNotEmpty) ['Booked by', c.s('bookedBy')],
      if (c.s('ref').isNotEmpty) ['Booking ref', c.s('ref')],
      if (c.n('price') > 0) ['Paid', aed(c.n('price'))],
      if (c.s('parking').isNotEmpty) ['Parking · transport', c.s('parking')],
      for (final f in ticketKindOf(c).fields)
        if (!['screen', 'format2', 'rating', 'plan'].contains(f.key) && c.s(f.key).isNotEmpty)
          [f.label[0] + f.label.substring(1).toLowerCase(), c.s(f.key)],
    ];
    return Panel(
      tag: 'D-01',
      title: 'DETAILS',
      trailing: c.isPast
          ? Text('KEPT', style: pixel(9, color: Pal.muted))
          : GestureDetector(
              onTap: () => openAddCard(context, store, editing: c),
              child: Text('TAP TO EDIT', style: pixel(9, color: c.main)),
            ),
      child: Column(children: [
        for (final r in rows)
          Container(
            constraints: const BoxConstraints(minHeight: 44),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pal.line))),
            padding: const EdgeInsets.symmetric(vertical: 10),
            // every value starts on the same line, long ones wrap under themselves
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text(r[0], style: ui(14, color: Pal.muted))),
              Expanded(
                child: Text(r[1], style: ui(15, weight: FontWeight.w700, color: Colors.white)),
              ),
            ]),
          ),
      ]),
    );
  }

  // ---------- ticket: live status board, Flighty style ----------
  String _humanLeft(Duration d) {
    if (d.isNegative) return 'now';
    if (d.inDays >= 2) return '${d.inDays}d ${d.inHours % 24}h';
    if (d.inHours >= 1) return '${d.inHours}h ${two(d.inMinutes % 60)}m';
    return '${d.inMinutes}m ${two(d.inSeconds % 60)}s';
  }

  Widget _ticket(CardItem c) {
    final st = ShowTimes(c);
    final k = ticketKindOf(c);
    final now = DateTime.now();
    final stage = st.stage(now);
    final live = {
      'movie': 'NOW SHOWING',
      'concert': 'LIVE NOW',
      'sport': 'IN PLAY',
      'theatre': 'CURTAIN UP',
      'event': 'ON NOW',
      'park': 'PARK OPEN',
    }[k.id]!;
    final chips = ['UPCOMING', 'DOORS OPEN', live, 'ENDED'];
    final chipCol = [
      const Color(0xFF5B8DEF),
      Pal.good,
      c.main,
      Pal.muted,
    ][stage];
    String lead;
    String big;
    if (st.start == null) {
      lead = 'No date yet';
      big = 'Set a time';
    } else {
      switch (stage) {
        case 0:
          lead = st.doorsBefore.inMinutes > 0 ? 'Doors open in' : 'Starts in';
          big = _humanLeft((st.doorsBefore.inMinutes > 0 ? st.doors! : st.start!).difference(now));
          break;
        case 1:
          lead = 'Starts in';
          big = _humanLeft(st.start!.difference(now));
          break;
        case 2:
          lead = 'Ends in';
          big = _humanLeft(st.end!.difference(now));
          break;
        default:
          lead = 'Ended';
          big = hm(st.end);
      }
    }
    final leaveBy = st.doors?.subtract(Duration(minutes: c.n('travel', 30).toInt()));
    Widget tile(String label, String value) => Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(
            color: Pal.surface2,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: ui(12, weight: FontWeight.w600, color: Pal.muted)),
            const SizedBox(height: 4),
            Text(value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: ui(17, weight: FontWeight.w800, color: Colors.white, height: 1.15)),
          ]),
        );
    final seats = seatListOf(c);
    final where = [c.s('screen'), c.s('zone'), c.s('stand'), c.s('level')]
        .firstWhere((e) => e.isNotEmpty, orElse: () => '');
    final whereLabel = {
      'movie': 'Screen',
      'concert': 'Zone',
      'sport': 'Stand',
      'theatre': 'Level',
      'event': 'Hall',
      'park': 'Area',
    }[k.id]!;
    final tiles = <Widget>[
      if (st.start != null) tile('Date', dateLabel(st.start!)),
      if (c.s('venue').isNotEmpty) tile('Venue', c.s('venue')),
      if (where.isNotEmpty) tile(whereLabel, where),
      if (seats.isNotEmpty) tile(seats.length == 1 ? 'Seat' : 'Seats · ${seats.length}', seats.join('  ')),
      if (c.s('gate').isNotEmpty) tile('Gate', c.s('gate')),
      if (c.n('admit') > 0) tile('Admit', '${c.n('admit').toInt()}'),
    ];
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Pal.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Pal.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: alpha(chipCol, 0.16),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (stage == 2)
                _LiveDot(color: chipCol)
              else
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(color: chipCol, shape: BoxShape.circle),
                ),
              const SizedBox(width: 6),
              Text(chips[stage],
                  style: ui(12, weight: FontWeight.w800, color: chipCol, spacing: 0.4)),
            ]),
          ),
          const Spacer(),
          Icon(k.icon, size: 18, color: Pal.muted),
          const SizedBox(width: 6),
          Text(k.label[0] + k.label.substring(1).toLowerCase(),
              style: ui(13, weight: FontWeight.w600, color: Pal.muted)),
        ]),
        const SizedBox(height: 16),
        Text(lead, style: ui(17, weight: FontWeight.w600, color: Pal.muted)),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(big,
              style: ui(52, weight: FontWeight.w800, color: Colors.white, spacing: -2, height: 1.05)),
        ),
        if (stage == 0 && leaveBy != null && leaveBy.isAfter(now)) ...[
          const SizedBox(height: 4),
          Text('Leave by ${hm(leaveBy)} to get there for doors',
              style: ui(14, weight: FontWeight.w600, color: c.main)),
        ],
        const SizedBox(height: 22),
        if (st.start != null) ...[
          TicketTimeline(card: c, steps: ticketSteps(c, st), now: now),
          const SizedBox(height: 8),
          LiveToggle(store: store, card: c, steps: ticketSteps(c, st)),
        ],
        if (stage == 2 && _dimmed) ...[
          const SizedBox(height: 12),
          Text('Screen dimmed so you don\'t light up the row behind you',
              style: ui(13, color: Pal.muted)),
        ],
        if (tiles.isNotEmpty) ...[
          const SizedBox(height: 20),
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            // room for a two-line venue, whatever the phone or text size
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              mainAxisExtent: 28 + MediaQuery.textScalerOf(context).scale(58),
            ),
            children: tiles,
          ),
        ],
        const SizedBox(height: 16),
        VenueMap(card: c, color: c.main),
      ]),
    );
  }

  Widget _raw(CardItem c) {
    final enc = const JsonEncoder.withIndent('  ').convert({
      'id': c.id,
      'type': c.type,
      'code': c.code,
      'format': c.format,
      'shows': c.uses,
      'created': DateTime.fromMillisecondsSinceEpoch(c.created).toIso8601String(),
      'last': c.lastUsed == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(c.lastUsed!).toIso8601String(),
      'data': c.data,
    });
    return Panel(
      tag: 'R-01',
      title: 'RAW DATA',
      child: Text(enc, style: mono(18, color: Pal.muted, height: 1.2)),
    );
  }
}

class _LiveDot extends StatefulWidget {
  const _LiveDot({required this.color});
  final Color color;

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 12,
      height: 12,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Stack(alignment: Alignment.center, children: [
          Container(
            width: 7 + 6 * _c.value,
            height: 7 + 6 * _c.value,
            decoration: BoxDecoration(
              color: alpha(widget.color, 0.5 * (1 - _c.value)),
              shape: BoxShape.circle,
            ),
          ),
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
          ),
        ]),
      ),
    );
  }
}

class _LiveChip extends StatefulWidget {
  const _LiveChip({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  State<_LiveChip> createState() => _LiveChipState();
}

class _LiveChipState extends State<_LiveChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: alpha(Colors.black, 0.4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: alpha(Colors.white, 0.2)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        FadeTransition(
          opacity: _c,
          child: Container(width: 8, height: 8, color: widget.color),
        ),
        const SizedBox(width: 8),
        Text(widget.label, style: pixel(9)),
      ]),
    );
  }
}

class _PinRow extends StatefulWidget {
  const _PinRow({required this.pin});
  final String pin;

  @override
  State<_PinRow> createState() => _PinRowState();
}

class _PinRowState extends State<_PinRow> {
  bool _show = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => setState(() => _show = !_show),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
            color: Pal.panel,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Pal.line)),
        child: Row(children: [
          Text('PIN', style: pixel(10, color: Pal.muted)),
          const SizedBox(width: 14),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(_show ? widget.pin : '••••',
                  key: ValueKey(_show), style: mono(30, color: Colors.white)),
            ),
          ),
          Text(_show ? 'TAP TO HIDE' : 'TAP TO SHOW',
              style: pixel(9, color: Pal.muted)),
        ]),
      ),
    );
  }
}

// ---------- dialogs ----------

Future<double?> numberDialog(BuildContext context, String title, String hint) async {
  final ctl = TextEditingController();
  final v = await showDialog<double>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title, style: pixel(13)),
      content: TextField(
        controller: ctl,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: mono(36, color: Colors.white),
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (s) => Navigator.pop(d, double.tryParse(s.replaceAll(',', ''))),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
        FilledButton(
            onPressed: () =>
                Navigator.pop(d, double.tryParse(ctl.text.replaceAll(',', ''))),
            child: const Text('OK')),
      ],
    ),
  );
  return v;
}

Future<String?> textDialog(BuildContext context, String title, String hint,
    {String initial = ''}) async {
  final ctl = TextEditingController(text: initial);
  final v = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title, style: pixel(13)),
      content: TextField(
        controller: ctl,
        autofocus: true,
        style: ui(18, color: Colors.white),
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (s) => Navigator.pop(d, s.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Skip')),
        FilledButton(
            onPressed: () => Navigator.pop(d, ctl.text.trim()),
            child: const Text('OK')),
      ],
    ),
  );
  return v;
}


// ---------- stamp reward pass ----------

/// A pixel reward track, Gold Pass style: rows of stamp slots you climb, and
/// a chest at the end that shakes when it's ready and bursts when redeemed.
class StampPass extends StatelessWidget {
  const StampPass({
    super.key,
    required this.stamps,
    required this.total,
    required this.redeemed,
    required this.color,
    required this.design,
    this.motion = true,
    this.chest = true,
  });
  final int stamps;
  final int total;
  final int redeemed;
  final Color color;
  final StampDesign design;
  final bool motion;

  /// The reward chest at the end; off when the card has no reward.
  final bool chest;

  @override
  Widget build(BuildContext context) {
    // four to a row on a narrow phone, five otherwise
    return LayoutBuilder(builder: (context, box) => _board(box.maxWidth < 236 ? 4 : 5));
  }

  Widget _board(int perRow) {
    final rows = (total / perRow).ceil();
    return Column(children: [
      for (var r = 0; r < rows; r++) ...[
        Row(
          // snake: every other row runs right to left
          textDirection: r.isOdd ? TextDirection.rtl : TextDirection.ltr,
          children: [
            for (var k = 0; k < perRow; k++) ...[
              if (k > 0)
                Expanded(
                  child: Container(
                    height: 4,
                    color: r * perRow + k <= stamps ? color : Pal.line,
                  ),
                ),
              if (r * perRow + k < total)
                _StampNode(
                  index: r * perRow + k,
                  filled: r * perRow + k < stamps,
                  next: r * perRow + k == stamps,
                  color: color,
                  design: design,
                  motion: motion,
                )
              else
                const SizedBox(width: 44),
            ],
          ],
        ),
        if (r < rows - 1)
          Align(
            alignment: r.isOdd ? Alignment.centerLeft : Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 21),
              child: Container(
                width: 4,
                height: 14,
                color: (r + 1) * perRow <= stamps ? color : Pal.line,
              ),
            ),
          ),
      ],
      if (chest) ...[
        const SizedBox(height: 14),
        _Chest(
          ready: stamps >= total,
          redeemed: redeemed,
          color: color,
          motion: motion,
        ),
      ],
    ]);
  }
}

class _StampNode extends StatefulWidget {
  const _StampNode({
    required this.index,
    required this.filled,
    required this.next,
    required this.color,
    required this.design,
    required this.motion,
  });
  final int index;
  final bool filled;
  final bool next;
  final Color color;
  final StampDesign design;
  final bool motion;

  @override
  State<_StampNode> createState() => _StampNodeState();
}

class _StampNodeState extends State<_StampNode> with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 650), value: 1);

  @override
  void didUpdateWidget(covariant _StampNode old) {
    super.didUpdateWidget(old);
    if (!old.filled && widget.filled && widget.motion) _pop.forward(from: 0);
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    Widget box = AnimatedBuilder(
      animation: _pop,
      builder: (context, _) {
        final v = Curves.easeOutBack.transform(_pop.value.clamp(0.0, 1.0));
        // a stamp lands: drops in big and tilted, thunks down flat
        final scale = _pop.value < 1 ? 1.7 - 0.7 * v : 1.0;
        final tilt = (widget.index.isEven ? 1 : -1) * (0.06 + (1 - v) * 0.4);
        final flash = _pop.value < 1 ? (1 - _pop.value) : 0.0;
        return Transform.rotate(
          angle: widget.filled ? tilt : 0,
          child: Transform.scale(
            scale: scale,
            child: Container(
              decoration: BoxDecoration(
                boxShadow: widget.filled
                    ? [BoxShadow(color: alpha(c, 0.25 + flash * 0.6), blurRadius: 6 + 18 * flash)]
                    : null,
              ),
              child: widget.filled
                  ? PostageStamp(design: widget.design, size: 44, label: '${widget.index + 1}')
                  : SizedBox(
                      width: 44,
                      height: 52,
                      child: Stack(children: [
                        Positioned.fill(
                            child: PostageStamp(design: widget.design, size: 44, empty: true)),
                        Center(
                            child: Text('${widget.index + 1}',
                                style: mono(22, color: widget.next ? c : Pal.faint))),
                      ]),
                    ),
            ),
          ),
        );
      },
    );
    if (widget.next && widget.motion) box = Pulse(child: box);
    return box;
  }
}

class _Chest extends StatefulWidget {
  const _Chest({
    required this.ready,
    required this.redeemed,
    required this.color,
    required this.motion,
  });
  final bool ready;
  final int redeemed;
  final Color color;
  final bool motion;

  @override
  State<_Chest> createState() => _ChestState();
}

class _ChestState extends State<_Chest> with TickerProviderStateMixin {
  late final AnimationController _shake = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400));
  late final AnimationController _burst = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1600), value: 1);

  @override
  void initState() {
    super.initState();
    if (widget.ready && widget.motion) _shake.repeat();
  }

  @override
  void didUpdateWidget(covariant _Chest old) {
    super.didUpdateWidget(old);
    if (widget.ready && widget.motion && !_shake.isAnimating) _shake.repeat();
    if (!widget.ready && _shake.isAnimating) {
      _shake.stop();
      _shake.value = 0;
    }
    if (widget.redeemed > old.redeemed && widget.motion) _burst.forward(from: 0);
  }

  @override
  void dispose() {
    _shake.dispose();
    _burst.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color;
    return AnimatedBuilder(
      animation: Listenable.merge([_shake, _burst]),
      builder: (context, _) {
        final bursting = _burst.value < 1;
        // wiggle in short bursts, rest in between
        final t = _shake.value;
        final wiggle = widget.ready && t < 0.3 ? math.sin(t / 0.3 * math.pi * 6) * 0.08 : 0.0;
        return SizedBox(
          height: 120,
          child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
            if (bursting)
              Positioned.fill(
                child: CustomPaint(painter: _BurstPainter(_burst.value, c)),
              ),
            Transform.rotate(
              angle: wiggle,
              child: SizedBox(
                width: 110,
                height: 99,
                child: CustomPaint(
                  painter: _ChestArt(open: bursting, lit: widget.ready || bursting, color: c),
                ),
              ),
            ),
          ]),
        );
      },
    );
  }
}

const _chestShut = [
  '....................',
  '....oooooooooooo....',
  '...oWWWWWWWWWWWWo...',
  '..oWwwwwwwwwwwwwwo..',
  '.oWwwwwwwwwwwwwwwwo.',
  '.obbbbbbbbbbbbbbbbo.',
  '.oBBBBBBBggBBBBBBBo.',
  '.ooooooooGGoooooooo.',
  '.oWbWWWWgkkgWWWWbWo.',
  '.owbwwwwgkkgwwwwbwo.',
  '.owbwwwwwggwwwwwbwo.',
  '.owbwwwwwwwwwwwwbwo.',
  '.obbbbbbbbbbbbbbbbo.',
  '.oBBBBBBBBBBBBBBBBo.',
  '.owbwwwwwwwwwwwwbwo.',
  '.oooooooooooooooooo.',
  '..ssssssssssssssss..',
  '....................',
];
const _chestOpen = [
  '..oooooooooooooooo..',
  '.oWWWWWWWWWWWWWWWWo.',
  '.owbwwwwwwwwwwwwbwo.',
  '.obbbbbbbbbbbbbbbbo.',
  '.oooooooooooooooooo.',
  '...G....Y.....G.....',
  '.....Y.....G....Y...',
  '.oGGgGGGgGGGGgGGGGo.',
  '.oWbgGgggGGgggGgbWo.',
  '.owbwwwwgkkgwwwwbwo.',
  '.owbwwwwwggwwwwwbwo.',
  '.owbwwwwwwwwwwwwbwo.',
  '.obbbbbbbbbbbbbbbbo.',
  '.oBBBBBBBBBBBBBBBBo.',
  '.owbwwwwwwwwwwwwbwo.',
  '.oooooooooooooooooo.',
  '..ssssssssssssssss..',
  '....................',
];

/// A proper pixel treasure chest: wood in the card's colour, iron bands, a
/// gold lock, a shadow underneath; coins and sparkles when it opens. Faded
/// until the reward is ready.
class _ChestArt extends CustomPainter {
  _ChestArt({required this.open, required this.lit, required this.color});
  final bool open;
  final bool lit;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final g = open ? _chestOpen : _chestShut;
    final px = math.min(size.width / 20, size.height / 18);
    final ox = (size.width - px * 20) / 2, oy = (size.height - px * 18) / 2;
    final wood = Color.lerp(const Color(0xFF8A5A34), color, 0.35)!;
    Color tone(Color c) => lit ? c : Color.lerp(c, const Color(0xFF2A2830), 0.62)!;
    final pal = <String, Color>{
      'o': const Color(0xFF17120E),
      'w': tone(wood),
      'W': tone(Color.lerp(wood, Colors.white, 0.28)!),
      'b': tone(const Color(0xFF4A4752)),
      'B': tone(const Color(0xFF9A96A0)),
      'g': tone(const Color(0xFFE8B03C)),
      'G': tone(const Color(0xFFFFE08A)),
      'Y': tone(const Color(0xFFFFF6C8)),
      'k': const Color(0xFF17120E),
      's': const Color(0x55000000),
    };
    final p = Paint()..isAntiAlias = false;
    for (var y = 0; y < g.length; y++) {
      for (var x = 0; x < 20; x++) {
        final c = pal[g[y][x]];
        if (c == null) continue;
        p.color = c;
        canvas.drawRect(Rect.fromLTWH(ox + x * px, oy + y * px, px + 0.5, px + 0.5), p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ChestArt old) => old.open != open || old.lit != lit || old.color != color;
}

class _BurstPainter extends CustomPainter {
  _BurstPainter(this.t, this.color);
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final fade = (1 - t).clamp(0.0, 1.0);
    for (var i = 0; i < 18; i++) {
      final a = i / 18 * math.pi * 2;
      final dist = 20 + 110 * Curves.easeOut.transform(t) * (0.6 + (i % 3) * 0.2);
      final p = center + Offset(math.cos(a), math.sin(a) - 0.4 * t) * dist;
      final s = 7.0 - (i % 3) * 2;
      canvas.drawRect(
          Rect.fromCenter(center: p, width: s, height: s),
          Paint()..color = alpha(i.isEven ? color : Colors.white, fade));
    }
  }

  @override
  bool shouldRepaint(covariant _BurstPainter old) => old.t != t;
}


/// Fine diagonal lines on a card's signature strip.
class _SigStripes extends CustomPainter {
  _SigStripes(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 0.8;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var x = -size.height; x < size.width; x += 4) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), p);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SigStripes old) => old.color != color;
}


// ---------------------------------------------------------------------------
// The night, step by step: leave, doors, the show, home. Each kind of ticket
// gets its own steps (kick-off and half-time, curtain up and the interval…).
// ---------------------------------------------------------------------------

typedef TicketStep = ({String label, DateTime at, String sub});

List<TicketStep> ticketSteps(CardItem c, ShowTimes st) {
  final s = st.start!, d = st.doors!, e = st.end!;
  final travel = Duration(minutes: c.n('travel', 30).toInt());
  final show = e.difference(s);
  final seats = seatListOf(c);
  String where(List<String> keys) =>
      keys.map(c.s).where((x) => x.isNotEmpty).join(' · ');
  final out = <TicketStep>[
    (label: 'Leave', at: d.subtract(travel), sub: c.s('venue').isEmpty ? 'About ${travel.inMinutes} min to get there' : 'For ${c.s('venue')}'),
  ];
  switch (ticketKindOf(c).id) {
    case 'movie':
      final ads = Duration(minutes: c.n('ads', 20).toInt());
      out.addAll([
        (label: 'Doors open', at: d, sub: where(['screen'])),
        (label: 'Ads & trailers', at: s, sub: 'About ${ads.inMinutes} min. No need to rush'),
        (label: 'Film starts', at: s.add(ads), sub: seats.isEmpty ? '' : 'Seats ${seats.join(' ')}'),
        (label: 'Credits', at: e, sub: ''),
      ]);
      break;
    case 'sport':
      out.addAll([
        (label: 'Gates open', at: d, sub: where(['gate', 'stand'])),
        (label: 'Kick-off', at: s, sub: seats.isEmpty ? '' : 'Seats ${seats.join(' ')}'),
        (label: 'Half-time', at: s.add(show * 0.46), sub: ''),
        (label: 'Full time', at: e, sub: ''),
      ]);
      break;
    case 'theatre':
      out.addAll([
        (label: 'House opens', at: d, sub: where(['level'])),
        (label: 'Curtain up', at: s, sub: seats.isEmpty ? '' : 'Seats ${seats.join(' ')}'),
        (label: 'Interval', at: s.add(show * 0.45), sub: 'About 20 min'),
        (label: 'Curtain down', at: e, sub: ''),
      ]);
      break;
    case 'concert':
      out.addAll([
        (label: 'Doors', at: d, sub: where(['zone'])),
        (label: 'Show starts', at: s, sub: seats.isEmpty ? '' : 'Seats ${seats.join(' ')}'),
        (label: 'Ends', at: e, sub: 'Roughly'),
      ]);
      break;
    case 'park':
      out.addAll([
        (label: 'Gates open', at: s, sub: where(['zone'])),
        (label: 'Closes', at: e, sub: ''),
      ]);
      break;
    default:
      out.addAll([
        (label: 'Doors', at: d, sub: ''),
        (label: 'Starts', at: s, sub: seats.isEmpty ? '' : 'Seats ${seats.join(' ')}'),
        (label: 'Ends', at: e, sub: 'Roughly'),
      ]);
  }
  out.add((label: 'Home', at: e.add(travel), sub: 'About ${travel.inMinutes} min'));
  // drop doors when they're the same as the start (no separate doors time)
  return out.where((x) => !(x.label.startsWith('Doors') && !x.at.isBefore(s))).toList();
}

class TicketTimeline extends StatelessWidget {
  const TicketTimeline({super.key, required this.card, required this.steps, required this.now});
  final CardItem card;
  final List<TicketStep> steps;
  final DateTime now;

  /// How far through the gap between step i and the next we are, 0..1.
  double _p(int i) {
    if (i >= steps.length - 1) return now.isBefore(steps[i].at) ? 0 : 1;
    final a = steps[i].at, b = steps[i + 1].at;
    final t = b.difference(a).inSeconds;
    if (t <= 0) return now.isBefore(a) ? 0 : 1;
    return (now.difference(a).inSeconds / t).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final col = card.main;
    final next = steps.indexWhere((x) => x.at.isAfter(now));
    return Column(children: [
      for (var i = 0; i < steps.length; i++)
        SizedBox(
          height: 58,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: 66,
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(hm(steps[i].at),
                    style: mono(24, color: !steps[i].at.isAfter(now) ? Colors.white : (i == next ? Colors.white : Pal.muted))),
              ),
            ),
            SizedBox(
              width: 30,
              child: CustomPaint(
                painter: _RailPainter(
                  color: col,
                  first: i == 0,
                  last: i == steps.length - 1,
                  // upper half: the end of the previous gap; lower half: the start of this one
                  upper: i == 0 ? 0 : ((_p(i - 1) - 0.5) * 2).clamp(0.0, 1.0),
                  lower: (_p(i) * 2).clamp(0.0, 1.0),
                  state: !steps[i].at.isAfter(now) ? 2 : (i == next ? 1 : 0),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(steps[i].label,
                      style: ui(16, weight: FontWeight.w800, color: !steps[i].at.isAfter(now) || i == next ? Colors.white : alpha(Colors.white, 0.6))),
                  if (i == next)
                    Text('in ${_inWords(steps[i].at.difference(now))}', style: ui(13, weight: FontWeight.w700, color: col))
                  else if (steps[i].sub.isNotEmpty)
                    Text(steps[i].sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: ui(13, color: Pal.muted)),
                ]),
              ),
            ),
          ]),
        ),
    ]);
  }

  static String _inWords(Duration d) {
    if (d.inDays >= 1) return '${d.inDays}d ${d.inHours % 24}h';
    if (d.inHours >= 1) return '${d.inHours}h ${d.inMinutes % 60}m';
    if (d.inMinutes >= 1) return '${d.inMinutes} min';
    return 'under a minute';
  }
}

class _RailPainter extends CustomPainter {
  _RailPainter({required this.color, required this.first, required this.last, required this.upper, required this.lower, required this.state});
  final Color color;
  final bool first, last;
  final double upper, lower;
  final int state; // 0 to come, 1 next, 2 done

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2, y = 18.0;
    final off = Paint()..color = Pal.line..strokeWidth = 3;
    final on = Paint()..color = color..strokeWidth = 3;
    if (!first) {
      canvas.drawLine(Offset(x, 0), Offset(x, y), off);
      canvas.drawLine(Offset(x, 0), Offset(x, y * upper), on);
    }
    if (!last) {
      canvas.drawLine(Offset(x, y), Offset(x, size.height), off);
      canvas.drawLine(Offset(x, y), Offset(x, y + (size.height - y) * lower), on);
    }
    if (state == 2) {
      canvas.drawCircle(Offset(x, y), 7, Paint()..color = color);
    } else if (state == 1) {
      canvas.drawCircle(Offset(x, y), 12, Paint()..color = color.withValues(alpha: 0.25));
      canvas.drawCircle(Offset(x, y), 7, Paint()..color = Pal.surface);
      canvas.drawCircle(Offset(x, y), 7, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 3);
    } else {
      canvas.drawCircle(Offset(x, y), 6, Paint()..color = Pal.surface);
      canvas.drawCircle(Offset(x, y), 6, Paint()..color = Pal.muted..style = PaintingStyle.stroke..strokeWidth = 2);
    }
  }

  @override
  bool shouldRepaint(covariant _RailPainter old) =>
      old.upper != upper || old.lower != lower || old.state != state || old.color != color;
}

/// Puts the night on the lock screen and status bar as a live notification
/// that counts down to the next step (Live Updates on Android 16, the Now Bar
/// on Samsung phones that allow it). Off by default; it ends itself after Home.
class LiveToggle extends StatefulWidget {
  const LiveToggle({super.key, required this.store, required this.card, required this.steps});
  final Store store;
  final CardItem card;
  final List<TicketStep> steps;

  @override
  State<LiveToggle> createState() => _LiveToggleState();
}

class _LiveToggleState extends State<LiveToggle> {
  bool _open = false;
  String _allowed = 'old';

  CardItem get card => widget.card;
  Store get store => widget.store;

  List<String> get _show {
    final l = card.data['liveShow'];
    return l is List ? l.map((e) => e.toString()).toList() : List.of(liveParts);
  }

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final a = await Launch.i.liveAllowed();
    if (mounted) setState(() => _allowed = a);
  }

  Future<void> _push() async {
    if (card.data['live'] == true) await Launch.i.live(card, widget.steps, show: _show);
  }

  @override
  Widget build(BuildContext context) {
    final on = card.data['live'] == true;
    if (!widget.steps.last.at.isAfter(DateTime.now())) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 8, 10),
      decoration: BoxDecoration(color: Pal.surface2, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(Icons.notifications_active_outlined, size: 20, color: on ? card.main : Pal.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Live on your lock screen', style: ui(15, weight: FontWeight.w700, color: Colors.white)),
              Text('Counts down to the next step', style: ui(12, color: Pal.muted)),
            ]),
          ),
          IconButton(
            tooltip: 'Choose what it shows',
            onPressed: () => setState(() => _open = !_open),
            icon: Icon(_open ? Icons.expand_less_rounded : Icons.tune_rounded, size: 20, color: Pal.muted),
          ),
          Switch(
            value: on,
            activeTrackColor: card.main,
            onChanged: (v) async {
              if (v && !await Reminders.i.askPermission()) return;
              await store.update(card, (x) => x.data['live'] = v);
              await Launch.i.live(v ? card : null, widget.steps, show: _show);
              _check();
            },
          ),
        ]),
        // Android 16 decides whether it may become a Live Update; say so, and link there
        if (on && _allowed == 'no')
          GestureDetector(
            onTap: () async {
              await Launch.i.liveSettings();
              _check();
            },
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Live notifications are off for COUNTER. Tap to turn them on.',
                  style: ui(12.5, weight: FontWeight.w700, color: Pal.warn)),
            ),
          ),
        if (_open) ...[
          const SizedBox(height: 8),
          Text('SHOW IN THE NOTIFICATION', style: pixel(8, color: Pal.faint)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in liveParts)
              FilterChip(
                label: Text(liveLabels[k]!),
                selected: _show.contains(k),
                onSelected: (v) async {
                  final next = List<String>.of(_show);
                  v ? next.add(k) : next.remove(k);
                  await store.update(card, (x) => x.data['liveShow'] = next);
                  setState(() {});
                  _push();
                },
              ),
          ]),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () async {
                await Launch.i.liveSettings();
                _check();
              },
              child: Text('PHONE SETTINGS FOR LIVE NOTIFICATIONS', style: pixel(8, color: Pal.muted)),
            ),
          ),
        ],
      ]),
    );
  }
}


/// The COUNTER C as a hologram sticker: a rainbow foil that turns with the
/// tilt, the pixel C pressed into it.
class _HoloC extends CustomPainter {
  _HoloC(this.turn);
  final double turn;

  static const _c = [
    '....####....',
    '..##....##..',
    '..#......#..',
    '.#..........',
    '.#..........',
    '.#..........',
    '.#..........',
    '..#......#..',
    '..##....##..',
    '....####....',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // like a real card's hologram: mostly silver foil, with only a faint
    // play of colour that moves as you tilt
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(3));
    canvas.drawRRect(
      r,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFB9BCC4), Color(0xFFE6E8EC), Color(0xFFA9ADB6)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawRRect(
      r,
      Paint()
        ..shader = SweepGradient(
          transform: GradientRotation(turn),
          colors: const [
            Color(0x30B8E0FF), Color(0x30F7C8F0), Color(0x30FFF1B8), Color(0x30C8FFD9), Color(0x30B8E0FF),
          ],
        ).createShader(Offset.zero & size),
    );
    // fine diffraction lines across the foil
    final line = Paint()
      ..color = const Color(0x18FFFFFF)
      ..strokeWidth = 0.5;
    for (var i = -size.height; i < size.width; i += 2) {
      canvas.drawLine(Offset(i, size.height), Offset(i + size.height, 0), line);
    }
    // the C, pressed in: a slightly darker shape with a lighter edge below
    final px = size.width / 12;
    final top = (size.height - px * _c.length) / 2;
    final edge = Paint()..color = const Color(0x40FFFFFF);
    final ink = Paint()..color = const Color(0x33202028);
    for (var y = 0; y < _c.length; y++) {
      for (var x = 0; x < 12; x++) {
        if (_c[y][x] != '#') continue;
        canvas.drawRect(Rect.fromLTWH(x * px, top + y * px + 0.5, px + 0.2, px + 0.2), edge);
        canvas.drawRect(Rect.fromLTWH(x * px, top + y * px, px + 0.2, px + 0.2), ink);
      }
    }
    // a hairline border, like the edge of a foil sticker
    canvas.drawRRect(r.deflate(0.3), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..color = const Color(0x40000000));
  }

  @override
  bool shouldRepaint(covariant _HoloC old) => old.turn != turn;
}


/// The COUNTER C pressed into the card: a shadow along the top of each pixel
/// and light along the bottom, no ink.
class _EngravedC extends CustomPainter {
  const _EngravedC();

  @override
  void paint(Canvas canvas, Size size) {
    final px = size.width / 12;
    final top = (size.height - px * _HoloC._c.length) / 2;
    final dark = Paint()..color = const Color(0x80000000);
    final light = Paint()..color = const Color(0x38FFFFFF);
    final face = Paint()..color = const Color(0x29FFFFFF);
    for (var y = 0; y < _HoloC._c.length; y++) {
      for (var x = 0; x < 12; x++) {
        if (_HoloC._c[y][x] != '#') continue;
        final r = Rect.fromLTWH(x * px, top + y * px, px + 0.2, px + 0.2);
        canvas.drawRect(r.shift(Offset(0, -px * 0.35)), dark);
        canvas.drawRect(r.shift(Offset(0, px * 0.35)), light);
        canvas.drawRect(r, face);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EngravedC old) => false;
}
