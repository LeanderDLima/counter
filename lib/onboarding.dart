import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as dui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'pixel.dart';
import 'settings.dart' show SignatureControls;
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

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
  late Color _c = widget.store.accent;
  final _name = TextEditingController();
  final _city = TextEditingController();
  DateTime? _dob;
  int _avatar = 0;
  String _pattern = 'dots';
  Set<int> _sig = {};
  bool _morph = false;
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

  void _go(int s) {
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();
    setState(() => _step = s < 0 ? 0 : (s > _last ? _last : s));
    if (_step == _last) {
      _print.forward(from: 0);
    }
  }

  Future<void> _finish(bool addFirst) async {
    if (_morph) return;
    HapticFeedback.heavyImpact();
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
    setState(() => _morph = true);
    await Future<void>.delayed(const Duration(milliseconds: 1300));
    if (mounted) widget.onDone(addFirst);
  }

  TextStyle t(double size, {Color? color}) => mono(size, color: color ?? _c);

  MemberProfile get _profile => MemberProfile(
        color: _c,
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
        if (!didPop && !_morph) _go(_step - 1);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          // the modern bloom that takes over during the morph
          Positioned.fill(
            child: AnimatedOpacity(
              opacity: _morph ? 1 : 0,
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOut,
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
              duration: const Duration(milliseconds: 600),
              child: IgnorePointer(
                child: Stack(children: [
                  Positioned.fill(child: _RetroBackdrop(color: _c, step: _step)),
                  const Positioned.fill(child: Scanlines(opacity: 0.28)),
                  Positioned.fill(
                    child: SafeArea(
                      child: Container(
                        margin: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                            border: Border.all(color: alpha(_c, 0.7), width: 1.5)),
                      ),
                    ),
                  ),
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
                  if (_step > 0 && _step < _last)
                    AnimatedOpacity(
                      opacity: _morph ? 0 : 1,
                      duration: const Duration(milliseconds: 300),
                      child: _progress(),
                    ),
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _statusBar() {
    return Row(children: [
      Container(
        color: _c,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Text('COUNTER OS', style: t(22, color: onColor(_c))),
      ),
      const SizedBox(width: 10),
      Text('${two(_now.hour)}:${two(_now.minute)}:${two(_now.second)}', style: t(22)),
      const Spacer(),
      if (_step > 0 && _step < _last)
        GestureDetector(
          onTap: () => _go(_last),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Text('SKIP >>', style: t(22)),
          ),
        )
      else
        Text('● OFFLINE', style: t(22)),
    ]);
  }

  Widget _progress() {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(children: [
        GestureDetector(
          onTap: () => _go(_step - 1),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 12, 8),
            child: Text('< BACK', style: t(22)),
          ),
        ),
        Expanded(
          child: Row(
            children: List.generate(
              _last - 1,
              (i) => Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: 10,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  color: i < _step ? _c : alpha(_c, 0.18),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text('${two(_step)}/${two(_last - 1)}', style: t(22)),
      ]),
    );
  }

  Widget _button(String label, VoidCallback onTap, {bool filled = true}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 60,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: filled ? _c : Colors.transparent,
          border: Border.all(color: _c, width: 2),
        ),
        child: Text('[ $label ]', style: t(30, color: filled ? onColor(_c) : _c)),
      ),
    );
  }

  Widget _tag(String id, String label) => Row(children: [
        Container(
            color: _c,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(id, style: t(22, color: onColor(_c)))),
        const SizedBox(width: 8),
        Expanded(child: Text(label, style: t(22))),
      ]);

  InputDecoration _input(String label) => InputDecoration(
        labelText: label,
        labelStyle: t(22, color: alpha(_c, 0.7)),
        floatingLabelStyle: t(22),
        filled: true,
        fillColor: Colors.black,
        counterText: '',
        border: OutlineInputBorder(
            borderRadius: BorderRadius.zero, borderSide: BorderSide(color: alpha(_c, 0.6))),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.zero, borderSide: BorderSide(color: alpha(_c, 0.6))),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.zero, borderSide: BorderSide(color: _c, width: 2)),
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
      default:
        return _card();
    }
  }

  // ---------- 0: boot ----------
  Widget _boot() {
    const lines = [
      'COUNTER OS V0.2 BETA',
      '(C) 2026 · OPEN SOURCE · GPL-3',
      '> MEMORY CHECK ........... OK',
      '> CHECKING NETWORK ....... NONE',
      '> TRACKERS ............... 0',
      '> ACCOUNTS ............... 0',
      '> CARDS ON THIS PHONE .... 0',
      '> READY.',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        for (var i = 0; i < lines.length; i++)
          TypeText(lines[i], style: t(i < 2 ? 20 : 24, color: i < 2 ? alpha(_c, 0.6) : null), delay: 200 + i * 360),
        const Spacer(),
        TypeText('COUNTER', style: t(88, color: _c), delay: 3300, speed: 90),
        TypeText('EVERY CARD YOU CARRY.\nNOTHING ELSE.',
            style: t(34, color: Pal.ink), delay: 4100),
        const SizedBox(height: 26),
        _Blink(delay: 5000, child: _button('PRESS START', () => _go(1))),
        const SizedBox(height: 10),
        Center(child: Text('FREE · OPEN SOURCE · NO INTERNET', style: t(20, color: alpha(_c, 0.7)))),
        const SizedBox(height: 10),
      ],
    );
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
              decoration: BoxDecoration(border: Border.all(color: alpha(_c, 0.5))),
              child: Row(children: [
                Text('> ', style: t(30)),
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
          TypeText('WHO ARE YOU?', style: t(48, color: Pal.ink), delay: 80),
          Text('ALL OPTIONAL. STORED ON THIS PHONE ONLY.', style: t(22, color: alpha(_c, 0.75))),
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
          const SizedBox(height: 14),
          GestureDetector(
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _dob ?? DateTime(2008, 1, 1),
                firstDate: DateTime(1920),
                lastDate: DateTime.now(),
              );
              if (d != null) setState(() => _dob = d);
            },
            child: Container(
              height: 62,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(border: Border.all(color: alpha(_c, 0.6))),
              child: Row(children: [
                Text('BIRTHDAY', style: t(22, color: alpha(_c, 0.7))),
                const Spacer(),
                Text(
                    _dob == null
                        ? 'SET >'
                        : '${two(_dob!.day)} ${monthsShort[_dob!.month - 1]} ${_dob!.year}',
                    style: t(30, color: Colors.white)),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _city,
            maxLength: 18,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
            style: t(32, color: Colors.white),
            cursorColor: _c,
            decoration: _input('CITY'),
          ),
          const SizedBox(height: 6),
          Text('YOUR BIRTHDAY SHOWS AS DAY + MONTH ONLY.', style: t(20, color: alpha(_c, 0.6))),
        ]),
      ),
      _button('NEXT', () => _go(4)),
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
                    HapticFeedback.selectionClick();
                    setState(() => _avatar = i);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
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
                    HapticFeedback.selectionClick();
                    setState(() => _pattern = p);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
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
        ]),
      ),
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
          Text('IT COMES OUT PIXELATED. LIKE EVERYTHING HERE.',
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
        ]),
      ),
      _button(_sig.isEmpty ? 'SKIP SIGNATURE' : 'PRINT MY CARD', () => _go(_last)),
    ]);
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
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 900),
        switchInCurve: Curves.easeOutBack,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: ScaleTransition(scale: Tween(begin: 0.85, end: 1.0).animate(a), child: child),
        ),
        child: _morph
            ? KeyedSubtree(
                key: const ValueKey('modern'),
                child: Column(children: [
                  Text('Welcome in.',
                      style: ui(40, weight: FontWeight.w800, color: Colors.white, spacing: -1.2)),
                  const SizedBox(height: 16),
                  MemberCard(p: _profile),
                ]),
              )
            : KeyedSubtree(
                key: const ValueKey('retro'),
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
      ),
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

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(Duration(milliseconds: widget.delay), () {
      if (!mounted) return;
      _t = Timer.periodic(Duration(milliseconds: widget.speed), (t) {
        if (!mounted) {
          t.cancel();
          return;
        }
        setState(() => _n++);
        if (_n >= widget.text.length) t.cancel();
      });
    });
  }

  @override
  void dispose() {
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

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(Duration(milliseconds: widget.delay), () async {
      if (!mounted) return;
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
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _o,
      duration: const Duration(milliseconds: 120),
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
