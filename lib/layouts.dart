import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'store.dart';
import 'theme.dart';
import 'platform.dart';

/// The four home layouts, in plain words, each with a tiny preview drawn
/// from your own cards so you can see what you'd get before you pick.
const homeLayouts = <(String, String, String)>[
  ('data', 'Detailed list', 'Points, stamps and dates on every row'),
  ('minimal', 'Clean list', 'Just names, grouped by type'),
  ('grid', 'Tiles', 'Two columns of mini cards'),
  ('stack', 'Wallet', 'Cards stacked like a real wallet'),
];

class LayoutPicker extends StatelessWidget {
  const LayoutPicker({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final cur = store.opt('layout');
    final cols = [
      for (final c in store.cards.take(5)) c.main,
      const Color(0xFFE5484D), const Color(0xFF00704A), const Color(0xFFE8B64C),
      const Color(0xFF7AA2F7), const Color(0xFFC38FFF),
    ].take(5).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('HOME LAYOUT', style: pixel(10, color: Pal.muted)),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.78,
          children: [
            for (final (id, name, line) in homeLayouts)
              GestureDetector(
                onTap: () {
                  buzz('tick');
                  store.put('layout', id);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Pal.panel,
                    borderRadius: BorderRadius.circular(Round.box),
                    border: Border.all(
                        color: cur == id ? store.tint : Pal.surface2, width: cur == id ? 2 : 1),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                            color: Colors.black, borderRadius: BorderRadius.circular(Round.tile)),
                        child: id == 'data' || id == 'minimal'
                            ? ClipRect(
                                child: SingleChildScrollView(
                                    physics: const NeverScrollableScrollPhysics(), child: _preview(id, cols)))
                            : _preview(id, cols),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                          child: Text(name,
                              style: ui(15, weight: FontWeight.w700, color: Colors.white))),
                      if (cur == id) Icon(Icons.check_circle, size: 18, color: store.tint),
                    ]),
                    const SizedBox(height: 2),
                    Text(line, maxLines: 2, style: ui(12, color: Pal.muted, height: 1.25)),
                  ]),
                ),
              ),
          ],
        ),
      ]),
    );
  }

  Widget _bar(double w, Color c, {double h = 3}) => Container(
      width: w, height: h, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)));

  Widget _preview(String id, List<Color> cols) {
    const dim = Color(0xFF3A3742);
    switch (id) {
      case 'data':
        return Column(children: [
          for (var i = 0; i < 4; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(color: cols[i], borderRadius: BorderRadius.circular(4))),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _bar(38, Pal.ink),
                    const SizedBox(height: 3),
                    _bar(24, dim),
                  ]),
                ),
                _bar(12, cols[i]),
              ]),
            ),
        ]);
      case 'minimal':
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _bar(18, dim, h: 2),
          const SizedBox(height: 5),
          for (var i = 0; i < 2; i++)
            Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [_bar(4, cols[i], h: 10), const SizedBox(width: 6), _bar(40, Pal.ink)])),
          _bar(18, dim, h: 2),
          const SizedBox(height: 5),
          for (var i = 2; i < 4; i++)
            Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [_bar(4, cols[i], h: 10), const SizedBox(width: 6), _bar(32, Pal.ink)])),
        ]);
      case 'grid':
        return GridView.count(
          crossAxisCount: 2,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 5,
          crossAxisSpacing: 5,
          childAspectRatio: 1.5,
          children: [
            for (var i = 0; i < 4; i++)
              Container(
                padding: const EdgeInsets.all(4),
                alignment: Alignment.bottomLeft,
                decoration: BoxDecoration(color: cols[i], borderRadius: BorderRadius.circular(5)),
                child: _bar(16, Colors.white70, h: 2),
              ),
          ],
        );
      default: // stack
        return LayoutBuilder(builder: (context, box) {
          return Stack(children: [
            for (var i = 0; i < 4; i++)
              Positioned(
                left: 0,
                right: 0,
                top: i * (box.maxHeight - 44) / 3,
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.all(5),
                  alignment: Alignment.topLeft,
                  decoration: BoxDecoration(
                    color: cols[i],
                    borderRadius: BorderRadius.circular(7),
                    boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 6, offset: Offset(0, -2))],
                  ),
                  child: _bar(22, Colors.white70, h: 2),
                ),
              ),
          ]);
        });
    }
  }
}

/// One setting for how fancy COUNTER looks. It sets the six detailed
/// switches (still in Power user) in one go.
const visualPresets = <String, Map<String, Object>>{
  'calm': {'saver': 'on', 'hz120': false, 'motion': false, 'blur': false, 'dither': false, 'tilt': false},
  'balanced': {'saver': 'auto', 'hz120': false, 'motion': true, 'blur': true, 'dither': false, 'tilt': true},
  'full': {'saver': 'off', 'hz120': true, 'motion': true, 'blur': true, 'dither': true, 'tilt': true},
};

String visualPresetOf(Store s) {
  for (final e in visualPresets.entries) {
    if (e.value.entries.every((kv) => (s.settings[kv.key] ?? defaultSettings[kv.key]).toString() == kv.value.toString())) {
      return e.key;
    }
  }
  return 'custom';
}

class VisualsPicker extends StatelessWidget {
  const VisualsPicker({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final cur = visualPresetOf(store);
    const lines = {
      'calm': 'Still and simple. Coolest phone, longest battery',
      'balanced': 'Animations and tilt, follows your battery saver',
      'full': 'Everything on: 120 Hz, dither, all the shine',
      'custom': 'You\'ve tuned the switches in Power user',
    };
    Widget seg(String id, String label) => Expanded(
          child: GestureDetector(
            onTap: () async {
              buzz('tick');
              for (final kv in visualPresets[id]!.entries) {
                await store.put(kv.key, kv.value);
              }
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: cur == id ? store.tint : Colors.transparent,
                borderRadius: BorderRadius.circular(Round.tile),
              ),
              alignment: Alignment.center,
              child: Text(label,
                  style: pixel(10, color: cur == id ? Colors.black : Pal.muted)),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('VISUALS', style: pixel(10, color: Pal.muted)),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: Pal.panel, borderRadius: BorderRadius.circular(Round.box)),
          child: Row(children: [seg('calm', 'CALM'), seg('balanced', 'BALANCED'), seg('full', 'FULL')]),
        ),
        const SizedBox(height: 8),
        Text(lines[cur]!, style: ui(13, color: Pal.muted)),
      ]),
    );
  }
}
