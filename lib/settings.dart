import 'package:flutter/material.dart';

import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.store});
  final Store store;

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(6, 28, 6, 10),
        child: Text(t.toUpperCase(),
            style: ui(13, weight: FontWeight.w600, color: Pal.muted, spacing: 0.4)),
      );

  Widget _group(List<Widget> children) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
            color: Pal.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Pal.line)),
        child: Material(
            type: MaterialType.transparency,
            child: Column(children: children)),
      );

  Widget _info(IconData icon, String title, String sub) => ListTile(
        leading: Icon(icon, color: Pal.ink),
        title: Text(title, style: ui(16, weight: FontWeight.w600)),
        subtitle: Text(sub, style: ui(13, color: Pal.muted, height: 1.35)),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
          children: [
            Text('Settings',
                style: ui(34,
                    weight: FontWeight.w800, color: Colors.white, spacing: -1)),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF0F1A14),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0x556FF0A8)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Private by design',
                      style: ui(18, weight: FontWeight.w800, color: Colors.white)),
                  const SizedBox(height: 6),
                  Text(
                      'COUNTER has no internet permission, so Android itself stops it from sending anything anywhere. Your cards live only on this phone.',
                      style: ui(14, color: Pal.ink, height: 1.4)),
                  const SizedBox(height: 10),
                  Text('INTERNET PERMISSION: NONE · 0 TRACKERS',
                      style: pixel(10, color: const Color(0xFF6FF0A8))),
                ],
              ),
            ),
            _section('Your colour'),
            _group([
              Padding(
                padding: const EdgeInsets.all(16),
                child: ColorWheel(
                  value: store.accent,
                  size: 150,
                  compact: true,
                  onChanged: store.setAccent,
                ),
              ),
            ]),
            _section('Your member card'),
            MemberCard(
              color: store.accent,
              name: store.memberName,
              signature: store.signature,
              since: store.memberSince == 0
                  ? DateTime.now()
                  : DateTime.fromMillisecondsSinceEpoch(store.memberSince),
            ),
            _section('At the counter'),
            _group([
              _info(Icons.light_mode_outlined, 'Brightness goes to max',
                  'In full screen, so scanners read it first time.'),
              _info(Icons.screen_lock_portrait_outlined, 'Screen stays awake',
                  'Until you leave full screen.'),
              _info(Icons.touch_app_outlined, 'Hold a card for options',
                  'Edit or delete it.'),
            ]),
            _section('Data'),
            _group([
              _info(Icons.inventory_2_outlined, '${store.cards.length} cards',
                  'Stored on this phone only.'),
              ListTile(
                leading: const Icon(Icons.delete_forever_outlined, color: Pal.warn),
                title: Text('Erase everything',
                    style: ui(16, weight: FontWeight.w600, color: Pal.warn)),
                subtitle: Text('Deletes every card and starts setup again.',
                    style: ui(13, color: Pal.muted)),
                onTap: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (d) => AlertDialog(
                      title: Text('Erase everything?',
                          style: ui(20, weight: FontWeight.w800)),
                      content: Text(
                          'Every card is deleted from this phone. There is no backup, so this cannot be undone.',
                          style: ui(15, color: Pal.muted)),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(d, false),
                            child: const Text('Cancel')),
                        TextButton(
                            onPressed: () => Navigator.pop(d, true),
                            child: Text('Erase',
                                style: ui(15, color: Pal.warn))),
                      ],
                    ),
                  );
                  if (ok == true) await store.eraseEverything();
                },
              ),
            ]),
            const SizedBox(height: 28),
            Text('COUNTER 1.0 · open source · GPL-3.0',
                textAlign: TextAlign.center, style: ui(12, color: Pal.faint)),
          ],
        ),
      ),
    );
  }
}
