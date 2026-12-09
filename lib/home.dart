import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'add_card.dart';
import 'card_view.dart';
import 'lock.dart';
import 'pixel.dart';
import 'search.dart';
import 'sounds.dart';
import 'settings.dart';
import 'stats.dart';
import 'store.dart';
import 'summary.dart';
import 'theme.dart';
import 'tickets.dart';
import 'types.dart';
import 'widgets.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.store});
  final Store store;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _tab = 0;
  bool _locked = false;
  Store get store => widget.store;

  late final SearchActions _act = SearchActions(
    openCard: (c) => openCard(context, store, c),
    goTab: (t) => setState(() => _tab = t),
    addCard: ({String? type, bool scan = false}) =>
        openAddCard(context, store, type: type, scan: scan),
    copyCsv: () {
      Clipboard.setData(ClipboardData(text: store.toCsv()));
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('EVERYTHING COPIED AS CSV · PASTE IT ANYWHERE')));
    },
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _locked = store.flag('lock');
    store.markOpened();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (store.pendingAdd) {
        store.pendingAdd = false;
        // let the onboarding finish dissolving first
        Future<void>.delayed(const Duration(milliseconds: 1000), () {
          if (mounted) openAddCard(context, store);
        });
      } else if (!_locked && store.flag('openSearch') && store.cards.isNotEmpty) {
        search();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      if (store.flag('lock') && !_locked) setState(() => _locked = true);
    }
    if (state == AppLifecycleState.resumed) {
      store.markOpened();
    }
  }

  void search({String? type}) => openSearch(context, store, _act, type: type);

  @override
  Widget build(BuildContext context) {
    final pages = [
      CardsPage(store: store, act: _act, onSearch: search),
      TicketsPage(store: store),
      StatsPage(store: store),
      SettingsPage(store: store, act: _act),
    ];
    final motion = store.flag('motion');
    return Stack(children: [
      Scaffold(
        body: Stack(children: [
          for (var i = 0; i < pages.length; i++)
            Positioned.fill(
              child: IgnorePointer(
                ignoring: i != _tab,
                child: AnimatedOpacity(
                  opacity: i == _tab ? 1 : 0,
                  duration: Duration(milliseconds: motion ? 260 : 0),
                  curve: Curves.easeOut,
                  child: AnimatedSlide(
                    offset: i == _tab ? Offset.zero : const Offset(0, 0.015),
                    duration: Duration(milliseconds: motion ? 320 : 0),
                    curve: Curves.easeOutCubic,
                    // pause the hidden tab's own animations, not the fade
                    child: TickerMode(enabled: i == _tab, child: pages[i]),
                  ),
                ),
              ),
            ),
        ]),
        bottomNavigationBar: _TabBar(
          index: _tab,
          accent: store.accent,
          onTap: (i) {
            haptic(store.flag('haptics'));
            if (i != _tab) sfx('tap');
            setState(() => _tab = i);
          },
        ),
      ),
      if (_locked)
        Positioned.fill(
          child: LockScreen(
            store: store,
            onUnlocked: () {
              setState(() => _locked = false);
              store.markOpened();
              if (store.flag('openSearch') && store.cards.isNotEmpty) search();
            },
          ),
        ),
    ]);
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.index, required this.onTap, required this.accent});
  final int index;
  final ValueChanged<int> onTap;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    const items = [
      ['CARDS', iconCards],
      ['TICKETS', null],
      ['STATS', iconStats],
      ['SETTINGS', iconSettings],
    ];
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF0E0D11),
        border: Border(top: BorderSide(color: Color(0xFF222029))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 70,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == index,
                    label: items[i][0] as String,
                    child: InkWell(
                      onTap: () => onTap(i),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 260),
                            curve: Curves.easeOutBack,
                            width: i == index ? 58 : 34,
                            height: 30,
                            decoration: BoxDecoration(
                              color: i == index ? Pal.ink : Colors.transparent,
                              borderRadius: BorderRadius.circular(15),
                            ),
                            alignment: Alignment.center,
                            child: PixelArt(
                              (items[i][1] as List<String>?) ?? cardTypes[5].icon,
                              size: 18,
                              ink: i == index ? Colors.black : Pal.muted,
                              accent: i == index ? Colors.black : Pal.muted,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(items[i][0] as String,
                              style: pixel(8,
                                  color: i == index ? Colors.white : Pal.muted)),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// COUNTER  15:42:07  ● OFFLINE        07 CARDS
class StatusStrip extends StatefulWidget {
  const StatusStrip({super.key, required this.store});
  final Store store;

  @override
  State<StatusStrip> createState() => _StatusStripState();
}

class _StatusStripState extends State<StatusStrip> {
  Timer? _t;
  DateTime _now = DateTime.now();
  bool _blink = true;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          _now = DateTime.now();
          _blink = !_blink;
        });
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
    final s = widget.store;
    final n = s.activeCards.length;
    return Row(children: [
      Tag('COUNTER', color: s.accent),
      const SizedBox(width: 8),
      Text('${two(_now.hour)}:${two(_now.minute)}:${two(_now.second)}',
          style: mono(20, color: Pal.ink)),
      const SizedBox(width: 10),
      AnimatedOpacity(
        opacity: _blink ? 1 : 0.2,
        duration: const Duration(milliseconds: 300),
        child: Container(width: 7, height: 7, color: Pal.good),
      ),
      const SizedBox(width: 6),
      Text('OFFLINE', style: pixel(9, color: Pal.muted)),
      const Spacer(),
      Text('${n.toString().padLeft(2, '0')} CARDS',
          style: pixel(9, color: Pal.muted)),
    ]);
  }
}

class CardsPage extends StatefulWidget {
  const CardsPage(
      {super.key, required this.store, required this.act, required this.onSearch});
  final Store store;
  final SearchActions act;
  final void Function({String? type}) onSearch;

  @override
  State<CardsPage> createState() => _CardsPageState();
}

class _CardsPageState extends State<CardsPage> {
  String? _open;
  String? _filter;
  Timer? _tick;

  /// Order fixed when the app opens (most used first) so the list never
  /// jumps while you use it. New cards go on top.
  late final Map<String, int> _rank = {
    for (final e in widget.store.sortedByUse(widget.store.activeCards).asMap().entries)
      e.value.id: e.key
  };

  Store get store => widget.store;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && store.upcomingTickets.isNotEmpty) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  List<CardItem> _visible() {
    final list = store.activeCards
        .where((c) => _filter == null || c.type == _filter)
        .toList();
    list.sort((a, b) {
      final ra = _rank[a.id], rb = _rank[b.id];
      if (ra == null && rb == null) return b.created.compareTo(a.created);
      if (ra == null) return -1;
      if (rb == null) return 1;
      return ra.compareTo(rb);
    });
    return list;
  }

  void _toggle(CardItem c) {
    haptic(store.flag('haptics'));
    sfx(_open != c.id ? 'open' : 'soft');
    final opening = _open != c.id;
    setState(() => _open = opening ? c.id : null);
    if (opening) store.markUsed(c);
  }

  void _actions(CardItem c) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.open_in_full_rounded),
            title: Text('Open ${c.name}', style: ui(16)),
            onTap: () {
              Navigator.pop(sheet);
              openCard(context, store, c);
            },
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text('Edit', style: ui(16)),
            onTap: () {
              Navigator.pop(sheet);
              openAddCard(context, store, editing: c);
            },
          ),
          ListTile(
            leading: const Icon(Icons.copy_rounded),
            title: Text('Duplicate', style: ui(16)),
            subtitle: Text('For a second family card, say', style: ui(13, color: Pal.muted)),
            onTap: () {
              Navigator.pop(sheet);
              final d = c.copy();
              final copy = CardItem(
                id: store.newId(),
                type: d.type,
                name: '${d.name} (copy)',
                code: d.code,
                format: d.format,
                color: d.color,
                color2: d.color2,
                note: d.note,
                data: d.data..remove('files'),
                created: DateTime.now().millisecondsSinceEpoch,
              );
              store.upsert(copy);
              sfx('stamp');
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Pal.warn),
            title: Text('Delete', style: ui(16, color: Pal.warn)),
            onTap: () {
              Navigator.pop(sheet);
              deleteWithUndo(context, store, c);
            },
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final cards = _visible();
        final data = store.opt('layout') == 'data';
        final types = cardTypes
            .where((t) => t.id != 'ticket' && store.activeCards.any((c) => c.type == t.id))
            .toList();
        final next = store.upcomingTickets.where((t) {
          final w = t.date('when');
          return w != null && w.difference(DateTime.now()).inDays < 7;
        }).toList();
        return SafeArea(
          bottom: false,
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    StatusStrip(store: store),
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(
                        child: Text('Cards',
                            style: ui(34,
                                weight: FontWeight.w800,
                                color: Colors.white,
                                spacing: -1)),
                      ),
                      IconButton(
                        tooltip: 'Scan a card',
                        onPressed: () => openAddCard(context, store, scan: true),
                        icon: PixelArt(iconScan, size: 20, ink: Pal.ink),
                      ),
                      IconButton(
                        tooltip: 'Add a card',
                        onPressed: () => openAddCard(context, store),
                        icon: PixelArt(iconPlus, size: 20, ink: Pal.ink),
                      ),
                    ]),
                    const SizedBox(height: 10),
                    _SearchBar(store: store, onTap: () => widget.onSearch(type: _filter)),
                    if (types.length > 1) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 36,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            _chip('ALL', null),
                            for (final t in types) _chip(t.label, t.id),
                          ],
                        ),
                      ),
                    ],
                    if (next.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _UpNext(store: store, c: next.first),
                    ],
                    const SizedBox(height: 14),
                  ]),
                ),
              ),
              if (store.activeCards.isEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
                  sliver: SliverToBoxAdapter(child: _Empty(store: store)),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, i) {
                        final c = cards[i];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _CardRow(
                            key: ValueKey(c.id),
                            store: store,
                            card: c,
                            index: i,
                            data: data,
                            open: _open == c.id,
                            dimmed: _open != null && _open != c.id,
                            onTap: () => _toggle(c),
                            onLongPress: () => _actions(c),
                          ),
                        );
                      },
                      childCount: cards.length,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _chip(String label, String? id) {
    final on = _filter == id;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () {
          haptic(store.flag('haptics'));
          setState(() {
            _filter = id;
            _open = null;
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? Pal.ink : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: on ? Pal.ink : Pal.line),
          ),
          child: Text(label, style: pixel(9, color: on ? Colors.black : Pal.ink)),
        ),
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.store, required this.onTap});
  final Store store;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Search everything',
      child: Pressable(
        onTap: onTap,
        child: Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: Pal.surface2,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Pal.line),
          ),
          child: Row(children: [
            PixelArt(iconSearch, size: 18, ink: Pal.muted),
            const SizedBox(width: 10),
            Expanded(
                child: Text('Search everything', style: ui(16, color: Pal.muted))),
            if (store.flag('commands'))
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                    border: Border.all(color: Pal.line),
                    borderRadius: BorderRadius.circular(4)),
                child: Text('/', style: mono(18, color: Pal.muted)),
              ),
          ]),
        ),
      ),
    );
  }
}

class _UpNext extends StatelessWidget {
  const _UpNext({required this.store, required this.c});
  final Store store;
  final CardItem c;

  @override
  Widget build(BuildContext context) {
    final w = c.date('when')!;
    final d = w.difference(DateTime.now());
    final fg = onColor(c.main);
    return Pressable(
      onTap: () => openCard(context, store, c),
      child: SizedBox(
        height: 150,
        child: LiveGradient(
          a: c.main,
          b: c.second,
          pattern: c.s('pattern', 'dots'),
          dither: store.flag('dither'),
          animate: store.flag('motion'),
          borderRadius: 26,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Tag(d.inHours < 24 ? 'UP NEXT · TODAY' : 'UP NEXT',
                        color: alpha(Colors.black, 0.35), fg: Colors.white),
                    const Spacer(),
                    Text(c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ui(24, weight: FontWeight.w800, color: fg)),
                    Text(
                        [dateTimeLabel(w), if (c.s('seats').isNotEmpty) c.s('seats')]
                            .join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: pixel(8, color: fg)),
                    const SizedBox(height: 6),
                    Text(d.inHours >= 48 ? 'IN ${d.inDays} DAYS' : 'IN ${countdown(d)}',
                        style: mono(36, color: fg)),
                  ],
                ),
              ),
              PixelArt(cardTypes[5].art, size: 70, ink: fg, accent: fg),
            ]),
          ),
        ),
      ),
    );
  }
}

class _CardRow extends StatefulWidget {
  const _CardRow({
    super.key,
    required this.store,
    required this.card,
    required this.index,
    required this.data,
    required this.open,
    required this.dimmed,
    required this.onTap,
    required this.onLongPress,
  });
  final Store store;
  final CardItem card;
  final int index;
  final bool data;
  final bool open;
  final bool dimmed;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  State<_CardRow> createState() => _CardRowState();
}

class _CardRowState extends State<_CardRow> with SingleTickerProviderStateMixin {
  late final AnimationController _in = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 520));

  @override
  void initState() {
    super.initState();
    if (!widget.store.flag('motion')) {
      _in.value = 1;
    } else {
      Future<void>.delayed(Duration(milliseconds: 50 * widget.index.clamp(0, 10)),
          () {
        if (mounted) _in.forward();
      });
    }
  }

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final c = widget.card;
    final open = widget.open;
    final a = c.main, b = c.second;
    final fg = open ? onColor(a) : Colors.white;
    final alert = alertOf(c);
    final blur = store.flag('blur') && widget.dimmed;
    final motion = store.flag('motion');

    final header = Pressable(
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(children: [
          CardChip.of(c),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ui(19, weight: FontWeight.w700, color: fg)),
                if (widget.data) ...[
                  const SizedBox(height: 3),
                  Text(summaryOf(c),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: pixel(8, color: open ? alpha(fg, 0.85) : Pal.muted)),
                ],
              ],
            ),
          ),
          if (alert != null && !open)
            Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.only(right: 10),
              color: Pal.warn,
            ),
          AnimatedRotation(
            duration: const Duration(milliseconds: 260),
            turns: open ? 0.5 : 0,
            child: Icon(Icons.expand_more_rounded, color: open ? fg : Pal.faint),
          ),
        ]),
      ),
    );

    final body = AnimatedSize(
      duration: Duration(milliseconds: motion ? 380 : 0),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: open
          ? Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(children: [
                BarcodeView(
                  code: c.code,
                  format: c.format,
                  height: 78,
                  quiet: store.number('quiet').toDouble(),
                  hideNumber: store.flag('hideNumbers'),
                ),
                if (alert != null) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Tag('⚠ $alert', color: alpha(Colors.black, 0.4), fg: Colors.white),
                  ),
                ],
                const SizedBox(height: 10),
                Row(children: [
                  if (c.type == 'stamps')
                    Expanded(
                      child: _quick('+1 STAMP', () {
                        HapticFeedback.mediumImpact();
                        store.update(c, (x) {
                          final t = x.n('total', 10).toInt();
                          final s = x.n('stamps').toInt();
                          x.data['stamps'] = s >= t ? t : s + 1;
                        });
                      }),
                    ),
                  if (c.type == 'stamps') const SizedBox(width: 8),
                  Expanded(
                    child: _quick('OPEN ›', () => openCard(context, store, c)),
                  ),
                ]),
              ]),
            )
          : const SizedBox(width: double.infinity),
    );

    return AnimatedBuilder(
      animation: _in,
      builder: (context, child) {
        final v = Curves.easeOutCubic.transform(_in.value);
        return Opacity(
          opacity: v,
          child: Transform.translate(offset: Offset(0, 20 * (1 - v)), child: child),
        );
      },
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 280),
        opacity: widget.dimmed ? 0.4 : 1,
        child: AnimatedScale(
          scale: blur ? 0.97 : 1,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            decoration: BoxDecoration(
              color: Pal.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: open ? alpha(a, 0.75) : Colors.transparent),
              boxShadow: open
                  ? [BoxShadow(color: alpha(a, 0.3), blurRadius: 40, offset: const Offset(0, 14))]
                  : null,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(21),
              child: Stack(children: [
                Positioned.fill(
                  child: AnimatedOpacity(
                    opacity: open ? 1 : 0,
                    duration: const Duration(milliseconds: 320),
                    child: open
                        ? LiveGradient(
                            a: a,
                            b: b,
                            pattern: c.s('pattern', 'dots'),
                            dither: store.flag('dither'),
                            animate: motion,
                            borderRadius: 0,
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
                Column(children: [header, body]),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _quick(String label, VoidCallback onTap) => Pressable(
        onTap: onTap,
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: alpha(Colors.black, 0.32),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: alpha(Colors.white, 0.25)),
          ),
          child: Text(label, style: pixel(10, color: Colors.white)),
        ),
      );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final types = cardTypes.where((t) => t.id != 'ticket').toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('No cards yet.',
            style: ui(26, weight: FontWeight.w800, color: Colors.white)),
        const SizedBox(height: 4),
        Text('Pick what you want to add first. It takes about ten seconds.',
            style: ui(15, color: Pal.muted, height: 1.4)),
        const SizedBox(height: 18),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          mainAxisSpacing: 14,
          crossAxisSpacing: 12,
          childAspectRatio: 0.78,
          children: [
            for (final t in types)
              Pressable(
                onTap: () => openAddCard(context, store, type: t.id),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Pal.panel,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: Pal.surface2),
                        ),
                        child: Center(
                          child: PixelArt(t.art,
                              size: 88, ink: Pal.ink, accent: store.accent),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(
                            text: '${t.title} ',
                            style: ui(14, weight: FontWeight.w700, color: Colors.white)),
                        TextSpan(text: t.examples, style: ui(14, color: Pal.muted)),
                      ]),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Deletes straight away and offers Undo for a few seconds.
void deleteWithUndo(BuildContext context, Store store, CardItem c) {
  store.delete(c.id);
  sfx('back');
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    duration: const Duration(seconds: 6),
    content: Text('${c.name.toUpperCase()} DELETED'),
    action: SnackBarAction(label: 'UNDO', onPressed: () => store.undoDelete()),
  ));
}

Future<bool> confirmDelete(BuildContext context, String name) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('DELETE ${name.toUpperCase()}?', style: pixel(13)),
      content: Text('It is only stored on this phone, so this cannot be undone.',
          style: ui(15, color: Pal.muted)),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
        TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text('Delete', style: ui(15, color: Pal.warn))),
      ],
    ),
  );
  return ok ?? false;
}
