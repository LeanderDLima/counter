import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

/// Fades and lifts a child in after a delay.
class Rise extends StatefulWidget {
  const Rise({super.key, required this.child, this.delay = 0, this.drop = false});
  final Widget child;
  final int delay;

  /// Drop in from above in pixel steps instead of rising.
  final bool drop;

  @override
  State<Rise> createState() => _RiseState();
}

class _RiseState extends State<Rise> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.drop ? 450 : 600));

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(Duration(milliseconds: widget.delay), () {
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
        double v = Curves.easeOutCubic.transform(_c.value);
        if (widget.drop) v = (_c.value * 5).floor() / 5;
        final dy = widget.drop ? -28 * (1 - v) : 14 * (1 - v);
        return Opacity(
          opacity: v.clamp(0.0, 1.0).toDouble(),
          child: Transform.translate(offset: Offset(0, dy), child: child),
        );
      },
      child: widget.child,
    );
  }
}

class Onboarding extends StatefulWidget {
  const Onboarding({super.key, required this.store});
  final Store store;

  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding>
    with SingleTickerProviderStateMixin {
  int _step = 0;
  String _ans = 'five';
  late Color _color = widget.store.accent;
  final _name = TextEditingController();
  Set<int> _sig = {};
  late final AnimationController _bloom = AnimationController(
      vsync: this, duration: const Duration(seconds: 9))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _bloom.dispose();
    _name.dispose();
    super.dispose();
  }

  void _go(int s) {
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();
    setState(() => _step = s < 0 ? 0 : (s > 5 ? 5 : s));
  }

  Future<void> _finish({required bool addFirst}) async {
    widget.store.pendingAdd = addFirst;
    await widget.store.finishOnboarding(
        accent: _color, name: _name.text, signature: _sig);
  }

  double get _bloomOpacity {
    switch (_step) {
      case 0:
        return 1;
      case 3:
        return 0.45;
      case 5:
        return 0.5;
      default:
        return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final second = partnerOf(_color);
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(_step == 5 ? 4 : _step - 1);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(children: [
          Positioned.fill(
            child: AnimatedOpacity(
              opacity: _bloomOpacity,
              duration: const Duration(milliseconds: 900),
              child: AnimatedBuilder(
                animation: _bloom,
                builder: (context, _) {
                  final t = Curves.easeInOut.transform(_bloom.value);
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment(-0.6 + 0.5 * t, -0.7 + 0.3 * t),
                        radius: 1.5,
                        colors: [_color, alpha(second, 0.8), Colors.black],
                        stops: const [0, 0.5, 1],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          SafeArea(
            child: Column(children: [
              if (_step >= 1 && _step <= 4) _topBar(),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 380),
                  switchInCurve: Curves.easeOutCubic,
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position: Tween(
                              begin: const Offset(0.06, 0), end: Offset.zero)
                          .animate(a),
                      child: child,
                    ),
                  ),
                  child: KeyedSubtree(
                      key: ValueKey(_step), child: _stepView(second)),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: Row(children: [
        IconButton(
            tooltip: 'Back',
            onPressed: () => _go(_step - 1),
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20)),
        const Spacer(),
        Semantics(
          label: 'Step $_step of 4',
          child: Row(
            children: List.generate(
              4,
              (i) => AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: 10,
                height: 10,
                color: i < _step ? Pal.ink : Pal.line,
              ),
            ),
          ),
        ),
        const Spacer(),
        TextButton(
          onPressed: () => _go(5),
          child: Text('Skip', style: ui(15, color: Pal.muted)),
        ),
      ]),
    );
  }

  /// A step: scrolling content with one button pinned at the bottom.
  Widget _page(List<Widget> children, Widget? bottom,
      {EdgeInsets padding = const EdgeInsets.fromLTRB(24, 24, 24, 0)}) {
    return Column(children: [
      Expanded(
        child: SingleChildScrollView(
          padding: padding,
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children),
        ),
      ),
      if (bottom != null)
        Padding(padding: const EdgeInsets.fromLTRB(24, 12, 24, 24), child: bottom),
    ]);
  }

  Widget _h1(String t, {double size = 32}) => Text(t,
      style: ui(size,
          weight: FontWeight.w800,
          color: Colors.white,
          height: 1.1,
          spacing: -0.8));

  Widget _stepView(Color second) {
    switch (_step) {
      case 0:
        return _bloomStep();
      case 1:
        return _questionStep();
      case 2:
        return _dealStep();
      case 3:
        return _colourStep();
      case 4:
        return _signStep();
      default:
        return _cardStep();
    }
  }

  Widget _bloomStep() {
    const word = 'COUNTER';
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Semantics(
            label: word,
            child: ExcludeSemantics(
              child: Row(children: [
                for (var i = 0; i < word.length; i++)
                  Rise(
                      drop: true,
                      delay: 200 + i * 80,
                      child: Text(word[i], style: pixel(46))),
              ]),
            ),
          ),
          const SizedBox(height: 18),
          Rise(
              delay: 900,
              child: _h1('Every card you carry.\nNothing else.', size: 34)),
          const SizedBox(height: 26),
          Rise(
              delay: 1200,
              child: BigButton(
                  label: 'Begin', arrow: true, height: 76, onPressed: () => _go(1))),
          const SizedBox(height: 14),
          Rise(
            delay: 1400,
            child: Text('Free · open source · works with no internet',
                textAlign: TextAlign.center,
                style: ui(14, color: alpha(Colors.white, 0.9))),
          ),
        ],
      ),
    );
  }

  Widget _questionStep() {
    const answers = [
      ['two', '1 or 2'],
      ['five', '3 to 5'],
      ['six', '6 or more'],
      ['plastic', 'I carry plastic cards'],
    ];
    return _page([
      Rise(child: Text('A quick, honest question', style: ui(14, color: Pal.muted))),
      const SizedBox(height: 16),
      Rise(
          delay: 80,
          child: _h1('How many apps on your phone exist just to show a barcode?')),
      const SizedBox(height: 24),
      for (var i = 0; i < answers.length; i++)
        Rise(
          delay: 200 + i * 70,
          child: InkWell(
            onTap: () {
              _ans = answers[i][0];
              _go(2);
            },
            child: Container(
              constraints: const BoxConstraints(minHeight: 64),
              decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: Color(0xFF1F1D24)))),
              child: Row(children: [
                Expanded(
                    child: Text(answers[i][1],
                        style: ui(24, weight: FontWeight.w600, color: Colors.white))),
                const Icon(Icons.arrow_forward_rounded, color: Pal.faint),
              ]),
            ),
          ),
        ),
    ], null);
  }

  Widget _dealStep() {
    final lines = <String, List<String>>{
      'two': ['Two apps.', 'Two logins.', 'Two inboxes of offers.'],
      'five': ['Five apps.', 'Five logins.', 'Five inboxes of offers.'],
      'six': ['Six-plus apps.', 'Six-plus logins.', 'Endless notifications.'],
      'plastic': ['A fat wallet.', 'A card left at home.', 'Again.'],
    }[_ans]!;
    const deal = [
      ['No account', 'nothing to sign up for'],
      ['No internet permission', 'it can’t upload'],
      ['No ads, no tracking', 'ever'],
      ['Open source', 'check it yourself'],
    ];
    return _page([
      for (var i = 0; i < lines.length; i++)
        Rise(
          delay: 150 + i * 300,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(lines[i],
                style: ui(34,
                    weight: FontWeight.w800,
                    color: const Color(0xFF5D5A55),
                    height: 1.1,
                    spacing: -1)),
          ),
        ),
      Rise(
        delay: 1100,
        child: Text("Let's make it one.",
            style: ui(34,
                weight: FontWeight.w800, color: _color, height: 1.1, spacing: -1)),
      ),
      const SizedBox(height: 28),
      for (var i = 0; i < deal.length; i++)
        Rise(
          delay: 1500 + i * 80,
          child: Container(
            constraints: const BoxConstraints(minHeight: 50),
            decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFF1F1D24)))),
            child: Row(children: [
              Container(width: 10, height: 10, color: _color),
              const SizedBox(width: 14),
              Expanded(
                  child: Text(deal[i][0], style: ui(18, weight: FontWeight.w600))),
              Text(deal[i][1], style: ui(13, color: Pal.faint)),
            ]),
          ),
        ),
    ], Rise(delay: 1800, child: BigButton(label: 'Sounds good', color: Pal.ink, onPressed: () => _go(3))));
  }

  Widget _colourStep() {
    return _page([
      _h1('Pick your colour.'),
      const SizedBox(height: 10),
      Text(
          'Drag on the wheel or type a hex code. It tints the app and your member card.',
          style: ui(15, color: alpha(Pal.ink, 0.85), height: 1.4)),
      const SizedBox(height: 22),
      ColorWheel(
          value: _color,
          size: 240,
          onChanged: (c) => setState(() => _color = c)),
    ], BigButton(label: 'Use this colour', color: _color, onPressed: () => _go(4)));
  }

  Widget _signStep() {
    return _page([
      _h1('Sign your card.'),
      const SizedBox(height: 10),
      Text('Draw with your finger. It comes out pixelated, like everything here.',
          style: ui(15, color: Pal.muted, height: 1.4)),
      const SizedBox(height: 20),
      TextField(
        controller: _name,
        maxLength: 20,
        textCapitalization: TextCapitalization.words,
        style: ui(17, weight: FontWeight.w700, color: Colors.white),
        decoration: const InputDecoration(
            labelText: 'Name on the card', counterText: ''),
      ),
      const SizedBox(height: 16),
      SignaturePad(cells: _sig, onChanged: (s) => setState(() => _sig = s)),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
            child: Text('Only drawn on this phone.',
                style: ui(13, color: Pal.faint))),
        OutlinedButton(
          onPressed: () => setState(() => _sig = {}),
          style: OutlinedButton.styleFrom(
              foregroundColor: Pal.ink,
              side: const BorderSide(color: Pal.line),
              minimumSize: const Size(44, 44)),
          child: const Text('Clear'),
        ),
      ]),
    ],
        BigButton(
            label: _sig.isEmpty ? 'Skip the signature' : 'Make my card',
            color: Pal.ink,
            onPressed: () => _go(5)));
  }

  Widget _cardStep() {
    return _page([
      Rise(
          child: Text('Welcome to COUNTER',
              style: ui(14, color: alpha(Pal.ink, 0.9)))),
      const SizedBox(height: 10),
      Rise(delay: 100, child: _h1("You're in.", size: 44)),
      const SizedBox(height: 22),
      Rise(
        delay: 350,
        child: MemberCard(
          color: _color,
          name: _name.text,
          signature: _sig,
          since: DateTime.now(),
        ),
      ),
      const SizedBox(height: 22),
      Rise(
        delay: 1000,
        child: Text(
            "This is the only card we'll ever give you. Everything else is yours to add.",
            style: ui(15, height: 1.45)),
      ),
    ],
        Rise(
          delay: 1200,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            BigButton(
                label: 'Add your first card',
                arrow: true,
                height: 72,
                onPressed: () => _finish(addFirst: true)),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => _finish(addFirst: false),
              style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
              child: Text("I'll do it later", style: ui(15)),
            ),
          ]),
        ),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 0));
  }
}
