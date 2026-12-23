import 'dart:ui' show ImageFilter;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'add_card.dart';
import 'scan.dart' show isPdf, scanPdfBytes;
import 'autobackup.dart';
import 'bulk.dart';
import 'editions.dart';
import 'konami.dart';
import 'material.dart';
import 'statement.dart';
import 'backup.dart';
import 'card_menu.dart';
import 'demo.dart';
import 'extras.dart';
import 'card_face.dart';
import 'faces.dart';
import 'fullscreen.dart';
import 'gestures.dart';
import 'today.dart';
import 'whatsnew.dart';
import 'perf.dart';
import 'platform.dart';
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
import 'tapshare.dart';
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
      say(context, '> COPIED EVERYTHING AS CSV. PASTE IT ANYWHERE.');
    },
    command: _command,
  );

  StreamSubscription<String>? _links;
  late final MotionGestures _motion;
  final _taps = TapCounter();

  /// Panic hide: vault shut, everything closed, lock screen up.
  void _panic() {
    if (!mounted) return;
    store.setVault(false);
    Navigator.of(context).popUntil((r) => r.isFirst);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      _tab = 0;
      _locked = true;
    });
  }

  /// Shake shortcut: opens whatever you picked in settings.
  void _shake(String action) {
    if (!mounted || _locked) return;
    switch (action) {
      case 'today':
        Navigator.of(context).popUntil((r) => r.isFirst);
        setState(() => _tab = 0);
        break;
      case 'search':
        search();
        break;
      case 'ticket':
        if (store.upcomingTickets.isNotEmpty) openCard(context, store, store.upcomingTickets.first);
        break;
      case 'top':
        final top = store.sortedByUse(store.activeCards);
        if (top.isNotEmpty) openCard(context, store, top.first);
        break;
      case 'panic':
        _panic();
        break;
    }
  }
  String? _pendingLink;
  DateTime? _pausedAt;

  Future<void> openVault() async {
    if (store.vaultOpen) {
      store.setVault(false);
      return;
    }
    if (await authenticate('Open the vault')) store.setVault(true);
  }

  void _command(String cmd) {
    switch (cmd) {
      case 'vault':
        openVault();
        break;
      case 'backup':
        runBackup(context, store);
        break;
      case 'restore':
        runRestore(context, store);
        break;
      case 'import':
        runImport(context, store);
        break;
      case 'ultra':
        store.put('ultra', true);
        break;
      case 'konami':
        playKonami(context, store);
        break;
      case 'statement':
        openStatement(context, store);
        break;
      case 'year':
        openYear(context, store);
        break;
    }
  }

  /// counter://search · scan · add · card/<id>
  Future<void> _link(String link) async {
    if (!mounted) return;
    if (_locked) {
      _pendingLink = link;
      return;
    }
    final u = Uri.tryParse(link);
    if (u == null) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    switch (u.host) {
      case 'tab':
        final t = int.tryParse(u.pathSegments.isEmpty ? '' : u.pathSegments.first);
        if (t != null && t >= 0 && t <= 4) setState(() => _tab = t);
        break;
      case 'image':
        // a screenshot shared into COUNTER: start a new card from it
        final shot = await Launch.i.takeFile();
        if (shot != null && mounted) await openAddCard(context, store, sharedImage: shot);
        break;
      case 'file':
        final bytes = await Launch.i.takeFile();
        if (bytes == null || !mounted) break;
        if (isPdf(bytes)) {
          // a PDF ticket or card: find its barcode and start a new card from that page
          final got = await working(context, '> READING THE PDF…', () => scanPdfBytes(bytes));
          if (!mounted) break;
          if (got == null) {
            say(context, '> READ THE FIRST PAGES. NO BARCODE.\n> SCREENSHOT THE CODE INSTEAD?');
          } else {
            await openAddCard(context, store, sharedImage: got.page);
          }
          break;
        }
        await importCounterBytes(context, store, bytes);
        break;
      case 'search':
        search();
        break;
      case 'scan':
        openAddCard(context, store, scan: true);
        break;
      case 'add':
        openAddCard(context, store);
        break;
      case 'shared':
        // cards from another phone, by tapping phones (NFC): one, or a few
        // joined with ~
        if (u.pathSegments.isEmpty) return;
        final got = [
          for (final part in u.pathSegments.first.split('~'))
            if (decodeShared(sharePrefix + part, store.newId()) case final c?) c,
        ];
        if (got.isEmpty || !mounted) return;
        final saved = await showReceived(context, store, got);
        if (saved.isEmpty || !mounted) return;
        buzz('heavy');
        sfx('stamp');
        if (saved.length == 1) openCard(context, store, saved.first);
        break;
      case 'card':
        if (u.pathSegments.isEmpty) return;
        final c = store.byId(u.pathSegments.first);
        if (c == null) return;
        if (c.data['vault'] == true && !store.vaultOpen) {
          if (!await authenticate('Open ${c.name}')) return;
          store.setVault(true);
        }
        if (mounted) openCard(context, store, c);
        break;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _locked = store.flag('lock');
    _tab = const {'today': 0, 'cards': 1, 'tickets': 2}[store.opt('startTab')] ?? 0;
    // nothing added yet: land on Cards, where the first-card screen is
    if (store.all.isEmpty) _tab = 1;
    store.markOpened();
    _links = Launch.i.links.listen(_link);
    _motion = MotionGestures(store: store, onPanic: _panic, onShake: _shake)..sync();
    store.addListener(_motion.sync);
    // opening straight into search: the tabs stay covered in black for as long
    // as search is open, so nothing loads, switches or shifts behind the blur
    _cover = !_locked &&
        !store.pendingAdd &&
        (store.flag('openSearch') || store.opt('startTab') == 'search') &&
        store.cards.isNotEmpty;
    // under search sits Cards from the first frame (unless you picked a tab to
    // open on), so nothing switches behind the blur
    if (_cover && const {'today', 'search'}.contains(store.opt('startTab'))) _tab = 1;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // opened by a link (an NFC tag, a shortcut, the widget, a shared card):
      // go exactly there, and skip opening into search and the usual prompts
      final launch = await Launch.i.initial();
      if (!mounted) return;
      if (launch != null) {
        if (_cover) setState(() => _cover = false);
        await _link(launch);
        maybeAutoBackup(store);
        return;
      }
      if (_cover) {
        search(instant: true).then((_) {
          // the usual prompts wait until you're done searching
          if (!mounted) return;
          setState(() => _cover = false);
          if (store.number('seenWhatsNew') < whatsNewVersion) {
            maybeShowWhatsNew(context, store);
          } else {
            maybeNudgeBackup(context, store);
          }
        });
      } else if (store.pendingAdd) {
        store.pendingAdd = false;
        // let the onboarding finish dissolving first
        Future<void>.delayed(const Duration(milliseconds: 1000), () {
          if (mounted) openAddCard(context, store);
        });
      } else if (store.number('seenWhatsNew') < whatsNewVersion && store.all.isNotEmpty && !_locked) {
        // first open after an update: say what's new, then carry on as usual
        maybeShowWhatsNew(context, store).then((_) {
          if (mounted && store.flag('openSearch') && store.cards.isNotEmpty) search();
        });
      } else if (!_locked) {
        // a month without a backup: ask first, then carry on into search
        maybeNudgeBackup(context, store).then((_) {
          if (mounted &&
              (store.flag('openSearch') || store.opt('startTab') == 'search') &&
              store.cards.isNotEmpty &&
              !searchShowing) {
            search();
          }
        });
      }
      maybeAutoBackup(store);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _links?.cancel();
    store.removeListener(_motion.sync);
    _motion.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _pausedAt ??= DateTime.now();
      if (store.vaultOpen) store.setVault(false);
      if (store.flag('lock') && !_locked && store.number('autoLockMin') == 0) {
        setState(() => _locked = true);
      }
    }
    if (state == AppLifecycleState.resumed) {
      store.refreshSaver().then((_) {
        if (mounted) setState(() {});
      });
      Perf.touch();
      final away = _pausedAt == null ? 0 : DateTime.now().difference(_pausedAt!).inMinutes;
      _pausedAt = null;
      if (store.flag('lock') && !_locked && away >= store.number('autoLockMin')) {
        setState(() => _locked = true);
      }
      store.markOpened();
      // switching back to COUNTER never pops search open; "Open in search" is for a fresh launch only
    }
  }

  bool _cover = false;

  Future<void> search({String? type, bool instant = false}) =>
      openSearch(context, store, _act, type: type, instant: instant);

  /// Tabs switched off in Settings. Cards and Settings always stay.
  Set<int> get _hiddenTabs => {
        if (!store.flag('tabToday')) 0,
        if (!store.flag('tabStats')) 3,
      };

  @override
  Widget build(BuildContext context) {
    // landed on a tab that's switched off: go to Cards instead
    if (_hiddenTabs.contains(_tab)) _tab = 1;
    final pages = [
      TodayPage(store: store, onSearch: () => search(), onAdd: () => openAddCard(context, store)),
      CardsPage(store: store, act: _act, onSearch: search, onVault: openVault),
      TicketsPage(store: store),
      StatsPage(store: store),
      SettingsPage(store: store, act: _act),
    ];
    final motion = store.flag('motion');
    return Stack(children: [
      Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) {
          final mode = store.opt('panic');
          if (mode == 'triple_any' || (mode == 'triple_top' && e.position.dy < 120)) {
            if (_taps.tap()) {
              buzz('heavy');
              _panic();
            }
          }
        },
        child: Scaffold(
        // Only the open tab is laid out and painted. The others stay alive offstage
        // (scroll position and state kept) but cost nothing, and the tab you leave
        // vanishes at once, so you never see it under the one you picked.
        body: Stack(children: [
          for (var i = 0; i < pages.length; i++)
            Positioned.fill(
              child: Offstage(
                offstage: i != _tab,
                child: TickerMode(
                  enabled: i == _tab,
                  // same widget whether open or not, so a tab keeps its state
                  child: _TabFade(active: i == _tab, motion: motion, blur: motion && store.flag('tabBlur') && store.flag('blur'), child: RepaintBoundary(child: HoldWhileHidden(child: pages[i]))),
                ),
              ),
            ),
        ]),
        bottomNavigationBar: _TabBar(
          index: _tab,
          accent: store.tint,
          hidden: _hiddenTabs,
          onTap: (i) {
            haptic(store.flag('haptics'));
            if (i != _tab) sfx('tap');
            setState(() => _tab = i);
          },
        ),
      ),
      ),
      if (_cover) const Positioned.fill(child: ColoredBox(color: Colors.black)),
      if (_locked)
        Positioned.fill(
          child: LockScreen(
            store: store,
            onUnlocked: () {
              setState(() => _locked = false);
              store.markOpened();
              final pl = _pendingLink;
              _pendingLink = null;
              if (pl != null) {
                _link(pl);
                return;
              }
              if (store.flag('openSearch') && store.cards.isNotEmpty) search(instant: true);
            },
          ),
        ),
    ]);
  }
}

/// Fades and lifts a tab in when it becomes the open one.
class _TabFade extends StatefulWidget {
  const _TabFade({required this.active, required this.motion, required this.blur, required this.child});
  final bool active, motion, blur;
  final Widget child;

  @override
  State<_TabFade> createState() => _TabFadeState();
}

class _TabFadeState extends State<_TabFade> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 180), value: 1);

  @override
  void didUpdateWidget(_TabFade old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) {
      if (widget.motion) {
        _c.forward(from: 0);
      } else {
        _c.value = 1;
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) {
          final t = Curves.easeOutCubic.transform(_c.value);
          Widget w = Transform.translate(offset: Offset(0, 8 * (1 - t)), child: child);
          // a split-second soft focus as the tab arrives, gone by the time it's in place
          if (widget.blur && t < 1) {
            final b = 6 * (1 - t);
            w = ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: b, sigmaY: b), child: w);
          }
          return Opacity(opacity: t, child: w);
        },
      );
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.index, required this.onTap, required this.accent, this.hidden = const {}});
  final int index;
  final ValueChanged<int> onTap;
  final Color accent;

  /// Tabs switched off in Settings (by their real index).
  final Set<int> hidden;

  @override
  Widget build(BuildContext context) {
    const items = [
      ['TODAY', iconToday],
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
                if (!hidden.contains(i))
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
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOutCubic,
                            width: i == index ? 58 : 34,
                            height: 30,
                            decoration: BoxDecoration(
                              // the selected tab wears your accent
                              color: i == index ? Theme.of(context).colorScheme.primary : Colors.transparent,
                              borderRadius: BorderRadius.circular(15),
                            ),
                            alignment: Alignment.center,
                            child: PixelArt(
                              (items[i][1] as List<String>?) ?? cardTypes[5].icon,
                              size: 18,
                              ink: i == index ? Theme.of(context).colorScheme.onPrimary : Pal.muted,
                              accent: i == index ? Theme.of(context).colorScheme.onPrimary : Pal.muted,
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
  bool _airplane = false;

  Future<void> _checkAirplane() async {
    final a = await Launch.i.airplaneMode();
    if (mounted && a != _airplane) setState(() => _airplane = a);
  }

  @override
  void initState() {
    super.initState();
    _checkAirplane();
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      if (t.tick % 10 == 0 && mounted && Perf.visible(context)) _checkAirplane();
      if (mounted && Perf.visible(context)) {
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
      Tag(kDev ? 'COUNTER DEV' : 'COUNTER', color: s.tint),
      const SizedBox(width: 8),
      Text(
          clock24
              ? '${two(_now.hour)}:${two(_now.minute)}:${two(_now.second)}'
              : '${_now.hour % 12 == 0 ? 12 : _now.hour % 12}:${two(_now.minute)}:${two(_now.second)}',
          style: mono(20, color: Pal.ink)),
      if (!clock24) ...[
        const SizedBox(width: 4),
        Text(_now.hour < 12 ? 'AM' : 'PM', style: pixel(9, color: Pal.muted)),
      ],
      const SizedBox(width: 10),
      AnimatedOpacity(
        opacity: _blink ? 1 : 0.2,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        child: Container(width: 7, height: 7, color: Pal.good),
      ),
      const SizedBox(width: 6),
      Text(_airplane ? 'OFFLINE · AS ALWAYS' : 'OFFLINE', style: pixel(9, color: Pal.muted)),
      const Spacer(),
      Text('${n.toString().padLeft(2, '0')} CARDS',
          style: pixel(9, color: Pal.muted)),
    ]);
  }
}

class CardsPage extends StatefulWidget {
  const CardsPage(
      {super.key,
      required this.store,
      required this.act,
      required this.onSearch,
      required this.onVault});
  final Store store;
  final SearchActions act;
  final void Function({String? type}) onSearch;
  final VoidCallback onVault;

  @override
  State<CardsPage> createState() => _CardsPageState();
}

class _CardsPageState extends State<CardsPage> {
  String? _open;
  String? _filter;
  String? _folder;
  static const _recent = '__recent';
  bool _hideSuggest = false;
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
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || store.upcomingTickets.isEmpty || !Perf.visible(context)) return;
      if (Perf.shouldTick(t.tick, store.upcomingTickets.map((c) => c.date('when')))) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  /// The last card of a type or folder can go while you're filtering by it
  /// (deleted, archived, moved). Its chip goes too, so go back to all cards
  /// instead of leaving an empty page with no way out.
  void _dropEmptyFilter() {
    if (_folder != null && !store.folders.contains(_folder)) _folder = null;
    if (_filter == null) return;
    final types = {for (final c in store.activeCards) if (c.type != 'ticket') c.type};
    final chips = types.length > 1 || store.folders.isNotEmpty;
    if (!chips || (_filter != _recent && !types.contains(_filter))) _filter = null;
  }

  List<CardItem> _visible() {
    // RECENT: the cards you've shown in the last 30 days, most recent first.
    // A view only: your own order and the pins stay as they are
    if (_filter == _recent) {
      final since = DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;
      final l = store.activeCards.where((c) => (c.lastUsed ?? 0) >= since).toList()
        ..sort((a, b) => (b.lastUsed ?? 0).compareTo(a.lastUsed ?? 0));
      return l;
    }
    final list = store.activeCards
        .where((c) => _filter == null || c.type == _filter)
        .where((c) => _folder == null || c.s('folder') == _folder)
        .toList();
    // your own arranged order wins when you've chosen it
    if (store.opt('cardOrder') == 'manual') return store.sortedByUse(list);
    list.sort((a, b) {
      final pa = a.data['pinned'] == true ? 0 : 1;
      final pb = b.data['pinned'] == true ? 0 : 1;
      if (pa != pb) return pa.compareTo(pb);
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
    if (opening && store.flag('countOnOpen')) _used(c);
  }

  /// Counts a use, with a quick undo in case it was a mis-tap.
  void _used(CardItem c) {
    final before = totalShows(store);
    store.markUsed(c);
    final earned = store.flag('unlockEditions') ? editionEarned(before, before + 1) : null;
    if (earned != null) {
      // a new edition: this beats the usual "counted" bar
      buzz('heavy');
      sfx('stamp');
      final m = ScaffoldMessenger.of(context);
      m.hideCurrentSnackBar();
      final bar = m.showSnackBar(SnackBar(
        duration: const Duration(seconds: 5),
        content: Text('NEW EDITION UNLOCKED · ${earned.toUpperCase()} · TRY IT IN EDIT → LOOK'),
      ));
      Timer(const Duration(seconds: 5), bar.close);
      return;
    }
    // counted quietly: no stamp or bar over the card
  }

  void _actions(CardItem c) => showCardMenu(context, store, c);

  @override
  Widget build(BuildContext context) {
    return ShownBuilder(
      listenable: store,
      builder: (context, _) {
        _dropEmptyFilter();
        final cards = _visible();
        final layout = store.opt('layout');
        if (layout == 'minimal') {
          const order = ['points', 'stamps', 'member', 'gift', 'id', 'ticket'];
          // grouped by type; inside a group, the order you already see (yours or automatic)
          final pos = {for (var i = 0; i < cards.length; i++) cards[i].id: i};
          cards.sort((a, b) {
            final t = order.indexOf(a.type).compareTo(order.indexOf(b.type));
            return t != 0 ? t : pos[a.id]!.compareTo(pos[b.id]!);
          });
        }
        final data = layout == 'data';
        final wide = MediaQuery.of(context).size.width >= 700;
        final folders = store.folders;
        final sug = store.flag('suggest') && !_hideSuggest ? suggestNow(store) : null;
        final types = cardTypes
            .where((t) => t.id != 'ticket' && store.activeCards.any((c) => c.type == t.id))
            .toList();
        return SafeArea(
          bottom: false,
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    if (store.flag('statusStrip')) ...[
                      StatusStrip(store: store),
                      const SizedBox(height: 14),
                    ],
                    Row(children: [
                      Expanded(
                        child: Text('Cards',
                            style: ui(34,
                                weight: FontWeight.w800,
                                color: Colors.white,
                                spacing: -1)),
                      ),
                      IconButton(
                        tooltip: 'Add a card',
                        onPressed: () => openAddCard(context, store),
                        icon: PixelArt(iconPlus, size: 20, ink: Pal.ink),
                      ),
                    ]),
                    const SizedBox(height: 10),
                    _SearchBar(store: store, onTap: () => widget.onSearch(type: _filter)),
                    if (store.vaultOpen) ...[
                      const SizedBox(height: 10),
                      Pressable(
                        onTap: widget.onVault,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: alpha(Pal.good, 0.1),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: alpha(Pal.good, 0.5)),
                          ),
                          child: Row(children: [
                            const Icon(Icons.lock_open_rounded, size: 18, color: Pal.good),
                            const SizedBox(width: 10),
                            Expanded(child: Text('VAULT OPEN', style: pixel(10, color: Pal.good))),
                            Text('TAP TO LOCK', style: pixel(8, color: Pal.muted)),
                          ]),
                        ),
                      ),
                    ],
                    if (sug != null) ...[
                      const SizedBox(height: 12),
                      SuggestBar(
                        store: store,
                        s: sug,
                        onOpen: () => openCard(context, store, sug.card),
                        onHide: () => setState(() => _hideSuggest = true),
                      ),
                    ],
                    if (types.length > 1 || folders.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 36,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            _chip('ALL', null),
                            if (store.activeCards.any((c) => c.lastUsed != null)) _chip('RECENT', _recent),
                            if (types.length > 1)
                              for (final t in types) _chip(t.label, t.id),
                            for (final f in folders) _folderChip(f),
                          ],
                        ),
                      ),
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
              // a filter with nothing in it says so, instead of an empty page
              else if (cards.isEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 30, 20, 30),
                  sliver: SliverToBoxAdapter(
                    child: Text(
                        _filter == _recent
                            ? '> NOTHING SHOWN IN THE LAST 30 DAYS.\n> THE CARDS YOU USE WILL GATHER HERE.'
                            : '> NO CARDS HERE YET.',
                        style: mono(17, color: Pal.muted, height: 1.4)),
                  ),
                )
              else if (layout == 'grid' || (wide && layout != 'stack'))
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: wide ? 3 : 2,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1.586, // a real card's shape, same as the card page
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, i) => _GridTile(
                        store: store,
                        c: cards[i],
                        onTap: () {
                          if (store.flag('countOnOpen')) _used(cards[i]);
                          openCard(context, store, cards[i]);
                        },
                        onLongPress: () => _actions(cards[i]),
                      ),
                      childCount: cards.length,
                    ),
                  ),
                )
              else if (layout == 'stack')
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
                  sliver: SliverToBoxAdapter(
                    child: _WalletStack(
                      store: store,
                      cards: cards,
                      onOpen: (c) {
                        if (store.flag('countOnOpen')) _used(c);
                        openCard(context, store, c);
                      },
                      onLongPress: _actions,
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, i) {
                        final c = cards[i];
                        final header = layout == 'minimal' &&
                            (i == 0 || cards[i - 1].type != c.type);
                        final row0 = _CardRow(
                            key: ValueKey(c.id),
                            store: store,
                            card: c,
                            index: i,
                            data: data,
                            open: _open == c.id,
                            dimmed: _open != null && _open != c.id,
                            onTap: () => _toggle(c),
                            onLongPress: () => _actions(c),
                          );
                        final Widget row = !header
                            ? row0
                            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                Padding(
                                  padding: EdgeInsets.fromLTRB(4, i == 0 ? 4 : 18, 4, 8),
                                  child: Row(children: [
                                    Text(typeOf(c.type).label,
                                        style: pixel(9, color: Pal.muted)),
                                    const SizedBox(width: 10),
                                    Expanded(child: Container(height: 1, color: Pal.line)),
                                    const SizedBox(width: 10),
                                    Text('${cards.where((x) => x.type == c.type).length}',
                                        style: mono(18, color: Pal.faint)),
                                  ]),
                                ),
                                row0,
                              ]);
                        return Padding(
                          padding: EdgeInsets.only(bottom: data ? 10 : 6),
                          child: !store.flag('swipe')
                              ? row
                              : Dismissible(
                                  key: ValueKey('swipe-${c.id}'),
                                  confirmDismiss: (dir) async {
                                    haptic(store.flag('haptics'));
                                    if (dir == DismissDirection.startToEnd) {
                                      if (store.flag('countOnOpen')) _used(c);
                                      openCard(context, store, c);
                                    } else {
                                      _actions(c);
                                    }
                                    return false;
                                  },
                                  background: _swipeBg(c, true),
                                  secondaryBackground: _swipeBg(c, false),
                                  child: row,
                                ),
                        );
                      },
                      childCount: cards.length,
                    ),
                  ),
                ),
              // archived cards are out of sight, not gone: a quiet way back to them
              if (store.archived.isNotEmpty)
                SliverToBoxAdapter(
                  child: Center(
                    child: GestureDetector(
                      onTap: () => Navigator.of(context)
                          .push(MaterialPageRoute<void>(builder: (_) => ArchivedPage(store: store))),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                        child: Text('ARCHIVED · ${store.archived.length} ›', style: pixel(9, color: Pal.muted)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _swipeBg(CardItem c, bool open) => Container(
        alignment: open ? Alignment.centerLeft : Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        decoration: BoxDecoration(
          color: open ? alpha(c.main, 0.35) : Pal.surface2,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(open ? Icons.open_in_full_rounded : Icons.more_horiz_rounded, color: Colors.white),
          const SizedBox(width: 8),
          Text(open ? 'OPEN' : 'MORE', style: pixel(9, color: Colors.white)),
        ]),
      );

  Widget _folderChip(String f) {
    final on = _folder == f;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () {
          haptic(store.flag('haptics'));
          setState(() {
            _folder = on ? null : f;
            _open = null;
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? store.tint : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: on ? store.tint : Pal.line),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.folder_outlined, size: 14, color: on ? onColor(store.tint) : Pal.muted),
            const SizedBox(width: 5),
            Text(f.toUpperCase(), style: pixel(9, color: on ? onColor(store.tint) : Pal.ink)),
          ]),
        ),
      ),
    );
  }

  Widget _chip(String label, String? id) {
    final on = _filter == id && (id != null || _folder == null);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () {
          haptic(store.flag('haptics'));
          setState(() {
            _filter = id;
            if (id == null) _folder = null;
            _open = null;
          });
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? Theme.of(context).colorScheme.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: on ? Theme.of(context).colorScheme.primary : Pal.line),
          ),
          child: Text(label, style: pixel(9, color: on ? Theme.of(context).colorScheme.onPrimary : Pal.ink)),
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
        padding: widget.data
            ? const EdgeInsets.fromLTRB(14, 12, 14, 12)
            : const EdgeInsets.fromLTRB(14, 8, 14, 8),
        child: Row(children: [
          if (widget.data)
            CardChip.of(c)
          else
            Container(
              width: 6,
              height: 30,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [a, b]),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  if (c.data['pinned'] == true) ...[
                    Icon(Icons.push_pin, size: 13, color: open ? fg : a),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ui(widget.data ? 19 : 17, weight: FontWeight.w700, color: fg)),
                  ),
                ]),
                if (widget.data) ...[
                  const SizedBox(height: 3),
                  Text(summaryOf(c),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: pixel(8, color: open ? alpha(fg, 0.85) : Pal.muted)),
                  const SizedBox(height: 6),
                  _DataLine(c: c, fg: open ? fg : null),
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
          if (!widget.data && !open)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Text(summaryOf(c).split(' · ').first,
                  style: mono(20, color: Pal.muted)),
            ),
          AnimatedRotation(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            turns: open ? 0.5 : 0,
            child: Icon(Icons.expand_more_rounded, color: open ? fg : Pal.faint),
          ),
        ]),
      ),
    );

    final inside = open
      ? Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: Column(children: [
            // tap the code for full screen, the same as on the card's page
            GestureDetector(
              onTap: c.code.trim().isEmpty ? null : () => openFullCode(context, store, c),
              child: BarcodeView(
                code: c.code,
                format: c.format,
                height: 78,
                quiet: store.number('quiet').toDouble(),
                hideNumber: store.flag('hideNumbers'),
              ),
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
                    buzz('click');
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
      : const SizedBox(width: double.infinity);
    // with Animations off it just opens: Flutter doesn't allow a resize that
    // takes no time at all
    final body = !motion
        ? inside
        : AnimatedSize(
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: inside,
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

/// One way to add a card, on the first-card screen.
class _Way extends StatelessWidget {
  const _Way({required this.icon, required this.title, required this.note, required this.color, required this.onTap, this.big = false});
  final IconData icon;
  final String title;
  final String note;
  final Color color;
  final VoidCallback onTap;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final fg = big ? onColor(color) : Colors.white;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(big ? 18 : 14),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: fg, size: big ? 30 : 22),
          SizedBox(width: big ? 14 : 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: ui(big ? 19 : 16, weight: FontWeight.w800, color: fg)),
              const SizedBox(height: 3),
              Text(note, style: ui(big ? 14 : 12.5, color: alpha(fg, 0.75), height: 1.3)),
            ]),
          ),
        ]),
      ),
    );
  }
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
        Text('Add your first card.',
            style: ui(28, weight: FontWeight.w800, color: Colors.white, spacing: -0.5)),
        const SizedBox(height: 4),
        Text('Three ways in. A screenshot is the fastest.',
            style: ui(15, color: Pal.muted, height: 1.4)),
        const SizedBox(height: 16),
        _Way(
          icon: Icons.image_outlined,
          title: 'From a screenshot',
          note: 'Screenshot the barcode in the store\'s app, an email or a ticket, then pick it here.',
          color: store.tint,
          big: true,
          onTap: () => openAddCard(context, store, fromImage: true),
        ),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: _Way(
              icon: Icons.qr_code_scanner_rounded,
              title: 'Camera',
              note: 'Point at a plastic card.',
              color: Pal.surface2,
              onTap: () => openAddCard(context, store, scan: true),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _Way(
              icon: Icons.keyboard_rounded,
              title: 'Type it',
              note: 'Just the number.',
              color: Pal.surface2,
              onTap: () => openAddCard(context, store),
            ),
          ),
        ])),
        const SizedBox(height: 12),
        // coming from another wallet app: screenshots + bulk add is the way over
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Pal.line),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('MOVING FROM GOOGLE OR SAMSUNG WALLET?', style: pixel(9, color: Colors.white)),
            const SizedBox(height: 6),
            Text('Open each card there and take a screenshot. Then add them all here in one go.',
                style: ui(14, color: Pal.muted, height: 1.35)),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => openBulkAdd(context, store),
                icon: const Icon(Icons.collections_outlined, size: 18),
                label: const Text('ADD SEVERAL AT ONCE'),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 22),
        Text('OR START FROM A TYPE', style: pixel(10, color: Pal.muted)),
        const SizedBox(height: 12),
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
                              size: 88, ink: Pal.ink, accent: store.tint),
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
  final bar = m.showSnackBar(SnackBar(
    duration: const Duration(seconds: 6),
    content: Text('${c.name.toUpperCase()} DELETED'),
    action: SnackBarAction(label: 'UNDO', textColor: Pal.warn, onPressed: () => store.undoDelete()),
  ));
  Timer(const Duration(seconds: 6), bar.close);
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


/// The extra line in DATA mode: progress and the numbers behind it.
class _DataLine extends StatelessWidget {
  const _DataLine({required this.c, this.fg});
  final CardItem c;
  final Color? fg;

  @override
  Widget build(BuildContext context) {
    double? frac;
    final bits = <String>[];
    switch (c.type) {
      case 'points':
        final g = c.n('goal');
        if (g > 0) {
          frac = c.n('points') / g;
          bits.add('${(frac.clamp(0.0, 1.0) * 100).round()}% TO REWARD');
        }
        if (c.s('tier').isNotEmpty) bits.add(c.s('tier').toUpperCase());
        break;
      case 'stamps':
        frac = c.n('stamps') / c.n('total', 10);
        break;
      case 'member':
        frac = c.visitsThisMonth() / 16;
        if (c.n('fee') > 0) {
          final v = c.visitsThisMonth();
          bits.add('${aed(c.n('fee') / (v == 0 ? 1 : v))}/VISIT');
        }
        break;
      case 'gift':
        final st = c.n('start');
        if (st > 0) frac = c.n('balance') / st;
        break;
      case 'id':
        if (c.s('issuer').isNotEmpty) bits.add(c.s('issuer').toUpperCase());
        break;
    }
    final last = c.lastUsed;
    bits.add(c.uses == 0
        ? 'NEVER SHOWN'
        : 'SHOWN ${c.uses}× · ${last == null ? '' : inDays(daysUntil(DateTime.fromMillisecondsSinceEpoch(last)))}');
    if (c.s('folder').isNotEmpty) bits.add('▸ ${c.s('folder').toUpperCase()}');
    final col = fg ?? c.main;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (frac != null) ...[
        Row(children: [
          for (var i = 0; i < 20; i++)
            Expanded(
              child: Container(
                height: 4,
                margin: const EdgeInsets.only(right: 1.5),
                color: i < (frac.clamp(0.0, 1.0) * 20).round() ? col : alpha(fg ?? Pal.line, fg == null ? 1 : 0.25),
              ),
            ),
        ]),
        const SizedBox(height: 5),
      ],
      Text(bits.join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: pixel(7, color: fg == null ? Pal.faint : alpha(fg!, 0.7))),
    ]);
  }
}

/// GRID mode: small cards in their own finish.
class _GridTile extends StatelessWidget {
  const _GridTile({required this.store, required this.c, required this.onTap, required this.onLongPress});
  final Store store;
  final CardItem c;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    // the card exactly as you made it (picture, name, stickers, seal),
    // minus the logo: that's for when you open it
    return Pressable(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Stack(children: [
        CardFace(card: c, store: store, showIcon: false, animate: false, shadow: false),
        if (c.data['pinned'] == true)
          Positioned(
            top: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: alpha(Colors.black, 0.45), borderRadius: BorderRadius.circular(8)),
              child: const Icon(Icons.push_pin, size: 12, color: Colors.white),
            ),
          ),
      ]),
    );
  }
}

/// STACK mode: your cards stacked like a wallet. Tap one to pull it out.
class _WalletStack extends StatefulWidget {
  const _WalletStack(
      {required this.store, required this.cards, required this.onOpen, required this.onLongPress});
  final Store store;
  final List<CardItem> cards;
  final ValueChanged<CardItem> onOpen;
  final ValueChanged<CardItem> onLongPress;

  @override
  State<_WalletStack> createState() => _WalletStackState();
}

/// The wallet. When it's taller than the screen, scrolling flicks through it
/// like a deck: a card reaching the top lifts, tips back and tucks under, and
/// the scroll settles on a card with a tick. A wallet that fits stays still.
class _WalletStackState extends State<_WalletStack> {
  static const _peek = 62.0;
  ScrollPosition? _pos;
  int _lastIdx = -1;
  bool _snapping = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final p = Scrollable.maybeOf(context)?.position;
    if (p != _pos) {
      _pos?.removeListener(_onScroll);
      _pos?.isScrollingNotifier.removeListener(_onSettle);
      _pos = p;
      _pos?.addListener(_onScroll);
      _pos?.isScrollingNotifier.addListener(_onSettle);
    }
  }

  @override
  void dispose() {
    _pos?.removeListener(_onScroll);
    _pos?.isScrollingNotifier.removeListener(_onSettle);
    super.dispose();
  }

  /// Where the stack's top sits in the viewport (negative once scrolled past).
  double? _top() {
    final me = context.findRenderObject() as RenderBox?;
    final vp = _pos?.context.notificationContext?.findRenderObject() as RenderBox?;
    if (me == null || vp == null || !me.attached || !vp.attached) return null;
    return me.localToGlobal(Offset.zero, ancestor: vp).dy;
  }

  // on whenever the page scrolls far enough for cards to reach the top
  bool get _overflows {
    final p = _pos;
    return p != null && p.hasContentDimensions && p.maxScrollExtent > _peek;
  }

  static final _still = ValueNotifier<int>(0);

  void _onScroll() {
    if (!mounted || !_overflows) return;
    final top = _top();
    if (top == null) return;
    final idx = (-top / _peek).floor();
    if (idx != _lastIdx && idx >= 0 && idx < widget.cards.length) {
      if (_lastIdx != -1) buzz('tick');
      _lastIdx = idx;
    }
  }

  // when the finger lets go and the scroll comes to rest, settle on a card
  void _onSettle() {
    final p = _pos;
    if (p == null || p.isScrollingNotifier.value || _snapping || !_overflows) return;
    final top = _top();
    if (top == null || top >= 0) return;
    final passed = -top / _peek;
    final into = passed - passed.floorToDouble();
    if (into < 0.02 || into > 0.98) return;
    final delta = (into < 0.5 ? -into : 1 - into) * _peek;
    final target = (p.pixels + delta).clamp(p.minScrollExtent, p.maxScrollExtent);
    _snapping = true;
    p.animateTo(target, duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic).whenComplete(() {
      _snapping = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cards = widget.cards;
    final store = widget.store;
    final motion = store.flag('motion');
    final Listenable scroll = motion ? (_pos ?? _still) : _still;
    // the same face as the card page, minus the logo (that's for when you open it)
    return LayoutBuilder(builder: (context, box) {
      final h = box.maxWidth / 1.586, peek = _peek;
      final last = cards.length - 1;
      return SizedBox(
        height: cards.isEmpty ? 0 : peek * last + h,
        child: GlassBackdrop(on: true, child: Stack(children: [
          for (var i = 0; i < cards.length; i++)
            Positioned(
              left: 0,
              right: 0,
              top: peek * i,
              height: h,
              // only the card's position changes while scrolling: the face is
              // drawn once and reused, so a big wallet scrolls smoothly
              child: AnimatedBuilder(
                animation: scroll,
                builder: (context, face) =>
                    _tuck(i, motion && _overflows ? _top() : null, peek, h, last, face!),
                child: RepaintBoundary(child: Pressable(
                onTap: () => widget.onOpen(cards[i]),
                onLongPress: () => widget.onLongPress(cards[i]),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(cornerOf(cards[i], 16)),
                    boxShadow: const [
                      BoxShadow(color: Color(0x99000000), blurRadius: 18, offset: Offset(0, -6)),
                    ],
                  ),
                  // the shadow stays live outside; the face itself is the picture
                  child: StillPicture(
                    // a new picture whenever anything about the card changes
                    key: ValueKey('${cards[i].id}|${i < last}|${cardSig(cards[i])}'),
                    child: CardFace(
                      card: cards[i],
                      store: store,
                      showIcon: false,
                      animate: false,
                      shadow: false,
                      // a tucked-in card only shows its top edge, so name it there
                      label: i < last ? cards[i].name.toUpperCase() : null,
                    ),
                  ),
                ),
              )),
              ),
            ),
        ])),
      );
    });
  }

  /// A card that has reached the top of the screen stays nearly in place,
  /// tips back from its top edge, shrinks a touch and fades as the next one
  /// slides over it.
  Widget _tuck(int i, double? stackTop, double peek, double h, int last, Widget child) {
    // always the same shape of tree, so the card is never rebuilt from scratch
    var t = 0.0, lift = 0.0;
    if (stackTop != null && i != last) {
      final cardTop = stackTop + peek * i;
      if (cardTop < 0) {
        t = (-cardTop / (peek * 1.6)).clamp(0.0, 1.0);
        lift = -cardTop * 0.9;
      }
    }
    return Transform(
      alignment: Alignment.topCenter,
      transform: Matrix4.identity()
        ..translate(0.0, lift)
        ..setEntry(3, 2, 0.0015)
        ..rotateX(-0.6 * t)
        ..multiply(Matrix4.diagonal3Values(1 - 0.08 * t, 1 - 0.08 * t, 1)),
      child: Opacity(opacity: (1 - t).clamp(0.0, 1.0), child: child),
    );
  }
}

