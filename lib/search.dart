import 'dart:ui' as dui;

import 'package:flutter/material.dart';
import 'perf.dart';
import 'package:flutter/services.dart';

import 'konami.dart';
import 'pixel.dart';
import 'sounds.dart';
import 'store.dart';
import 'summary.dart';
import 'seats.dart' show codesOf;
import 'theme.dart';
import 'types.dart';
import 'widgets.dart';

class SearchActions {
  const SearchActions({
    required this.openCard,
    required this.goTab,
    required this.addCard,
    required this.copyCsv,
    required this.command,
  });
  final void Function(CardItem c) openCard;
  final void Function(int tab) goTab;
  final void Function({String? type, bool scan}) addCard;
  final VoidCallback copyCsv;
  final void Function(String cmd) command;
}

/// Opens search over whatever is on screen: heavy blur, a drifting gradient
/// in your colour, results that rise in one after another.
bool get searchShowing => _SearchPageState.showing;

Future<void> openSearch(BuildContext context, Store store, SearchActions act,
    {String? type, bool instant = false}) {
  final motion = store.flag('motion');
  return Navigator.of(context).push(PageRouteBuilder<void>(
    opaque: false,
    barrierColor: Colors.transparent,
    // opening the app straight into search: it's simply there, already blurred
    transitionDuration: Duration(milliseconds: motion && !instant ? 460 : 0),
    reverseTransitionDuration: Duration(milliseconds: motion ? 320 : 0),
    pageBuilder: (context, a, b) =>
        SearchPage(store: store, act: act, route: a, initialType: type),
  ));
}

class SearchPage extends StatefulWidget {
  const SearchPage(
      {super.key,
      required this.store,
      required this.act,
      required this.route,
      this.initialType});
  final Store store;
  final SearchActions act;
  final Animation<double> route;
  final String? initialType;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static bool showing = false; // so coming back to the app doesn't stack a second search
  final _q = TextEditingController();
  final _focus = FocusNode();
  String? _type;
  late final AnimationController _drift = AnimationController(
      vsync: this, duration: const Duration(seconds: 8));

  @override
  void initState() {
    super.initState();
    _type = widget.initialType;
    if (!Perf.saverQuiet) _drift.repeat(reverse: true);
    showing = true;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
    // at app launch Android won't raise the keyboard until the window has
    // settled, so ask again a moment later, and say show outright
    for (final ms in const [250, 600]) {
      Future<void>.delayed(Duration(milliseconds: ms), () {
        if (!mounted || !_focus.hasFocus && _focus.context == null) return;
        if (!_focus.hasFocus) _focus.requestFocus();
        SystemChannels.textInput.invokeMethod<void>('TextInput.show');
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // back in the app with search still open: keyboard straight back up, fresh query
    if (state == AppLifecycleState.resumed && mounted) {
      _q.clear();
      setState(() {});
      Future<void>.delayed(const Duration(milliseconds: 120), () {
        if (mounted) {
          _focus.unfocus();
          _focus.requestFocus();
          SystemChannels.textInput.invokeMethod<void>('TextInput.show');
        }
      });
    }
  }

  @override
  void dispose() {
    showing = false;
    WidgetsBinding.instance.removeObserver(this);
    _drift.dispose();
    _q.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool _match(CardItem c, String q) {
    if (q.isEmpty) return true;
    final t = typeOf(c.type);
    final hay = [
      c.name,
      c.note,
      c.code,
      t.label,
      t.tag,
      c.s('venue'),
      c.s('plan'),
      c.s('reward'),
      c.s('seats'),
      c.s('dueLabel'),
      c.s('issuer'),
      c.s('tier'),
      c.s('folder'),
      c.s('plan'),
    ].join(' ').toLowerCase();
    // a number matches however it's spaced: "1785 1000" finds 17851000
    final digits = q.replaceAll(RegExp(r'[\s-]'), '');
    if (digits.length >= 3 && RegExp(r'^[0-9a-z]+$').hasMatch(digits) &&
        codesOf(c).any((x) => x.code.replaceAll(RegExp(r'[\s-]'), '').toLowerCase().contains(digits))) {
      return true;
    }
    return q.split(RegExp(r'\s+')).every(hay.contains);
  }

  List<_Cmd> _commands(String q) {
    final s = widget.store;
    final all = <_Cmd>[
      _Cmd('New card', '/new', () => widget.act.addCard()),
      _Cmd('Scan a card', '/scan', () => widget.act.addCard(scan: true)),
      for (final t in cardTypes)
        _Cmd('New ${t.label.toLowerCase()} card', '/new ${t.id}',
            () => widget.act.addCard(type: t.id)),
      _Cmd('Today', '/today', () => widget.act.goTab(0)),
      _Cmd('Cards', '/cards', () => widget.act.goTab(1)),
      _Cmd('Tickets', '/tickets', () => widget.act.goTab(2)),
      _Cmd('Stats', '/stats', () => widget.act.goTab(3)),
      _Cmd('Settings', '/settings', () => widget.act.goTab(4)),
      _Cmd('Copy everything as CSV', '/export', widget.act.copyCsv),
      _Cmd('Open or lock the vault', '/vault', () => widget.act.command('vault')),
      _Cmd('Encrypted backup', '/backup', () => widget.act.command('backup')),
      _Cmd('Restore a backup', '/restore', () => widget.act.command('restore')),
      _Cmd('Import from Catima or a wallet pass', '/import', () => widget.act.command('import')),
      _Cmd('Monthly statement', '/statement', () => widget.act.command('statement')),
      _Cmd('Your year on one receipt', '/year', () => widget.act.command('year')),
      _Cmd('1-bit mode', '/1bit', () => widget.act.command('ultra')),
      _Cmd('1-bit mode', '/ultra', () => widget.act.command('ultra')),
      _Cmd('Grid view', '/grid', () => s.put('layout', 'grid')),
      _Cmd('Wallet stack view', '/stack', () => s.put('layout', 'stack')),
      _Cmd('Data view', '/data', () => s.put('layout', 'data')),
      _Cmd(s.opt('layout') == 'data' ? 'Switch to minimal layout' : 'Switch to data layout',
          '/layout', () => s.put('layout', s.opt('layout') == 'data' ? 'minimal' : 'data')),
    ];
    final cq = q.startsWith('/') ? q.substring(1).trim() : q;
    if (cq.isEmpty) return q.startsWith('/') ? all : const [];
    return all
        .where((c) =>
            c.label.toLowerCase().contains(cq) || c.hint.contains(cq))
        .toList();
  }

  void _run(VoidCallback f) {
    haptic(widget.store.flag('haptics'));
    Navigator.of(context).pop();
    WidgetsBinding.instance.addPostFrameCallback((_) => f());
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final acc = store.tint;
    final q = _q.text.trim().toLowerCase();
    final isCmd = q.startsWith('/') && store.flag('commands');
    final pool = store.cards.where((c) => _type == null || c.type == _type);
    final hits = isCmd
        ? <CardItem>[]
        : store.sortedByUse(pool.where((c) => _match(c, q))).toList();
    final cmds = store.flag('commands') ? _commands(q) : const <_Cmd>[];
    final types = cardTypes.where((t) => store.cards.any((c) => c.type == t.id));
    // battery saver: a plain black backdrop, no blur and no moving glow
    final plain = Perf.saverQuiet && !store.flag('blur');
    final blur = store.flag('blur');

    return AnimatedBuilder(
      animation: widget.route,
      builder: (context, child) {
        final v = Curves.easeOutCubic.transform(widget.route.value);
        return Stack(children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: () => Navigator.of(context).pop(),
              child: BackdropFilter(
                filter: dui.ImageFilter.blur(
                    sigmaX: blur ? 34 * v : 0, sigmaY: blur ? 34 * v : 0),
                child: ColoredBox(color: alpha(Colors.black, (plain ? 0.96 : 0.55) * v)),
              ),
            ),
          ),
          if (!plain) Positioned.fill(
            child: IgnorePointer(
              child: Opacity(
                opacity: v,
                child: AnimatedBuilder(
                  animation: _drift,
                  builder: (context, _) {
                    final t = Curves.easeInOut.transform(_drift.value);
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(-0.8 + 0.9 * t, -1.1 + 0.2 * t),
                          radius: 1.25,
                          colors: [
                            alpha(acc, 0.55),
                            alpha(partnerOf(acc), 0.18),
                            Colors.transparent
                          ],
                          stops: const [0, 0.45, 1],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          Opacity(
            opacity: v,
            child: Transform.translate(
                offset: Offset(0, -24 * (1 - v)),
                child: Transform.scale(scale: 0.96 + 0.04 * v, child: child)),
          ),
        ]);
      },
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Container(
                  height: 56,
                  decoration: BoxDecoration(
                    color: alpha(Pal.surface2, 0.85),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: alpha(acc, 0.6), width: 1.5),
                    boxShadow: [
                      BoxShadow(color: alpha(acc, 0.35), blurRadius: 30)
                    ],
                  ),
                  child: Row(children: [
                    const SizedBox(width: 14),
                    PixelArt(iconSearch, size: 20, ink: acc),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _q,
                        focusNode: _focus,
                        onChanged: (v) {
                          sfx('key');
                          if (isKonami(v)) {
                            _q.clear();
                            Navigator.of(context).pop();
                            WidgetsBinding.instance.addPostFrameCallback((_) => widget.act.command('konami'));
                            return;
                          }
                          setState(() {});
                        },
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) {
                          if (isCmd && cmds.isNotEmpty) {
                            _run(cmds.first.run);
                          } else if (hits.isNotEmpty) {
                            final c = hits.first;
                            _run(() => widget.act.openCard(c));
                          }
                        },
                        style: ui(18, weight: FontWeight.w600, color: Colors.white),
                        decoration: InputDecoration(
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          hintText: store.flag('commands')
                              ? 'Search everything, or / for commands'
                              : 'Search everything',
                          hintStyle: ui(16, color: Pal.muted),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close search',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ]),
                ),
              ),
              if (types.isNotEmpty && !isCmd)
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      _chip('ALL', null, acc),
                      for (final t in types) _chip(t.label, t.id, acc),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    if (cmds.isNotEmpty) ...[
                      _section('COMMANDS'),
                      for (var i = 0; i < cmds.length; i++)
                        _Stagger(
                          key: ValueKey('c$q$i'),
                          index: i,
                          motion: store.flag('motion'),
                          child: _cmdRow(cmds[i]),
                        ),
                    ],
                    if (!isCmd) ...[
                      _section(hits.isEmpty
                          ? (store.cards.isEmpty ? 'NO CARDS YET' : 'NO MATCH')
                          : '${hits.length.toString().padLeft(2, '0')} RESULTS'),
                      // nothing found: a line from the terminal, and where to go next
                      if (hits.isEmpty && q.trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
                          child: Text(
                              store.cards.isEmpty
                                  ? '> WALLET EMPTY.\n> TYPE /NEW TO ADD YOUR FIRST CARD.'
                                  : '> NOTHING MATCHES "${q.trim().toUpperCase()}".\n> TRY PART OF THE NUMBER, OR /NEW TO ADD IT.',
                              style: mono(17, color: Pal.muted, height: 1.4)),
                        ),
                      for (var i = 0; i < hits.length; i++)
                        _Stagger(
                          key: ValueKey('h$q${_type ?? ''}${hits[i].id}'),
                          index: i,
                          motion: store.flag('motion'),
                          child: _hitRow(hits[i]),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
        child: Text(t, style: pixel(10, color: Pal.muted)),
      );

  Widget _chip(String label, String? id, Color acc) {
    final on = _type == id;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () => setState(() => _type = id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? Pal.ink : alpha(Pal.surface, 0.7),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: on ? Pal.ink : Pal.line),
          ),
          child: Text(label,
              style: pixel(10, color: on ? Colors.black : Pal.ink)),
        ),
      ),
    );
  }

  Widget _cmdRow(_Cmd c) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Pressable(
          onTap: () => _run(c.run),
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
                color: alpha(Pal.surface, 0.8),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Pal.line)),
            child: Row(children: [
              Expanded(child: Text(c.label, style: ui(16, weight: FontWeight.w700))),
              Text(c.hint, style: pixel(9, color: Pal.muted)),
            ]),
          ),
        ),
      );

  Widget _hitRow(CardItem c) {
    final t = typeOf(c.type);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Pressable(
        onTap: () => _run(() => widget.act.openCard(c)),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: alpha(Pal.surface, 0.82),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: alpha(c.main, 0.45)),
          ),
          child: Row(children: [
            CardChip.of(c, size: 46),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ui(17, weight: FontWeight.w700, color: Colors.white)),
                  const SizedBox(height: 3),
                  Text('${t.tag} · ${summaryOf(c)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: pixel(9, color: Pal.muted)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Pal.faint),
          ]),
        ),
      ),
    );
  }
}

class _Cmd {
  const _Cmd(this.label, this.hint, this.run);
  final String label;
  final String hint;
  final VoidCallback run;
}

/// Rises in after index * 35ms.
class _Stagger extends StatefulWidget {
  const _Stagger(
      {super.key, required this.index, required this.child, this.motion = true});
  final int index;
  final Widget child;
  final bool motion;

  @override
  State<_Stagger> createState() => _StaggerState();
}

class _StaggerState extends State<_Stagger> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void initState() {
    super.initState();
    if (!widget.motion) {
      _c.value = 1;
      return;
    }
    Future<void>.delayed(
        Duration(milliseconds: 35 * widget.index.clamp(0, 12)), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final v = Curves.easeOutCubic.transform(_c.value);
        return Opacity(
          opacity: v,
          child: Transform.translate(
              offset: Offset(0, 16 * (1 - v)),
              child: Transform.scale(scale: 0.97 + 0.03 * v, child: child)),
        );
      },
      child: widget.child,
    );
  }
}
