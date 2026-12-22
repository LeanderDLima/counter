import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as dui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'pixel.dart';
import 'backup.dart' show runRestore;
import 'settings.dart' show SignatureControls;
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';
import 'platform.dart';

/// Retro first launch: a terminal in one pixel font, tinted in the colour you
/// pick. At the end your card is printed, then everything morphs into the
/// modern app.
class Onboarding extends StatefulWidget {
  const Onboarding({super.key, required this.store, required this.onDone});
  final Store store;
  final void Function(bool addFirst) onDone;

  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> with TickerProviderStateMixin {
  static const _last = 7;
  int _step = 0;
  String _ans = 'five';
  late Color _c = widget.store.tint;
  final _name = TextEditingController();
  final _city = TextEditingController();
  DateTime? _dob;
  int _avatar = 0;
  String _pattern = 'dots';
  Set<int> _sig = {};
  bool _morph = false;
  // normal colour, or 1-bit black and white (chosen before the colour)
  bool _oneBit = false;
  int _brush = 1;
  String _sigStyle = 'pixel';
  int _sigColor = 0;
  final List<Set<int>> _undo = [];
  final _initials = TextEditingController();
  Timer? _clock;
  DateTime _now = DateTime.now();

  late final AnimationController _print = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1600));
  late final AnimationController _bloom = AnimationController(
      vsync: this, duration: const Duration(seconds: 8))
    ..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    _print.dispose();
    _bloom.dispose();
    _name.dispose();
    _city.dispose();
    _initials.dispose();
    super.dispose();
  }

  // the short path: title, question, the deal, your name, normal or 1-bit,
  // your colour (not for 1-bit), your signature, your card.
  // Step 8 is the look choice, numbered last so the others keep their numbers.
  static const _look = 8;
  static const _shown = 6;
  void _back() => _go(switch (_step) {
        _last => 6,
        6 => _oneBit ? _look : 5,
        5 => _look,
        _look => 3,
        _ => _step - 1,
      });

  /// Where you are in the short path (step 4, the avatar, is skipped).
  int get _idx => const {_look: 4, 5: 5, 6: 6, 7: 6}[_step] ?? _step;

  /// Anything between the title and the printed card: shows SKIP and progress.
  bool get _midway => _step > 0 && _step != _last;

  void _go(int s) {
    FocusScope.of(context).unfocus();
    buzz('tick');
    setState(() => _step = s < 0 ? 0 : (s > _look ? _look : s));
    if (_step == _last) {
      _print.forward(from: 0);
    }
  }

  Future<void> _finish(bool addFirst) async {
    if (_morph) return;
    buzz('heavy');
    await widget.store.saveProfile(
      accent: _c,
      name: _name.text,
      signature: _sig,
      dob: _dob?.millisecondsSinceEpoch ?? 0,
      city: _city.text,
      avatar: _avatar,
      pattern: _pattern,
      sigColor: _sigColor,
      sigStyle: _sigStyle,
    );
    // 1-bit: the app opens straight into it; Settings > Look switches back
    await widget.store.put('ultra', _oneBit);
    setState(() => _morph = true);
    // long enough to watch the card sharpen from 8-bit into the real thing
    // (1-bit gets a moment longer to read its terminal welcome)
    await Future<void>.delayed(Duration(milliseconds: _oneBit ? 3600 : 2800));
    if (mounted) widget.onDone(addFirst);
  }

  /// Restoring brings back your cards, member card and settings, so there's
  /// nothing left to set up: straight into the app.
  Future<void> _restore() async {
    buzz('tick');
    await runRestore(context, widget.store);
    if (!mounted || widget.store.all.isEmpty) return;
    widget.onDone(false);
  }

  static const _ink = Color(0xFFECE8DF);
  static const _tile = Color(0xFF121115);
  static const _edge = Color(0xFF2A2733);

  TextStyle t(double size, {Color? color}) => mono(size, color: color ?? _ink);

  MemberProfile get _profile => MemberProfile(
        // 1-bit prints its card in plain ink, no colour
        color: _oneBit ? _ink : _c,
        name: _name.text,
        signature: _sig,
        since: DateTime.now(),
        dob: _dob,
        city: _city.text,
        avatar: _avatar,
        pattern: _pattern,
        sigColor: _sigColor,
        sigStyle: _sigStyle,
      );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_morph) _back();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        // a tap on anything that isn't a button finishes the typing at once,
        // so a second run through (or an impatient first) never waits
        body: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => _hurry.value++,
          child: Stack(children: [
          // the modern bloom that takes over during the morph
          Positioned.fill(
            child: AnimatedOpacity(
              // 1-bit stays black: no colour blooms in behind it
              opacity: _morph && !_oneBit ? 1 : 0,
              duration: const Duration(milliseconds: 1800),
              curve: Curves.easeInOutCubic,
              child: AnimatedBuilder(
                animation: _bloom,
                builder: (context, _) {
                  final v = Curves.easeInOut.transform(_bloom.value);
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment(-0.5 + 0.6 * v, -0.4 + 0.2 * v),
                        radius: 1.3,
                        colors: [alpha(_c, 0.85), alpha(partnerOf(_c), 0.35), Colors.black],
                        stops: const [0, 0.5, 1],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          // HUD frame + scanlines
          Positioned.fill(
            child: AnimatedOpacity(
              opacity: _morph ? 0 : 1,
              duration: const Duration(milliseconds: 1200),
              curve: Curves.easeInOutCubic,
              child: IgnorePointer(
                child: Stack(children: const [
                  Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _Dots()))),
                  Positioned.fill(child: Scanlines(opacity: 0.12)),
                ]),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AnimatedOpacity(
                    opacity: _morph ? 0 : 1,
                    duration: const Duration(milliseconds: 400),
                    child: _statusBar(),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 320),
                      switchInCurve: Curves.easeOut,
                      transitionBuilder: (child, a) => FadeTransition(
                        opacity: a,
                        child: SizeTransition(
                            sizeFactor: a, axisAlignment: -1, child: child),
                      ),
                      child: KeyedSubtree(key: ValueKey(_step), child: _body()),
                    ),
                  ),
                  if (_midway)
                    AnimatedOpacity(
                      opacity: _morph ? 0 : 1,
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                      child: _progress(),
                    ),
                ],
              ),
            ),
          ),
        ]),
        ),
      ),
    );
  }

  Widget _statusBar() {
    return Row(children: [
      const SizedBox(width: 26, height: 26, child: CustomPaint(painter: LogoPainter(1))),
      const SizedBox(width: 8),
      Text('COUNTER', style: t(26)),
      const SizedBox(width: 10),
      Text('${two(_now.hour)}:${two(_now.minute)}', style: t(22, color: Pal.muted)),
      const Spacer(),
      if (_midway)
        GestureDetector(
          onTap: () => _go(_last),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Text('SKIP', style: pixel(10, color: Pal.muted)),
          ),
        )
      else
        Text('OFFLINE', style: pixel(10, color: const Color(0xFF7ED6A5))),
    ]);
  }

  Widget _progress() {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(children: [
        GestureDetector(
          onTap: _back,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 12, 8),
            child: Text('BACK', style: pixel(10, color: Pal.muted)),
          ),
        ),
        Expanded(
          child: Row(
            children: List.generate(
              _shown,
              (i) => Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  color: i < _idx ? _c : _edge,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text('${two(_idx)}/${two(_shown)}', style: t(22, color: Pal.muted)),
      ]),
    );
  }

  Widget _button(String label, VoidCallback onTap, {bool filled = true}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 58,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: filled ? _ink : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: filled ? _ink : _edge, width: 1.5),
        ),
        child: Text(label, style: pixel(12, color: filled ? Colors.black : _ink)),
      ),
    );
  }

  Widget _tag(String id, String label) => Row(children: [
        Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
            decoration: BoxDecoration(color: _ink, borderRadius: BorderRadius.circular(5)),
            child: Text(id, style: pixel(9, color: Colors.black))),
        const SizedBox(width: 10),
        Expanded(child: Text(label, style: pixel(10, color: Pal.muted))),
      ]);

  InputDecoration _input(String label) => InputDecoration(
        labelText: label,
        labelStyle: t(22, color: alpha(_c, 0.7)),
        floatingLabelStyle: t(22),
        filled: true,
        fillColor: _tile,
        counterText: '',
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _edge)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _edge)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: _c, width: 2)),
      );

  Widget _body() {
    switch (_step) {
      case 0:
        return _boot();
      case 1:
        return _question();
      case 2:
        return _deal();
      case 3:
        return _who();
      case 4:
        return _face();
      case 5:
        return _colour();
      case 6:
        return _sign();
      case _look:
        return _lookStep();
      default:
        return _card();
    }
  }

  // ---------- 0: boot ----------
  // The logo builds itself pixel by pixel, the name types out, then three
  // little tiles show what COUNTER does, in the website's pixel style.
  Widget _boot() {
    const tiles = [
      (_artReceipt, 'TODAY', 'A little receipt\nevery morning.'),
      (_artStamps, 'STAMPS', 'Cards that count\nto the free one.'),
      (_artLock, 'PRIVATE', 'Nothing ever\nleaves the phone.'),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Spacer(flex: 3),
      Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 1500),
          curve: Curves.easeInOut,
          builder: (context, v, _) {
            final d = MediaQuery.of(context).size.height < 680 ? 92.0 : 112.0;
            return SizedBox(width: d, height: d, child: CustomPaint(painter: LogoPainter(v)));
          },
        ),
      ),
      const SizedBox(height: 18),
      Center(child: TypeText('COUNTER', style: t(72), delay: 1500, speed: 80)),
      Center(
        child: TypeText('EVERY CARD YOU CARRY. NOTHING ELSE.',
            style: pixel(10, color: Pal.muted), delay: 2200, speed: 22),
      ),
      const Spacer(flex: 2),
      // what COUNTER does: one quiet panel, three short lines
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(color: _tile, borderRadius: BorderRadius.circular(20)),
        child: Column(children: [
          for (var i = 0; i < tiles.length; i++)
            _Blink(
              delay: 3000 + i * 260,
              blink: false,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  border: i == 0 ? null : const Border(top: BorderSide(color: Color(0xFF26242C))),
                ),
                child: Row(children: [
                  SizedBox(
                    width: 44,
                    child: Center(
                        child: PixelArt(tiles[i].$1, size: 36, ink: _ink, accent: const Color(0xFFE5484D))),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(tiles[i].$2, style: pixel(9, color: _ink)),
                      const SizedBox(height: 4),
                      Text(tiles[i].$3.replaceAll('\n', ' '), style: ui(14, color: Pal.muted, height: 1.3)),
                    ]),
                  ),
                ]),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 16),
      _Blink(delay: 4000, child: _button('PRESS START', () => _go(1))),
      const SizedBox(height: 4),
      // a new phone, or after a full reset: bring everything back, no intro
      _Blink(
        delay: 4000,
        blink: false,
        child: Center(
          child: GestureDetector(
            onTap: _restore,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Text('HAVE A BACKUP? RESTORE IT', style: pixel(9, color: Pal.muted)),
            ),
          ),
        ),
      ),
      Center(child: Text('FREE · OPEN SOURCE · NO INTERNET', style: pixel(8, color: Pal.faint))),
      const SizedBox(height: 6),
    ]);
  }

  // ---------- 1: question ----------
  Widget _question() {
    const answers = [
      ['two', '1 OR 2'],
      ['five', '3 TO 5'],
      ['six', '6 OR MORE'],
      ['plastic', 'I CARRY PLASTIC CARDS'],
    ];
    return ListView(children: [
      _tag('Q-01', 'QUICK, HONEST QUESTION'),
      const SizedBox(height: 18),
      TypeText('HOW MANY APPS ON YOUR PHONE EXIST JUST TO SHOW A BARCODE?',
          style: t(40, color: Pal.ink), delay: 100, speed: 18),
      const SizedBox(height: 24),
      for (var i = 0; i < answers.length; i++)
        _Blink(
          delay: 900 + i * 120,
          blink: false,
          child: GestureDetector(
            onTap: () {
              _ans = answers[i][0];
              _go(2);
            },
            child: Container(
              constraints: const BoxConstraints(minHeight: 60),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(color: _tile, borderRadius: BorderRadius.circular(16), border: Border.all(color: _edge)),
              child: Row(children: [
                Text('> ', style: t(30, color: _c)),
                Expanded(child: Text(answers[i][1], style: t(30, color: Pal.ink))),
              ]),
            ),
          ),
        ),
    ]);
  }

  // ---------- 2: deal ----------
  Widget _deal() {
    final lines = <String, List<String>>{
      'two': ['TWO APPS.', 'TWO LOGINS.', 'TWO INBOXES OF OFFERS.'],
      'five': ['FIVE APPS.', 'FIVE LOGINS.', 'FIVE INBOXES OF OFFERS.'],
      'six': ['SIX-PLUS APPS.', 'SIX-PLUS LOGINS.', 'ENDLESS NOTIFICATIONS.'],
      'plastic': ['A FAT WALLET.', 'A CARD LEFT AT HOME.', 'AGAIN.'],
    }[_ans]!;
    const deal = [
      '[X] NO ACCOUNT',
      '[X] NO INTERNET PERMISSION',
      '[X] NO ADS, NO TRACKING',
      '[X] OPEN SOURCE',
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: ListView(children: [
          for (var i = 0; i < lines.length; i++)
            TypeText(lines[i], style: t(42, color: alpha(Pal.ink, 0.45)), delay: 100 + i * 500),
          TypeText("LET'S MAKE IT ONE.", style: t(42), delay: 1700),
          const SizedBox(height: 24),
          for (var i = 0; i < deal.length; i++)
            TypeText(deal[i], style: t(28, color: Pal.ink), delay: 2500 + i * 300),
        ]),
      ),
      _Blink(delay: 3700, blink: false, child: _button('SOUNDS GOOD', () => _go(3))),
    ]);
  }

  // ---------- 3: who ----------
  Widget _who() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: ListView(children: [
          _tag('M-01', 'YOUR MEMBER CARD'),
          const SizedBox(height: 14),
          TypeText('WHAT SHOULD WE CALL YOU?', style: t(48, color: Pal.ink), delay: 80),
          Text('OPTIONAL. STORED ON THIS PHONE ONLY.', style: t(22, color: alpha(_c, 0.75))),
          const SizedBox(height: 20),
          TextField(
            controller: _name,
            maxLength: 20,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
            style: t(32, color: Colors.white),
            cursorColor: _c,
            decoration: _input('NAME'),
          ),
        ]),
      ),
      _button(_name.text.trim().isEmpty ? 'SKIP NAME' : 'NEXT', () => _go(_look)),
    ]);
  }

  // ---------- 4: face + pattern ----------
  Widget _face() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: ListView(children: [
          _tag('M-02', 'PICK YOUR FACE'),
          const SizedBox(height: 14),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 3,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            children: [
              for (var i = 0; i < avatars.length; i++)
                GestureDetector(
                  onTap: () {
                    buzz('tick');
                    setState(() => _avatar = i);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _avatar == i ? _c : Colors.black,
                      border: Border.all(color: _c, width: _avatar == i ? 3 : 1),
                    ),
                    child: Column(children: [
                      Expanded(
                        child: PixelArt(avatars[i],
                            size: 80,
                            ink: _avatar == i ? onColor(_c) : _c,
                            accent: _avatar == i ? onColor(_c) : _c),
                      ),
                      Text(avatarNames[i],
                          style: t(20, color: _avatar == i ? onColor(_c) : _c)),
                    ]),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 22),
          _tag('M-03', 'PICK A PATTERN'),
          const SizedBox(height: 12),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 3,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.6,
            children: [
              for (final p in cardPatterns)
                GestureDetector(
                  onTap: () {
                    buzz('tick');
                    setState(() => _pattern = p);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    decoration: BoxDecoration(
                      color: _pattern == p ? _c : alpha(_c, 0.14),
                      border: Border.all(color: _c, width: _pattern == p ? 3 : 1),
                    ),
                    // keep every pattern inside its own tile
                    child: ClipRect(
                      child: Stack(children: [
                        Positioned.fill(child: PatternLayer(p, opacity: _pattern == p ? 0.35 : 0.5)),
                        Positioned(
                          left: 6,
                          bottom: 2,
                          child: Text(p.toUpperCase(),
                              style: t(20, color: _pattern == p ? onColor(_c) : Colors.white)),
                        ),
                        if (_pattern == p)
                          Positioned(
                              right: 6, top: 4, child: Text('✓', style: t(22, color: onColor(_c)))),
                      ]),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 22),
          _tag('M-03B', 'YOUR CARD SO FAR'),
          const SizedBox(height: 12),
          IgnorePointer(child: MemberCard(p: _profile, retro: true, animate: false)),
        ]),
      ),
      _button('NEXT', () => _go(5)),
    ]);
  }

  // ---------- 8: normal or 1-bit ----------
  Widget _lookStep() {
    Widget option(bool oneBit, String title, String line, Widget swatch) {
      final on = _oneBit == oneBit;
      return GestureDetector(
        onTap: () {
          buzz('tick');
          setState(() => _oneBit = oneBit);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _tile,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: on ? _ink : _edge, width: on ? 2 : 1),
          ),
          child: Row(children: [
            SizedBox(width: 92, height: 58, child: swatch),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: t(30, color: Pal.ink)),
                Text(line, style: t(20, color: alpha(_ink, 0.6))),
              ]),
            ),
            Text(on ? '[X]' : '[ ]', style: t(26, color: on ? _ink : alpha(_ink, 0.4))),
          ]),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: ListView(children: [
          _tag('M-02', 'HOW SHOULD IT LOOK?'),
          const SizedBox(height: 14),
          TypeText('PICK ONE.', style: t(48, color: Pal.ink), delay: 80),
          const SizedBox(height: 18),
          option(
            false,
            'NORMAL',
            'COLOUR, DEPTH, CARDS YOU CAN TILT.',
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                gradient: LinearGradient(colors: [_c, partnerOf(_c)]),
              ),
            ),
          ),
          option(
            true,
            '1-BIT',
            'BLACK AND WHITE. JUST YOUR CARDS AND CODES.',
            DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _ink, width: 2),
              ),
              child: Center(child: Text('C', style: t(30))),
            ),
          ),
          const SizedBox(height: 6),
          Text('YOU CAN SWITCH ANY TIME IN SETTINGS > LOOK.', style: t(20, color: alpha(_ink, 0.5))),
        ]),
      ),
      // 1-bit has no colour to pick, so it goes straight to the signature
      _button(_oneBit ? 'NEXT: SIGN IT' : 'NEXT: YOUR COLOUR', () => _go(_oneBit ? 6 : 5)),
    ]);
  }

  // ---------- 5: colour ----------
  Widget _colour() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: ListView(children: [
          _tag('M-04', 'PICK YOUR COLOUR'),
          const SizedBox(height: 8),
          Text('THE WHOLE SCREEN FOLLOWS. SO WILL THE APP.', style: t(22, color: alpha(_c, 0.75))),
          const SizedBox(height: 18),
          ColorWheel(
            value: _c,
            size: 230,
            retro: true,
            onChanged: (c) => setState(() => _c = c),
          ),
          const SizedBox(height: 20),
        ]),
      ),
      const SizedBox(height: 14),
      _button('USE THIS COLOUR', () => _go(6)),
    ]);
  }

  // ---------- 6: sign ----------
  Widget _sign() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: ListView(children: [
          _tag('M-05', 'SIGN YOUR CARD'),
          const SizedBox(height: 14),
          TypeText('DRAW WITH YOUR FINGER.', style: t(40, color: Pal.ink), delay: 80),
          Text('IT COMES OUT PIXELATED. LIKE EVERYTHING HERE. OR SKIP IT.',
              style: t(22, color: alpha(_c, 0.75))),
          const SizedBox(height: 18),
          Container(
            decoration: BoxDecoration(border: Border.all(color: _c, width: 2)),
            child: SignaturePad(
              cells: _sig,
              ink: _sigColor != 0 ? Color(_sigColor) : _c,
              paper: const Color(0xFF07060A),
              hint: 'SIGN HERE',
              brush: _brush,
              style: _sigStyle,
              onStrokeStart: () {
                _undo.add(Set.of(_sig));
                if (_undo.length > 30) _undo.removeAt(0);
              },
              onChanged: (s) => setState(() => _sig = s),
            ),
          ),
          const SizedBox(height: 10),
          Row(children: [
            GestureDetector(
              onTap: _undo.isEmpty
                  ? null
                  : () {
                      setState(() => _sig = _undo.removeLast());
                    },
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Text('[ UNDO ]', style: t(24, color: _undo.isEmpty ? alpha(_c, 0.3) : _c)),
              ),
            ),
            const Spacer(),
            GestureDetector(
              onTap: () {
                _undo.add(Set.of(_sig));
                setState(() => _sig = {});
              },
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Text('[ CLEAR ]', style: t(24)),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          SignatureControls(
            retro: true,
            accent: _c,
            brush: _brush,
            style: _sigStyle,
            color: _sigColor,
            onBrush: (b) => setState(() => _brush = b),
            onStyle: (v) => setState(() => _sigStyle = v),
            onColor: (c) => setState(() => _sigColor = c),
          ),
          const SizedBox(height: 16),
          Text('OR STAMP YOUR INITIALS', style: t(22, color: alpha(_c, 0.75))),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _initials,
                maxLength: 5,
                textCapitalization: TextCapitalization.characters,
                style: t(30, color: Colors.white),
                cursorColor: _c,
                decoration: _input('INITIALS'),
              ),
            ),
            const SizedBox(width: 10),
            GestureDetector(
              onTap: () async {
                final txt = _initials.text.trim().toUpperCase();
                if (txt.isEmpty) return;
                final cells = await textToCells(txt);
                if (!mounted) return;
                _undo.add(Set.of(_sig));
                setState(() => _sig = cells);
              },
              child: Container(
                height: 60,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: _c),
                child: Text('STAMP', style: t(28, color: onColor(_c))),
              ),
            ),
          ]),
          // room to breathe above the big button, so the last row never touches it
          const SizedBox(height: 28),
        ]),
      ),
      const SizedBox(height: 14),
      _button(_sig.isEmpty ? 'SKIP SIGNATURE' : 'PRINT MY CARD', () => _go(_last)),
    ]);
  }

  /// 1-bit's own welcome: no colour, no bloom, a few lines typed into the
  /// terminal while the printed card fades away beneath them.
  Widget _terminalWelcome() {
    const lines = [
      '> WELCOME TO COUNTER.',
      '> MODE: 1-BIT',
      '> NO COLOUR. NO FRILLS.',
      '> READY.',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < lines.length; i++)
          TypeText(lines[i], style: t(34, color: i == lines.length - 1 ? _ink : alpha(_ink, 0.7)), delay: 200 + i * 650),
      ]),
    );
  }

  // ---------- 7: the card ----------
  Widget _card() {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AnimatedOpacity(
        opacity: _morph ? 0 : 1,
        duration: const Duration(milliseconds: 400),
        child: _tag('M-06', 'CARD ISSUED'),
      ),
      const SizedBox(height: 14),
      // the welcome slides in above, gently pushing the card down rather than
      // swapping it for a new one
      AnimatedSize(
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeInOutCubic,
        alignment: Alignment.topCenter,
        child: _morph && _oneBit
            ? _terminalWelcome()
            : _morph
            ? TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 1000),
                curve: Curves.easeInOutCubic,
                builder: (context, v, child) => Opacity(
                  opacity: v,
                  child: Transform.translate(offset: Offset(0, 10 * (1 - v)), child: child),
                ),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text('Welcome in.',
                      textAlign: TextAlign.center,
                      style: ui(40, weight: FontWeight.w800, color: Colors.white, spacing: -1.2)),
                ),
              )
            : const SizedBox(width: double.infinity),
      ),
      // the printed card and the real one sit in the same place: one slowly
      // fades out as the other sharpens in over it, so it reads as one card
      Stack(children: [
        AnimatedOpacity(
          opacity: _morph ? 0 : 1,
          duration: const Duration(milliseconds: 1100),
          curve: Curves.easeInOutCubic,
          child: AnimatedBuilder(
            animation: _print,
            builder: (context, child) {
              final v = Curves.easeOutCubic.transform(_print.value);
              return Column(children: [
                Container(height: 6, color: _c), // the printer slot
                ClipRect(
                  child: Align(
                    alignment: Alignment.topCenter,
                    heightFactor: v,
                    child: child,
                  ),
                ),
              ]);
            },
            child: MemberCard(p: _profile, retro: true),
          ),
        ),
        if (_morph && !_oneBit)
          Positioned(
            left: 0,
            right: 0,
            top: 6,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 1100),
              curve: Curves.easeInOutCubic,
              builder: (context, v, child) => Opacity(opacity: v, child: child),
              child: Depixel(child: MemberCard(p: _profile)),
            ),
          ),
      ]),
      const Spacer(),
      AnimatedOpacity(
        opacity: _morph ? 0 : 1,
        duration: const Duration(milliseconds: 400),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TypeText("THIS IS THE ONLY CARD WE'LL EVER GIVE YOU.\nEVERYTHING ELSE IS YOURS TO ADD.",
              style: t(26, color: Pal.ink), delay: 1500),
          const SizedBox(height: 18),
          _Blink(delay: 2400, blink: false, child: _button('ADD MY FIRST CARD', () => _finish(true))),
          const SizedBox(height: 10),
          _Blink(
              delay: 2500,
              blink: false,
              child: _button('LATER', () => _finish(false), filled: false)),
        ]),
      ),
    ]);
  }
}

/// Bumped by a tap: every typing line finishes and every delayed button shows.
final _hurry = ValueNotifier<int>(0);

/// Types text out character by character, with a block cursor.
class TypeText extends StatefulWidget {
  const TypeText(this.text,
      {super.key, required this.style, this.delay = 0, this.speed = 24});
  final String text;
  final TextStyle style;
  final int delay;

  /// ms per character
  final int speed;

  @override
  State<TypeText> createState() => _TypeTextState();
}

class _TypeTextState extends State<TypeText> {
  int _n = 0;
  Timer? _t;
  bool _done = false;

  void _finishNow() {
    if (_done || !mounted) return;
    _done = true;
    _t?.cancel();
    setState(() => _n = widget.text.length);
  }

  @override
  void initState() {
    super.initState();
    _hurry.addListener(_finishNow);
    Future<void>.delayed(Duration(milliseconds: widget.delay), () {
      if (!mounted || _done) return;
      _t = Timer.periodic(Duration(milliseconds: widget.speed), (t) {
        if (!mounted) {
          t.cancel();
          return;
        }
        setState(() => _n++);
        if (_n >= widget.text.length) {
          _done = true;
          t.cancel();
        }
      });
    });
  }

  @override
  void dispose() {
    _hurry.removeListener(_finishNow);
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final done = _n >= widget.text.length;
    final shown = widget.text.substring(0, _n.clamp(0, widget.text.length));
    return Semantics(
      label: widget.text,
      child: ExcludeSemantics(
        child: Text(done || _n == 0 ? shown : '$shown█', style: widget.style),
      ),
    );
  }
}

/// Appears after a delay, then (optionally) blinks once to draw the eye.
class _Blink extends StatefulWidget {
  const _Blink({required this.child, this.delay = 0, this.blink = true});
  final Widget child;
  final int delay;
  final bool blink;

  @override
  State<_Blink> createState() => _BlinkState();
}

class _BlinkState extends State<_Blink> {
  double _o = 0;
  bool _shown = false;

  void _showNow() {
    if (_shown || !mounted) return;
    _shown = true;
    setState(() => _o = 1);
  }

  @override
  void initState() {
    super.initState();
    _hurry.addListener(_showNow);
    Future<void>.delayed(Duration(milliseconds: widget.delay), () async {
      if (!mounted || _shown) return;
      _shown = true;
      setState(() => _o = 1);
      if (!widget.blink) return;
      for (var i = 0; i < 2; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 260));
        if (!mounted) return;
        setState(() => _o = 0.2);
        await Future<void>.delayed(const Duration(milliseconds: 260));
        if (!mounted) return;
        setState(() => _o = 1);
      }
    });
  }

  @override
  void dispose() {
    _hurry.removeListener(_showNow);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _o,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      child: IgnorePointer(ignoring: _o == 0, child: widget.child),
    );
  }
}


/// Renders text in the pixel font into the 32x12 signature grid.
Future<Set<int>> textToCells(String text) async {
  final rec = dui.PictureRecorder();
  final canvas = Canvas(rec);
  final tp = TextPainter(
    text: TextSpan(
        text: text,
        style: const TextStyle(fontFamily: 'Silkscreen', fontSize: 8, color: Colors.white, height: 1)),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, Offset(((sigCols - tp.width) / 2).floorToDouble(), ((sigRows - tp.height) / 2).floorToDouble()));
  final img = await rec.endRecording().toImage(sigCols, sigRows);
  final bd = await img.toByteData(format: dui.ImageByteFormat.rawRgba);
  final out = <int>{};
  if (bd == null) return out;
  for (var i = 0; i < sigCols * sigRows; i++) {
    if (bd.getUint8(i * 4 + 3) > 110) out.add(i);
  }
  return out;
}

/// Grid, side rails with ticks, blinking corner readouts and a faint CRT
/// flicker behind the retro onboarding.
class _RetroBackdrop extends StatefulWidget {
  const _RetroBackdrop({required this.color, required this.step});
  final Color color;
  final int step;

  @override
  State<_RetroBackdrop> createState() => _RetroBackdropState();
}

class _RetroBackdropState extends State<_RetroBackdrop> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(seconds: 2))
    ..repeat();
  final _r = math.Random();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final col = widget.color;
    final small = mono(15, color: alpha(col, 0.55));
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final blink = _c.value < 0.5;
        final flicker = _r.nextDouble() < 0.06 ? _r.nextDouble() * 0.05 : 0.0;
        final frame = (_c.value * 999).floor();
        return Stack(children: [
          Positioned.fill(
            child: RepaintBoundary(child: CustomPaint(painter: _GridPainter(col))),
          ),
          // side rails
          Positioned(
            left: 12,
            top: 90,
            bottom: 90,
            child: CustomPaint(size: const Size(14, double.infinity), painter: _RailPainter(col, false)),
          ),
          Positioned(
            right: 12,
            top: 90,
            bottom: 90,
            child: CustomPaint(size: const Size(14, double.infinity), painter: _RailPainter(col, true)),
          ),
          // corner readouts
          Positioned(
            left: 30,
            bottom: 14,
            child: SafeArea(
              child: Text('SIG ${blink ? '▮▯▯' : '▯▯▯'} NONE   MEM 0B', style: small),
            ),
          ),
          Positioned(
            right: 30,
            bottom: 14,
            child: SafeArea(
              child: Text('FRM ${frame.toString().padLeft(3, '0')}  ${blink ? '●' : '○'} REC',
                  style: small),
            ),
          ),
          Positioned(
            right: 32,
            top: 70,
            child: SafeArea(
              child: Text('STEP ${widget.step.toString().padLeft(2, '0')} · UPLINK OFF', style: small),
            ),
          ),
          if (flicker > 0)
            Positioned.fill(child: ColoredBox(color: alpha(Colors.black, flicker))),
        ]);
      },
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.c);
  final Color c;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = alpha(c, 0.05);
    for (double x = 0; x < size.width; x += 24) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 1, size.height), p);
    }
    for (double y = 0; y < size.height; y += 24) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), p);
    }
    final d = Paint()..color = alpha(c, 0.14);
    for (double x = 0; x < size.width; x += 96) {
      for (double y = 0; y < size.height; y += 96) {
        canvas.drawRect(Rect.fromLTWH(x - 1, y - 1, 3, 3), d);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter old) => old.c != c;
}

class _RailPainter extends CustomPainter {
  _RailPainter(this.c, this.right);
  final Color c;
  final bool right;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = alpha(c, 0.45);
    final x = right ? size.width - 1 : 0.0;
    canvas.drawRect(Rect.fromLTWH(x, 0, 1, size.height), p);
    for (double y = 0; y < size.height; y += 8) {
      final long = (y % 64) == 0;
      final w = long ? 10.0 : 4.0;
      canvas.drawRect(Rect.fromLTWH(right ? size.width - w : 0, y, w, 1), p);
    }
  }

  @override
  bool shouldRepaint(covariant _RailPainter old) => old.c != c;
}


// ---------------------------------------------------------------------------
// Pixel pieces for the onboarding
// ---------------------------------------------------------------------------

const _artReceipt = [
  '............',
  '.##########.',
  '.#........#.',
  '.#.aaaa.a.#.',
  '.#........#.',
  '.#.####.#.#.',
  '.#.###..#.#.',
  '.#........#.',
  '.#.#.##.#.#.',
  '.#.#.##.#.#.',
  '.#.#.#..#.#.',
  '.#.#.#.##.#.',
  '.#........#.',
  '.#.#.#.#.##.',
  '.##.#.#.#.#.',
  '............',
];
const _artStamps = [
  '................',
  '.##############.',
  '.#............#.',
  '.#.##.##.##...#.',
  '.#.##.##.##...#.',
  '.#............#.',
  '.#.##.##.aa...#.',
  '.#.##.##.aa...#.',
  '.#............#.',
  '.##############.',
  '................',
];
const _artLock = [
  '....####....',
  '...#....#...',
  '..#......#..',
  '..#......#..',
  '..#......#..',
  '.##########.',
  '.#........#.',
  '.#...aa...#.',
  '.#...aa...#.',
  '.#....a...#.',
  '.#........#.',
  '.##########.',
];

/// The COUNTER app icon: a red tile with the pixel C. [reveal] 0..1 builds
/// the C one pixel at a time, in a fixed scattered order.
class LogoPainter extends CustomPainter {
  const LogoPainter(this.reveal);
  final double reveal;

  static const _px = [
    [4, 1], [5, 1], [6, 1], [7, 1], [2, 2], [3, 2], [8, 2], [9, 2], [2, 3], [9, 3], [1, 4], [1, 5],
    [1, 6], [1, 7], [2, 8], [9, 8], [2, 9], [3, 9], [8, 9], [9, 9], [4, 10], [5, 10], [6, 10], [7, 10],
  ];
  static const _order = [7, 19, 2, 13, 22, 0, 10, 16, 5, 21, 3, 12, 18, 8, 1, 23, 14, 6, 20, 11, 4, 17, 9, 15];

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 16.8;
    final tile = Curves.easeOut.transform((reveal * 3).clamp(0.0, 1.0));
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(0.7 + 0.3 * tile);
    canvas.translate(-size.width / 2, -size.height / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(3.4 * k)),
      Paint()..color = const Color(0xFFE5484D).withValues(alpha: tile),
    );
    final shown = (((reveal - 0.2) / 0.8).clamp(0.0, 1.0) * _px.length).round();
    final white = Paint()..color = Colors.white;
    for (var n = 0; n < shown; n++) {
      final p = _px[_order[n]];
      canvas.drawRect(Rect.fromLTWH((p[0] + 2.4) * k, (p[1] + 2.4) * k, k + 0.4, k + 0.4), white);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant LogoPainter old) => old.reveal != reveal;
}

/// A faint grid of dots behind everything, like graph paper.
class _Dots extends CustomPainter {
  const _Dots();

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = const Color(0x0FECE8DF);
    for (var y = 12.0; y < size.height; y += 22) {
      for (var x = 12.0; x < size.width; x += 22) {
        canvas.drawRect(Rect.fromLTWH(x, y, 2, 2), p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Dots old) => false;
}

/// Shows its child as chunky 8-bit pixels that sharpen, step by step, into
/// the real thing. It takes snapshots of the child at a few tiny sizes and
/// blows them up without smoothing.
class Depixel extends StatefulWidget {
  const Depixel({super.key, required this.child});
  final Widget child;

  @override
  State<Depixel> createState() => _DepixelState();
}

class _DepixelState extends State<Depixel> {
  final _key = GlobalKey();
  final List<dui.Image> _frames = [];
  int _i = 0;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<void> _run() async {
    try {
      final b = _key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (b == null) throw StateError('no boundary');
      for (final r in const [0.035, 0.06, 0.1, 0.17, 0.3, 0.55]) {
        _frames.add(await b.toImage(pixelRatio: r));
      }
      if (!mounted) return;
      for (var i = 0; i < _frames.length; i++) {
        setState(() => _i = i);
        buzz('tick');
        await Future<void>.delayed(Duration(milliseconds: i == 0 ? 420 : 170));
        if (!mounted) return;
      }
    } catch (_) {}
    if (mounted) setState(() => _done = true);
  }

  @override
  void dispose() {
    for (final f in _frames) {
      f.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      RepaintBoundary(key: _key, child: widget.child),
      if (!_done)
        Positioned.fill(
          child: _frames.isEmpty
              ? const ColoredBox(color: Colors.black)
              : RawImage(image: _frames[_i], fit: BoxFit.fill, filterQuality: FilterQuality.none),
        ),
    ]);
  }
}
