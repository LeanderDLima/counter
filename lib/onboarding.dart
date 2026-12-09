import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'pixel.dart';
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
      'COUNTER OS V1.0',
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
          TypeText(lines[i], style: t(24), delay: 200 + i * 420),
        const Spacer(),
        TypeText('COUNTER', style: t(88, color: _c), delay: 2900, speed: 90),
        TypeText('EVERY CARD YOU CARRY.\nNOTHING ELSE.',
            style: t(34, color: Pal.ink), delay: 3700),
        const SizedBox(height: 26),
        _Blink(delay: 4600, child: _button('PRESS START', () => _go(1))),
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
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in cardPatterns)
              GestureDetector(
                onTap: () => setState(() => _pattern = p),
                child: Container(
                  width: 100,
                  height: 58,
                  decoration: BoxDecoration(
                    color: alpha(_c, _pattern == p ? 0.55 : 0.18),
                    border: Border.all(color: _c, width: _pattern == p ? 3 : 1),
                  ),
                  child: Stack(children: [
                    Positioned.fill(child: PatternLayer(p, opacity: 0.5)),
                    Positioned(
                      left: 6,
                      bottom: 2,
                      child: Text(p.toUpperCase(), style: t(20, color: Colors.white)),
                    ),
                  ]),
                ),
              ),
          ]),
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
              ink: _c,
              paper: const Color(0xFF07060A),
              hint: 'SIGN HERE',
              onChanged: (s) => setState(() => _sig = s),
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: GestureDetector(
              onTap: () => setState(() => _sig = {}),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text('[ CLEAR ]', style: t(24)),
              ),
            ),
          ),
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
