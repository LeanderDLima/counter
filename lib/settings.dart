import 'dart:ui' show ImageFilter;
import 'perf.dart';
import 'package:flutter/scheduler.dart';
import 'dart:math' as math;
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'autobackup.dart';
import 'backup.dart';
import 'konami.dart';
import 'demo.dart' show kDev;
import 'onboarding.dart' show LogoPainter;
import 'layouts.dart';
import 'member.dart';
import 'stamps.dart' show stampDesigns;
import 'decor.dart' show builtInSticker;
import 'cardbg.dart';
import 'material.dart';
import 'faces.dart';
import 'lock.dart';
import 'platform.dart';
import 'printout.dart';
import 'whatsnew.dart';
import 'reminders.dart';
import 'pixel.dart';
import 'search.dart';
import 'editions.dart';
import 'store.dart';
import 'theme.dart';
import 'types.dart';
import 'widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.store, required this.act, this.power = false});
  final Store store;
  final SearchActions act;
  /// the second level: every setting a normal day doesn't need
  final bool power;

  // more air between sections, and the section name in your accent
  Widget _section(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(6, 34, 6, 12),
        child: Row(children: [
          Container(width: 6, height: 6, color: store.tint),
          const SizedBox(width: 8),
          Text(t, style: pixel(10, color: Pal.muted)),
        ]),
      );

  Widget _group(List<Widget> rows) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
            color: Pal.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Pal.line)),
        child: Material(
          type: MaterialType.transparency,
          child: Column(children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0)
                const Divider(height: 1, thickness: 1, color: Pal.line, indent: 70),
              rows[i],
            ],
          ]),
        ),
      );

  // every settings icon follows your accent (made readable if it's too dark)
  Widget _icon(IconData i, Color c) => Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
            color: alpha(store.tint, 0.14), borderRadius: BorderRadius.circular(12)),
        child: Icon(i, size: 20, color: store.tint),
      );

  /// A time saved as an hour and a minute, shown on the clock format you picked.
  String _time(String hourKey, String minuteKey) =>
      clockLabel(DateTime(2000, 1, 1, store.number(hourKey), store.number(minuteKey)));

  /// A time setting: tap to pick it on the clock.
  Widget _clock(BuildContext context, String hourKey, String minuteKey, IconData icon, Color col, String title,
      String sub) {
    Future<void> pick() async {
      final t = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: store.number(hourKey), minute: store.number(minuteKey)),
        initialEntryMode: TimePickerEntryMode.dial,
        helpText: title.toUpperCase(),
      );
      if (t == null) return;
      haptic(store.flag('haptics'));
      await store.put(minuteKey, t.minute);
      await store.put(hourKey, t.hour);
    }

    return _row(icon, col, title, sub,
        onTap: pick,
        trailing: Text(_time(hourKey, minuteKey), style: pixel(10, color: Pal.ink)));
  }

  Widget _row(IconData icon, Color col, String title, String sub,
      {Widget? trailing, VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Row(children: [
          _icon(icon, col),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ui(16, weight: FontWeight.w700, color: Colors.white)),
                const SizedBox(height: 2),
                Text(sub, style: ui(13, color: Pal.muted, height: 1.3)),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 10), trailing],
        ]),
      ),
    );
  }

  Widget _toggle(String key, IconData icon, Color col, String title, String sub,
      {Future<bool> Function(bool)? guard}) {
    final on = store.flag(key);
    return _row(icon, col, title, sub,
        onTap: () async {
          final next = !on;
          if (guard != null && !await guard(next)) return;
          haptic(store.flag('haptics'));
          store.put(key, next);
        },
        trailing: Switch(
          value: on,
          onChanged: (v) async {
            if (guard != null && !await guard(v)) return;
            haptic(store.flag('haptics'));
            store.put(key, v);
          },
        ));
  }

  /// Every reminder that's scheduled, soonest first, whether Android lets them
  /// through, and a test one.
  Future<void> _comingUp(BuildContext context) async {
    final ok = await Reminders.i.allowed();
    if (!context.mounted) return;
    final list = Reminders.i.upcoming;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Pal.surface,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 20), shrinkWrap: true, children: [
            Text('COMING UP · ${list.length}', style: pixel(10, color: Pal.muted)),
            const SizedBox(height: 6),
            if (!ok)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text('> ANDROID IS BLOCKING COUNTER\'S NOTIFICATIONS.\n> TURN THEM ON IN THE PHONE\'S SETTINGS, APPS > COUNTER.',
                    style: mono(17, color: Pal.warn, height: 1.4)),
              ),
            if (list.isEmpty)
              Text('> NOTHING SCHEDULED.\n> ADD A DATE TO A CARD OR A TICKET AND IT LANDS HERE.',
                  style: mono(17, color: Pal.muted, height: 1.4)),
            for (final r in list)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: 92,
                    child: Text('${dateLabel(r.when).toUpperCase()}\n${clockLabel(r.when)}',
                        style: pixel(8, color: Pal.muted, height: 1.5)),
                  ),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.title, style: ui(15, weight: FontWeight.w700, color: Colors.white)),
                      Text(r.body, style: ui(13, color: Pal.muted)),
                    ]),
                  ),
                ]),
              ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () {
                buzz('tick');
                Reminders.i.test();
              },
              child: const Text('Send a test notification'),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _cycle(String key, IconData icon, Color col, String title, String sub,
      List<Object> values, String Function(Object) label) {
    final cur = store.settings[key] ?? defaultSettings[key]!;
    final i = values.indexWhere((v) => v.toString() == cur.toString());
    void next() {
      haptic(store.flag('haptics'));
      store.put(key, values[(i + 1) % values.length]);
    }

    return _row(icon, col, title, sub,
        onTap: next,
        trailing: GestureDetector(
          onTap: next,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: Container(
              key: ValueKey(cur.toString()),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: Pal.surface2,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Pal.line),
              ),
              child: Text(label(cur), style: pixel(10)),
            ),
          ),
        ));
  }

  @override
  Widget build(BuildContext context) {
    return ShownBuilder(
      listenable: store,
      builder: (context, _) {
        const blue = Color(0xFF5B8DEF);
        const amber = Color(0xFFF2A33A);
        const green = Color(0xFF4FB286);
        const violet = Color(0xFF9B7BEA);
        const teal = Color(0xFF2AF5D0);
        final ttb = store.medianTtb;
        if (power) {
          return Scaffold(
            backgroundColor: Pal.bg,
            appBar: AppBar(title: Text('POWER USER', style: pixel(12))),
            body: ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
                  child: Text('Everything else COUNTER can do. All of it is optional.',
                      style: ui(14, color: Pal.muted)),
                ),
              _section('VIEW'),
              _group([
                VisualsPicker(store: store),
                _cycle('memberEdition', Icons.auto_awesome_motion_outlined, Pal.ink, 'Member card shine',
                    'Balatro-style editions for your own card', cardEditions,
                    (v) => v.toString().toUpperCase()),
                _toggle('suggest', Icons.auto_awesome_outlined, Pal.ink, 'Suggestions',
                    'Suggests the card you usually need around now, at the top'),
                _toggle('tabBlur', Icons.blur_linear_rounded, Pal.ink, 'Blur when switching tabs',
                    'A split-second soft focus as each tab opens'),
                _toggle('glassBlur', Icons.blur_on_rounded, Pal.ink, 'Real glass',
                    'Glass cards in the wallet blur the card behind them. Off in battery saver'),
              ]),
              _section('HOME & TABS'),
              _group([
                _toggle('statusStrip', Icons.schedule_rounded, Pal.ink, 'Status strip',
                    'The little clock and OFFLINE line at the top'),
                _toggle('showTags', Icons.tag_rounded, Pal.ink, 'Card IDs', 'The little codes like C-01 on cards and S-02 on panels'),
                _toggle('swipe', Icons.swipe_rounded, Pal.ink, 'Swipe actions',
                    'Swipe a card right to open, left for more'),
              ]),
              _section('CARDS'),
              _group([
                _toggle('countOnOpen', Icons.exposure_plus_1_rounded, Pal.ink, 'Count when opened',
                    'Opening a card counts a visit. Undo is always there'),
                _toggle('unlockEditions', Icons.lock_open_rounded, Pal.ink, 'Earn editions',
                    'A little game: editions unlock as you show cards. Off: everything is open'),
                _toggle('gloss', Icons.auto_awesome_outlined, Pal.ink, 'Glossy plastic',
                    'A soft shine across every card'),
                _toggle('emboss', Icons.pin_outlined, Pal.ink, 'Raised number',
                    'The card number pressed into the plastic, like a bank card'),
                _toggle('faceLogo', Icons.image_outlined, Pal.ink, 'Logo on the card',
                    'The logo in the corner when you open a card. Off: just your picture'),
                _toggle('confirmDelete', Icons.delete_outline_rounded, Pal.ink, 'Ask before deleting',
                    'Undo works either way'),
                _cycle('archiveHours', Icons.history_rounded, Pal.ink, 'File tickets away',
                    'How long after the start a ticket moves to past', const [2, 6, 12, 24],
                    (v) => '${v}H'),
                _toggle('scrapbook', Icons.photo_album_outlined, Pal.ink, 'Scrapbook',
                    'Past tickets as a grid of stubs'),
              ]),
              _section('AT THE COUNTER'),
              _group([
                _cycle('codeNumber', Icons.pin_outlined, amber, 'Number under the code',
                    'BIG: easy for a cashier to read and type. SMALL: the code gets the room. Tap it for full screen either way',
                    const ['big', 'small'], (v) => v.toString().toUpperCase()),
                _cycle('rotate', Icons.screen_rotation_alt_rounded, amber, 'Rotate barcode',
                    'Turns long barcodes sideways so they are bigger', const ['off', 'on'],
                    (v) => v.toString().toUpperCase()),
                _cycle('quiet', Icons.crop_free_rounded, amber, 'White border',
                    'Space around the barcode. Scanners need it to read',
                    const [8, 16, 24, 32], (v) => '$v PX'),
              ]),
              _section('PRIVACY'),
              _group([
                _cycle('shake', Icons.vibration_rounded, blue, 'Shake to open',
                    'Shake the phone to jump straight to something',
                    const ['off', 'today', 'search', 'ticket', 'top', 'panic'],
                    (v) => const {
                          'off': 'OFF',
                          'today': 'TODAY',
                          'search': 'SEARCH',
                          'ticket': 'NEXT TICKET',
                          'top': 'TOP CARD',
                          'panic': 'PANIC',
                        }[v.toString()] ??
                        v.toString()),
                _cycle('autoLockMin', Icons.lock_clock_outlined, blue, 'Lock again after',
                    'With app lock on: how long you can be away', const [0, 1, 5, 15],
                    (v) => v == 0 ? 'RIGHT AWAY' : '$v MIN'),
              ]),
              _section('DATA'),
              _group([
                _row(Icons.inventory_2_outlined, green, 'Archived cards',
                    store.archived.isEmpty
                        ? 'Cards you archive wait here, out of sight'
                        : '${store.archived.length} put away. Tap to bring one back',
                    trailing: const Icon(Icons.chevron_right_rounded, color: Pal.faint),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => ArchivedPage(store: store)))),
                _toggle('backupNudge', Icons.notifications_none_rounded, green, 'Backup reminder',
                    'One nudge after a month without a backup'),
                _row(Icons.print_outlined, green, 'Printable backup',
                    'A PDF of every barcode and PIN, to print and keep',
                    onTap: () => printBackup(context, store)),
                _row(Icons.copy_all_rounded, green, 'Copy everything as CSV',
                    'Paste it into Notes or a spreadsheet as a backup',
                    onTap: act.copyCsv),
              ]),
              _section('TODAY RECEIPT'),
              _group([
                _toggle('todayDue', Icons.event_outlined, Pal.ink, 'Due and expiring', 'Points, renewals, books due this week'),
                _toggle('todayWeek', Icons.date_range_outlined, Pal.ink, 'This week', 'Gym visits, stamps, points to go'),
                _toggle('todayWallet', Icons.account_balance_wallet_outlined, Pal.ink, 'Wallet totals',
                    'What your points and gift cards are worth'),
                _toggle('todayNeed', Icons.qr_code_2_rounded, Pal.ink, 'You\'ll probably need',
                    'The card you usually use around now, with its barcode'),
                _cycle('paper', Icons.receipt_long_outlined, Pal.ink, 'Paper', 'The colour of the receipt',
                    const ['cream', 'white', 'pink', 'mint'], (v) => v.toString().toUpperCase()),
                _cycle('weekStart', Icons.calendar_view_week_outlined, Pal.ink, 'Week starts on',
                    'For gym streaks and "this week"', const ['mon', 'sun'],
                    (v) => v == 'sun' ? 'SUNDAY' : 'MONDAY'),
              ]),
              _section('SOUND & EASE'),
              _group([
                _cycle('soundSet', Icons.music_note_outlined, violet, 'Sound style', 'How the beeps sound',
                    const ['square', 'soft', 'blip'], (v) => v.toString().toUpperCase()),
                _toggle('contrast', Icons.contrast_rounded, violet, 'High contrast', 'No blur, dither or tilt. Sharper edges'),
              ]),
              _section('TINKERING'),
              _group([
                _toggle('hz120', Icons.speed_rounded, teal, 'Force 120 Hz',
                    'Smoothest, but warmer. Off lets your phone choose'),
                _toggle('motion', Icons.animation_rounded, teal, 'Animations',
                    'Drifting gradients, springs and transitions'),
                _toggle('blur', Icons.blur_on_rounded, teal, 'Blur',
                    'Behind search, and on cards that are not open'),
                _toggle('dither', Icons.grain_rounded, teal, 'Pixel dither',
                    'A fine pixel grid over every gradient'),
                _toggle('commands', Icons.terminal_rounded, teal, 'Commands',
                    'Type / in search to run actions'),
                _toggle('raw', Icons.data_object_rounded, teal, 'Show exact numbers',
                    'Exact values, timestamps and IDs on every card'),
                _toggle('measure', Icons.timer_outlined, teal, 'Speed check',
                    ttb == null
                        ? 'Times app open to barcode. Never leaves the phone'
                        : 'Median ${(ttb / 1000).toStringAsFixed(1)}s. Never leaves the phone'),
                _row(Icons.list_alt_rounded, teal, 'Usage log',
                    'Every time a card was shown, kept on this phone',
                    trailing: const Icon(Icons.chevron_right_rounded, color: Pal.faint),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => UsageLogPage(store: store)))),
              ]),
              _section('WHEN BATTERY SAVER IS ON'),
              _group([
                _toggle('saverDrift', Icons.waves_rounded, teal, 'Rest drifting and blinking',
                    'Moving backgrounds, blinking and colour bloom pause'),
                _toggle('saverAnim', Icons.animation_rounded, teal, 'Turn off all animations',
                    'Transitions and springs too'),
                _toggle('saverBlur', Icons.blur_on_rounded, teal, 'Turn off blur', 'Plain backgrounds instead'),
                _toggle('saverDither', Icons.grain_rounded, teal, 'Turn off pixel dither', 'Smooth gradients'),
                _toggle('saverTilt', Icons.screen_rotation_rounded, teal, 'Stop tilting',
                    'Cards stop following the phone'),
                _toggle('saverGlass', Icons.layers_outlined, teal, 'Turn off real glass',
                    'Glass cards stop blurring what\'s behind them'),
                _toggle('saver120', Icons.speed_rounded, teal, 'Drop Force 120 Hz', 'Lets the phone pick the refresh rate'),
                _toggle('saverOneBit', Icons.contrast_rounded, teal, 'Switch to 1-bit',
                    'The whole app goes black and white until battery saver is off'),
              ]),
              _section('INTRO & UPDATES'),
              _group([
                _toggle('whatsNew', Icons.notifications_active_outlined, store.tint, 'Show after updates',
                    'Pop up What\'s new the first time you open a new version'),
                _row(Icons.replay_rounded, store.tint, 'Replay the intro',
                    'Watch the first-launch intro again. Your cards stay put',
                    trailing: const Icon(Icons.chevron_right_rounded, color: Pal.faint),
                    onTap: store.replayOnboarding),
              ]),
              // last thing on the page, on purpose: nothing to tap past it by accident
              _section('START OVER'),
              _group([
                _row(Icons.restart_alt_rounded, Pal.warn, 'Full reset',
                    'Erases every card, ticket and setting, then starts the intro again', onTap: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (d) => AlertDialog(
                      title: Text('RESET COUNTER?', style: pixel(13)),
                      content: Text(
                          'Every card, ticket, setting and your member card is deleted from this phone, and COUNTER starts from the intro. There is no cloud copy, so make a backup first if you want them back.',
                          style: ui(15, color: Pal.muted)),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(d, false),
                            child: const Text('Cancel')),
                        TextButton(
                            onPressed: () => Navigator.pop(d, true),
                            child: Text('Reset everything', style: ui(15, color: Pal.warn))),
                      ],
                    ),
                  );
                  if (ok != true || !context.mounted) return;
                  // back to the home screen first, so the intro isn't hidden under this page
                  Navigator.of(context).popUntil((r) => r.isFirst);
                  await store.eraseEverything();
                }),
              ]),
              ],
            ),
          );
        }
        return SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
            children: [
              Text('Settings',
                  style: ui(34, weight: FontWeight.w800, color: Colors.white, spacing: -1)),
              const SizedBox(height: 14),
              _section('YOUR MEMBER CARD'),
              // tilts with the phone like every other card; double-tap to flip it
              MemberCardHolder(
                store: store,
                front: MemberCard(
                  p: memberProfileOf(store),
                  held: store.flag('tilt') && store.flag('motion'),
                  animate: store.flag('motion'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('DOUBLE-TAP TO FLIP IT', textAlign: TextAlign.center, style: pixel(8, color: Pal.faint)),
              ),
              const SizedBox(height: 10),
              SoftButton(
                label: 'Edit member card',
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => ProfilePage(store: store))),
              ),

              _section('LOOK'),
              _group([
                LayoutPicker(store: store),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: ColorWheel(
                    value: store.accent,
                    size: 150,
                    compact: true,
                    onChanged: store.setAccent,
                  ),
                ),
                _toggle('bigText', Icons.text_increase_rounded, violet, 'Bigger text', 'Easier to read everywhere'),
                _toggle('ultra', Icons.contrast_rounded, Pal.ink, '1-bit',
                    'The whole app in black and white, no frills. Just your cards and codes'),
              ]),
              _section('AT THE COUNTER'),
              _group([
                _toggle('brightness', Icons.light_mode_outlined, amber, 'Max brightness',
                    'When a card is open full screen'),
                _toggle('awake', Icons.bolt_outlined, amber, 'Keep screen awake',
                    'Until you leave the card'),
                _toggle('blockTapPay', Icons.contactless_outlined, blue, 'Block tap-to-pay',
                    'While a card is shown, so your bank card can\'t pay by accident at the reader. Tap-to-share still works'),
                _toggle('hideNumbers', Icons.visibility_off_outlined, blue, 'Hide numbers',
                    'Hides card numbers on cards and lists. Full screen still shows them for the cashier'),
              ]),
              // where things are and what opens
              _section('EVERYDAY'),
              _group([
                _cycle('startTab', Icons.home_outlined, Pal.ink, 'Opens on',
                    'The tab you land on. Open in search still pops search on top',
                    const ['today', 'cards', 'tickets'], (v) => v.toString().toUpperCase()),
                _toggle('openSearch', Icons.search_rounded, Pal.ink, 'Open in search',
                    'A fresh launch opens straight into search, keyboard up. Switching apps never does'),
                _toggle('tabToday', Icons.wb_sunny_outlined, Pal.ink, 'Today tab', 'The daily receipt'),
                _toggle('tabStats', Icons.bar_chart_rounded, Pal.ink, 'Stats tab', 'Your numbers over time'),
                _cycle('cardOrder', Icons.swap_vert_rounded, Pal.ink, 'Card order',
                    'Automatic: pinned, then most used. Yours: the order you arrange, pins don\'t apply', const ['auto', 'manual'],
                    (v) => v == 'manual' ? 'YOURS' : 'AUTO'),
                _row(Icons.drag_indicator_rounded, Pal.ink, 'Arrange cards', 'Drag your cards into any order',
                    trailing: const Icon(Icons.chevron_right_rounded, color: Pal.faint),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: (_) => ArrangeCardsPage(store: store)))),
              ]),
              // reminders: all scheduled on this phone, a few a month at most,
              // at an hour you choose and never in the night
              _section('NOTIFICATIONS'),
              _group([
                _toggle('reminders', Icons.notifications_none_rounded, blue, 'Reminders',
                    'Tickets, expiring points, renewals, due dates. Scheduled on this phone, nothing sent anywhere',
                    guard: (v) async {
                  if (v) await Reminders.i.askPermission();
                  return true;
                }),
                if (store.flag('reminders')) ...[
                  _cycle('remindDays', Icons.event_outlined, blue, 'How early',
                      'Expiring points and gift cards, renewals and due dates', const [1, 3, 7, 14],
                      (v) => v == 1 ? 'A DAY' : '$v DAYS'),
                  _clock(context, 'remindHour', 'remindMinute', Icons.schedule_rounded, blue, 'At what time',
                      'When date reminders arrive'),
                  _toggle('quietNights', Icons.bedtime_outlined, blue, 'Quiet nights',
                      'Nothing between ${_time('quietFrom', 'quietFromMinute')} and ${_time('quietTo', 'quietToMinute')}; it waits for the morning. Doors-open and your own reminders stay on time'),
                  if (store.flag('quietNights')) ...[
                    _clock(context, 'quietFrom', 'quietFromMinute', Icons.nightlight_outlined, blue, 'Quiet from',
                        'When the quiet hours start'),
                    _clock(context, 'quietTo', 'quietToMinute', Icons.wb_sunny_outlined, blue, 'Quiet until',
                        'When reminders can arrive again'),
                  ],
                  _toggle('ticketEve', Icons.confirmation_number_outlined, blue, 'The evening before',
                      'A note at 19:00 the night before a ticket'),
                  _toggle('notifyStatement', Icons.receipt_long_outlined, blue, 'Statement is printed',
                      'On the 1st: last month as a receipt, one tap to read it'),
                  _toggle('notifySleeping', Icons.hotel_outlined, blue, 'Sleeping cards',
                      'Once a month, a card you haven\'t shown in 60 days: keep it or archive it'),
                  _row(Icons.list_alt_rounded, blue, 'Coming up',
                      Reminders.i.upcoming.isEmpty
                          ? 'Nothing scheduled right now'
                          : 'Next: ${Reminders.i.upcoming.first.title} · ${dateLabel(Reminders.i.upcoming.first.when)}',
                      trailing: const Icon(Icons.chevron_right_rounded, color: Pal.faint),
                      onTap: () => _comingUp(context)),
                ],
              ]),
              // how COUNTER moves, sounds and feels in the hand, and how to calm it down
              _section('FEEL'),
              _group([
                _toggle('tilt', Icons.screen_rotation_rounded, teal, 'Tilt with the phone',
                    'Cards lean and shine as you move your phone'),
                _toggle('haptics', Icons.vibration_rounded, amber, 'Haptic tick',
                    'A tap you feel on every action'),
                _toggle('sounds', Icons.graphic_eq_rounded, violet, 'Retro sounds',
                    'Tiny beeps for taps, stamps and chests'),
                _cycle('volume', Icons.volume_up_outlined, violet, 'Volume', 'Of COUNTER\'s sounds only',
                    const [20, 40, 60, 80, 100], (v) => '$v%'),
                _cycle('saver', Icons.battery_saver_outlined, teal, 'Battery saver',
                    'Auto follows your phone. What it turns off: Power user', const ['auto', 'on', 'off'],
                    (v) => v.toString().toUpperCase()),
              ]),
              _section('REGION'),
              _group([
                _toggle('clock24', Icons.access_time_rounded, violet, '24-hour clock', '18:30 instead of 6:30 PM'),
                _row(Icons.payments_outlined, violet, 'Currency',
                    'For points value, gift balances and prices. Any currency works',
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12), border: Border.all(color: Pal.line)),
                      child: Text(store.opt('currency'), style: pixel(10)),
                    ),
                    onTap: () => pickCurrency(context, store)),
              ]),
              _section('PRIVACY'),
              _group([
                _toggle('lock', Icons.lock_outline_rounded, blue, 'App lock',
                    'Fingerprint, face or phone PIN to open', guard: (v) async {
                  final ok = await authenticate(
                      v ? 'Turn on app lock' : 'Turn off app lock');
                  if (!ok && context.mounted) {
                    say(context, '> STILL LOCKED. THE PHONE DIDN\'T RECOGNISE YOU.');
                  }
                  return ok;
                }),
                _cycle('panic', Icons.visibility_off_rounded, Pal.warn, 'Panic hide',
                    'Instantly shut the vault and lock COUNTER',
                    const ['off', 'triple_any', 'triple_top', 'facedown'],
                    (v) => const {
                          'off': 'OFF',
                          'triple_any': '3 TAPS',
                          'triple_top': '3 TAPS TOP',
                          'facedown': 'FACE DOWN',
                        }[v.toString()] ??
                        v.toString()),
              ]),
              _section('BACKUP'),
              _group([
                _row(Icons.save_alt_rounded, green, 'Export .counter file',
                    'Cards, tickets, settings: you pick. Optional password',
                    onTap: () => runBackup(context, store)),
                _row(
                    Icons.event_repeat_rounded,
                    green,
                    'Automatic backups',
                    store.flag('autoBackup')
                        ? 'Every week into ${store.opt('autoBackupDir').split('/').where((x) => x.isNotEmpty).lastOrNull ?? 'your folder'} · last one ${backupAgo(store)}. Tap to change folder'
                        : 'A .counter file every week, into a folder you pick. The newest five are kept',
                    trailing: Switch(
                      value: store.flag('autoBackup'),
                      onChanged: (v) => v ? setUpAutoBackup(context, store) : store.put('autoBackup', false),
                    ),
                    onTap: () => setUpAutoBackup(context, store)),
                _row(Icons.file_open_outlined, green, 'Import .counter file',
                    'A full export or a single shared card', onTap: () => runRestore(context, store)),
                _row(Icons.add_photo_alternate_outlined, green, 'Bring back lost pictures',
                    'From an older backup. Only fills in what\'s missing',
                    onTap: () => runPictureRescue(context, store)),
                _row(Icons.move_down_rounded, green, 'Import from Catima or a wallet pass',
                    'Catima export (no password) or a .pkpass', onTap: () => runImport(context, store)),
              ]),
              const SizedBox(height: 14),
              _group([
                _row(Icons.auto_awesome_rounded, store.tint, 'What\'s new',
                    'The latest changes in COUNTER',
                    trailing: const Icon(Icons.chevron_right_rounded, color: Pal.faint),
                    onTap: () => showWhatsNew(context, store)),
                // one door to everything else: simple up top, all of it for whoever looks
                _row(Icons.tune_rounded, store.tint, 'Power user',
                    'Every other setting: tabs, Today, region, sound, visuals, data and more',
                    trailing: const Icon(Icons.chevron_right_rounded, color: Pal.faint),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => SettingsPage(store: store, act: act, power: true)))),
              ]),
              const SizedBox(height: 8),
              _section('PRIVATE BY DESIGN'),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F1A14),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: alpha(Pal.good, 0.35)),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    _icon(Icons.shield_outlined, Pal.good),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('Your cards never leave this phone.',
                          style: ui(17, weight: FontWeight.w800, color: Colors.white)),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  for (final (head, line) in const [
                    ('NO INTERNET PERMISSION', 'Android won\'t let COUNTER go online. Every build checks it.'),
                    ('NO ACCOUNT', 'Nothing to sign up for. No email, no phone number.'),
                    ('NO TRACKERS, NO ADS', 'No analytics, no crash reporting, nothing watching.'),
                    ('ON-DEVICE SCANNING', 'Barcodes are read on the phone with open-source ZXing.'),
                    ('YOUR BACKUPS', 'A .counter file only you hold, locked with a password if you like.'),
                    ('OPEN SOURCE', 'GPL-3.0. Anyone can read every line.'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('\u2713 ', style: pixel(10, color: Pal.good)),
                        Expanded(
                          child: Text.rich(TextSpan(children: [
                            TextSpan(text: '$head\n', style: pixel(9, color: Pal.good)),
                            TextSpan(text: line, style: ui(14, color: Pal.muted)),
                          ])),
                        ),
                      ]),
                    ),
                ]),
              ),
              const SizedBox(height: 14),
              MakerCard(tint: store.tint),
              const SizedBox(height: 28),
              Center(
                  child: KonamiPad(
                      store: store,
                      child: PixelArt(avatars[store.avatar % avatars.length],
                          size: 28, ink: Pal.faint))),
              const SizedBox(height: 8),
              Text('COUNTER ${appVersion()} · OPEN SOURCE · GPL-3.0',
                  textAlign: TextAlign.center, style: pixel(9, color: Pal.faint)),
            ],
          ),
        );
      },
    );
  }
}

/// Edit the member card after onboarding.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.store});
  final Store store;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late final _name = TextEditingController(text: widget.store.memberName);
  late final _city = TextEditingController(text: widget.store.city);
  late int _dob = widget.store.dob;
  late int _avatar = widget.store.avatar;
  late String _pattern = widget.store.pattern;
  late Set<int> _sig = Set.of(widget.store.signature);
  late int _sigColor = widget.store.sigColor;
  late String _sigStyle = widget.store.sigStyle;
  int _brush = 1;
  // the card's own looks and member-only details; saved with SAVE
  late Map<String, dynamic> _look = memberLookOf(widget.store);
  late String _edition = widget.store.opt('memberEdition');
  bool _more = false;
  late final _tag = TextEditingController(text: (_look['tag'] ?? '').toString());
  late final _engrave = TextEditingController(text: (_look['engrave'] ?? '').toString());

  void _set(String k, Object? v) => setState(() {
        _look = {..._look};
        if (v == null) {
          _look.remove(k);
        } else {
          _look[k] = v;
        }
      });

  @override
  void dispose() {
    _name.dispose();
    _city.dispose();
    _tag.dispose();
    _engrave.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = widget.store;
    await s.put('memberLook', {..._look, 'tag': _tag.text.trim(), 'engrave': _engrave.text.trim()});
    await s.put('memberEdition', _edition);
    await s.saveProfile(
      accent: s.tint,
      name: _name.text,
      signature: _sig,
      dob: _dob,
      city: _city.text,
      avatar: _avatar,
      pattern: _pattern,
      sigColor: _sigColor,
      sigStyle: _sigStyle,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    return Scaffold(
      appBar: AppBar(
        title: const Text('MEMBER CARD'),
        actions: [
          TextButton(onPressed: _save, child: Text('SAVE', style: pixel(12, color: s.tint))),
        ],
      ),
      // the card stays pinned at the top while the options scroll underneath,
      // so every change shows straight away
      body: Column(children: [
        Container(
          color: Colors.black,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Column(children: [
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.24),
                child: AspectRatio(
                  aspectRatio: 1.586,
                  child: MemberCardHolder(
                    store: s,
                    look: {..._look, 'tag': _tag.text, 'engrave': _engrave.text, 'edition': _edition},
                    onLook: (l) => setState(() => _look = {...l}..remove('edition')),
                    front: MemberCard(
                      held: s.flag('tilt') && s.flag('motion'),
                      p: _profile(s),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              // clear of a thick card's side
              padding: const EdgeInsets.only(top: 18),
              child: Text('DOUBLE-TAP THE CARD TO SEE ITS BACK', textAlign: TextAlign.center, style: pixel(8, color: Pal.faint)),
            ),
          ]),
        ),
        Expanded(
          child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          TextField(
            controller: _name,
            onChanged: (_) => setState(() {}),
            style: ui(18, weight: FontWeight.w700, color: Colors.white),
            decoration: const InputDecoration(labelText: 'NAME'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _city,
            onChanged: (_) => setState(() {}),
            style: ui(17, color: Colors.white),
            decoration: const InputDecoration(labelText: 'CITY (OPTIONAL)'),
          ),
          const SizedBox(height: 12),
          SoftButton(
            label: _dob == 0
                ? 'Add your birthday'
                : 'Birthday: ${dateLabel(DateTime.fromMillisecondsSinceEpoch(_dob))}',
            onPressed: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _dob == 0
                    ? DateTime(2008, 1, 1)
                    : DateTime.fromMillisecondsSinceEpoch(_dob),
                firstDate: DateTime(1920),
                lastDate: DateTime.now(),
              );
              if (d != null) setState(() => _dob = d.millisecondsSinceEpoch);
            },
          ),
          const SizedBox(height: 20),
          Text('AVATAR', style: pixel(10, color: Pal.muted)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < avatars.length; i++)
              Pressable(
                onTap: () => setState(() => _avatar = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  width: 64,
                  height: 64,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _avatar == i ? alpha(s.tint, 0.2) : Pal.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: _avatar == i ? s.tint : Pal.line, width: _avatar == i ? 2 : 1),
                  ),
                  child: PixelArt(avatars[i], size: 40, ink: Pal.ink),
                ),
              ),
          ]),
          const SizedBox(height: 20),
          Text('PATTERN', style: pixel(10, color: Pal.muted)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in cardPatterns)
              Pressable(
                onTap: () => setState(() => _pattern = p),
                child: Container(
                  width: 100,
                  height: 60,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: _pattern == p ? Colors.white : Colors.transparent, width: 2),
                  ),
                  child: LiveGradient(
                    a: s.tint,
                    b: partnerOf(s.tint),
                    pattern: p,
                    animate: false,
                    borderRadius: 12,
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Text(p.toUpperCase(), style: pixel(8, color: onColor(s.tint))),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: Text('SIGNATURE', style: pixel(10, color: Pal.muted))),
            TextButton(onPressed: () => setState(() => _sig = {}), child: const Text('Clear')),
          ]),
          SignaturePad(
            cells: _sig,
            brush: _brush,
            style: _sigStyle,
            ink: _sigColor != 0 ? Color(_sigColor) : const Color(0xFF141218),
            onChanged: (v) => setState(() => _sig = v),
          ),
          const SizedBox(height: 10),
          SignatureControls(
            brush: _brush,
            style: _sigStyle,
            color: _sigColor,
            onBrush: (b) => setState(() => _brush = b),
            onStyle: (v) => setState(() => _sigStyle = v),
            onColor: (c) => setState(() => _sigColor = c),
          ),
          const SizedBox(height: 22),
          Pressable(
            onTap: () => setState(() => _more = !_more),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Pal.panel, borderRadius: BorderRadius.circular(18)),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('MORE LOOKS', style: pixel(11, color: Colors.white)),
                    const SizedBox(height: 4),
                    Text('Colour, finish, texture, shine, edition, seal, stickers, picture, name style, number, stats, milestones and the back',
                        style: ui(13, color: Pal.muted, height: 1.3)),
                  ]),
                ),
                Icon(_more ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: Pal.muted),
              ]),
            ),
          ),
          if (_more) ..._moreLooks(s),
          const SizedBox(height: 24),
          BigButton(label: 'Save', color: s.tint, onPressed: _save),
        ],
          ),
        ),
      ]),
    );
  }

  MemberProfile _profile(Store s) => memberProfileOf(
        s,
        look: {..._look, 'tag': _tag.text, 'edition': _edition},
        name: _name.text,
        signature: _sig,
        dob: _dob,
        city: _city.text,
        avatar: _avatar,
        pattern: _pattern,
        sigColor: _sigColor,
        sigStyle: _sigStyle,
      );

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 10),
        child: Text(t, style: pixel(10, color: Pal.muted)),
      );

  Widget _hint(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(t, style: ui(13, color: Pal.muted, height: 1.3)),
      );

  Widget _chips(List<String> values, String current, ValueChanged<String> pick,
          {Map<String, String> labels = const {}, Widget Function(String v)? sample}) =>
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final v in values)
          ChoiceChip(
            avatar: sample?.call(v),
            showCheckmark: sample == null,
            label: Text(labels[v] ?? (v[0].toUpperCase() + v.substring(1))),
            selected: current == v,
            onSelected: (_) {
              buzz('tick');
              pick(v);
            },
          ),
      ]);

  /// Little card previews in each finish or texture.
  Widget _swatches(Store s, List<String> values, String current, String key, Map<String, String> labels) =>
      Wrap(spacing: 10, runSpacing: 12, children: [
        for (final v in values)
          GestureDetector(
            onTap: () {
              buzz('tick');
              _set(key, v);
            },
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: v == current ? Colors.white : Colors.transparent, width: 2),
                ),
                child: SizedBox(
                  width: 86,
                  height: 86 / 1.586,
                  child: CardSurface(
                    card: memberItem(s, {..._look, key: v}..remove('bg'), _pattern),
                    store: s,
                    radius: 9,
                    decor: false,
                    animate: false,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(labels[v] ?? v.toUpperCase(), style: pixel(8, color: v == current ? Colors.white : Pal.muted)),
            ]),
          ),
      ]);

  List<Widget> _moreLooks(Store s) {
    final colour = _look['color'];
    final stickers = (_look['stickers'] is List) ? (_look['stickers'] as List).whereType<int>().toList() : <int>[];
    final stats = memberStatsOf(_look);
    final bg = (_look['bg'] ?? '').toString();
    final back = (_look['back'] ?? 'engrave').toString();
    return [
      // ---- the same as every card ----
      _label('COLOUR'),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: colour is! int,
        onChanged: (v) => _set('color', v ? null : s.tint.toARGB32()),
        title: Text('Follow my accent colour', style: ui(15, weight: FontWeight.w700)),
      ),
      if (colour is int)
        ColorWheel(
          value: Color(colour),
          size: 150,
          compact: true,
          onChanged: (c) => _set('color', c.toARGB32()),
        ),
      _label('FINISH'),
      _hint('What the card is made of.'),
      _swatches(s, cardFinishes, (_look['finish'] ?? 'gradient').toString(), 'finish', finishLabel),
      _label('SHINE'),
      Slider(
        value: ((_look['shine'] as num?) ?? 1).toDouble().clamp(0.0, 2.0),
        min: 0,
        max: 2,
        divisions: 20,
        onChanged: (v) => _set('shine', v),
      ),
      _label('THICKNESS'),
      _hint('The side of the card, the part you see when it tilts.'),
      _chips(cardThickness, (_look['thick'] ?? 'standard').toString(), (v) => _set('thick', v),
          sample: (v) => EdgeSample(v, color: s.tint)),
      _label('LIGHT'),
      _chips(cardLights, (_look['light'] ?? 'studio').toString(), (v) => _set('light', v), labels: const {
        'studio': 'Studio',
        'classic': 'Classic',
        'window': 'Window',
        'neon': 'Neon',
      }),
      _label('TEXTURE'),
      _swatches(s, cardTextures, (_look['texture'] ?? 'none').toString(), 'texture', textureLabel),
      _label('EDITION'),
      _hint('A shine on top of any finish. ${editionBlurb[_edition] ?? ''}.'),
      _chips(cardEditions, _edition, (v) => setState(() => _edition = v)),
      _label('WAX SEAL'),
      _chips(cardSeals, (_look['seal'] ?? 'none').toString(), (v) => _set('seal', v)),
      _label('STICKERS · UP TO 3'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (var i = 0; i < stampDesigns.length; i++)
          GestureDetector(
            onTap: () {
              buzz('tick');
              final l = [...stickers];
              if (l.contains(i)) {
                l.remove(i);
              } else if (l.length < 3) {
                l.add(i);
              }
              _set('stickers', l);
            },
            child: Opacity(
              opacity: stickers.contains(i) ? 1 : 0.4,
              child: builtInSticker(i, size: 38),
            ),
          ),
      ]),
      _label('YOUR OWN PICTURE'),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () async {
              final got = await pickCardBackground(context);
              if (got != null) _set('bg', got);
            },
            icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
            label: Text(bg.isEmpty ? 'UPLOAD A PICTURE' : 'CHANGE PICTURE'),
          ),
        ),
        if (bg.isNotEmpty) ...[
          const SizedBox(width: 8),
          TextButton(onPressed: () => _set('bg', null), child: const Text('Remove')),
        ],
      ]),
      // ---- only on your member card ----
      _label('YOUR NAME ON THE CARD'),
      _chips(const ['classic', 'emboss', 'signature'], (_look['holder'] ?? 'classic').toString(), (v) => _set('holder', v),
          labels: const {'classic': 'Classic', 'emboss': 'Embossed caps', 'signature': 'Your signature'}),
      _label('CARD NUMBER'),
      _chips(const ['classic', 'tag'], (_look['number'] ?? 'classic').toString(), (v) => _set('number', v),
          labels: const {'classic': 'No. 000 001', 'tag': 'My own tag'}),
      if ((_look['number'] ?? 'classic') == 'tag') ...[
        const SizedBox(height: 10),
        TextField(
          controller: _tag,
          maxLength: 14,
          textCapitalization: TextCapitalization.characters,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'YOUR TAG', hintText: 'e.g. JOHNDOE-01'),
        ),
      ],
      _label('STATS STRIP'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in memberStats.entries)
          FilterChip(
            label: Text(e.value),
            selected: stats.contains(e.key),
            onSelected: (on) {
              buzz('tick');
              final l = [...stats];
              on ? l.add(e.key) : l.remove(e.key);
              // keep them in a steady order
              _set('stats', [for (final k in memberStats.keys) if (l.contains(k)) k]);
            },
          ),
      ]),
      _label('MILESTONES'),
      Text("No tiers, no ranks. Your wallet is yours and offline, so these just mark your own firsts.",
          style: ui(13, color: Pal.muted, height: 1.35)),
      const SizedBox(height: 10),
      for (final m in milestonesOf(s))
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            MilestoneBadge(got: m.got, color: s.tint, size: 18),
            const SizedBox(width: 10),
            Expanded(child: Text(m.title, style: ui(15, weight: FontWeight.w700, color: m.got ? Colors.white : Pal.muted))),
            Text(m.got ? 'DONE' : m.how.toUpperCase(), style: pixel(7, color: m.got ? s.tint : Pal.faint)),
          ]),
        ),
      _label('THE BACK OF THE CARD'),
      _chips(memberBacks.keys.toList(), back, (v) => _set('back', v), labels: memberBacks),
      const SizedBox(height: 8),
      Text(
          const {
            'plain': 'Just the stripe.',
            'engrave': 'Words cut into the back, in the card\'s own colours.',
            'scratch': 'Draw on the back with your finger. It keeps what you draw.',
            'game': 'Tilt the phone to roll the ball into the hole.',
          }[back]!,
          style: ui(13, color: Pal.muted)),
      if (back == 'engrave') ...[
        const SizedBox(height: 10),
        TextField(
          controller: _engrave,
          maxLength: 40,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'ENGRAVING', hintText: 'Leave empty for the default'),
        ),
      ],
    ];
  }
}

class UsageLogPage extends StatelessWidget {
  const UsageLogPage({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final log = store.usage;
    return Scaffold(
      appBar: AppBar(title: const Text('USAGE LOG')),
      body: log.isEmpty
          ? Center(child: Text('NOTHING SHOWN YET', style: pixel(11, color: Pal.muted)))
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
              itemCount: log.length,
              itemBuilder: (context, i) {
                final e = log[i];
                final d = DateTime.fromMillisecondsSinceEpoch(e.value);
                return Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  decoration: const BoxDecoration(
                      border: Border(bottom: BorderSide(color: Pal.line))),
                  child: Row(children: [
                    CardChip.of(e.key, size: 30),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text(e.key.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ui(15, weight: FontWeight.w600))),
                    Text(
                        '${typeOf(e.key.type).tag} · ${dateLabel(d)} ${two(d.hour)}:${two(d.minute)}',
                        style: pixel(8, color: Pal.muted)),
                  ]),
                );
              },
            ),
    );
  }
}


/// Brush size, style and ink colour for the signature.
class SignatureControls extends StatelessWidget {
  const SignatureControls({
    super.key,
    required this.brush,
    required this.style,
    required this.color,
    required this.onBrush,
    required this.onStyle,
    required this.onColor,
    this.retro = false,
    this.accent = Pal.ink,
  });
  final int brush;
  final String style;
  final int color;
  final ValueChanged<int> onBrush;
  final ValueChanged<String> onStyle;
  final ValueChanged<int> onColor;
  final bool retro;
  final Color accent;

  static const inks = <int>[0, 0xFFE5484D, 0xFF2FD27A, 0xFF5B8DEF, 0xFFF2A33A, 0xFFB57BFF, 0xFFECE8DF];

  @override
  Widget build(BuildContext context) {
    TextStyle t(bool on) => retro
        ? mono(22, color: on ? Colors.black : accent)
        : pixel(9, color: on ? Colors.black : Pal.ink);
    Widget chip(String label, bool on, VoidCallback tap) => GestureDetector(
          onTap: tap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: retro ? 4 : 8),
            decoration: BoxDecoration(
              color: on ? (retro ? accent : Pal.ink) : Colors.transparent,
              borderRadius: BorderRadius.circular(retro ? 0 : 12),
              border: Border.all(color: retro ? accent : (on ? Pal.ink : Pal.line)),
            ),
            child: Text(label, style: t(on)),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final b in const [1, 2, 3]) chip('$b PX', brush == b, () => onBrush(b)),
        const SizedBox(width: 6),
        for (final st in const ['pixel', 'dots', 'neon']) chip(st.toUpperCase(), style == st, () => onStyle(st)),
      ]),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final c in inks)
          GestureDetector(
            onTap: () => onColor(c),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: c == 0 ? (retro ? accent : const Color(0xFF141218)) : Color(c),
                borderRadius: BorderRadius.circular(retro ? 0 : 10),
                border: Border.all(
                    color: color == c ? Colors.white : Pal.line, width: color == c ? 3 : 1),
              ),
              child: c == 0
                  ? Center(child: Text('A', style: retro ? mono(18, color: Colors.black) : pixel(9, color: Colors.white)))
                  : null,
            ),
          ),
      ]),
    ]);
  }
}


class ArchivedPage extends StatelessWidget {
  const ArchivedPage({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('ARCHIVED'),
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final l = store.archived;
          if (l.isEmpty) {
            return Center(
                child: Text('> NOTHING ARCHIVED.\n> EVERYTHING\'S STILL IN PLAY.',
                    style: mono(22, color: Pal.muted, height: 1.1)));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: l.length,
            separatorBuilder: (_, i) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final c = l[i];
              return Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                decoration: BoxDecoration(color: Pal.surface, borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  Container(
                      width: 14,
                      height: 34,
                      decoration: BoxDecoration(color: c.main, borderRadius: BorderRadius.circular(5))),
                  const SizedBox(width: 12),
                  Expanded(child: Text(c.name, style: ui(16, color: Colors.white))),
                  TextButton(
                    onPressed: () => store.setArchived(c, false),
                    child: Text('BRING BACK', style: pixel(10, color: store.tint)),
                  ),
                ]),
              );
            },
          );
        },
      ),
    );
  }
}


const _currencies = [
  'AED', dirham, 'SAR', 'QAR', 'KWD', 'BHD', 'OMR', 'EGP', 'JOD',
  'USD', 'EUR', 'GBP', 'CHF', 'CAD', 'AUD', 'NZD', 'SGD',
  'INR', 'PKR', 'LKR', 'BDT', 'NPR', 'PHP', 'IDR', 'MYR',
  'JPY', 'CNY', 'KRW', 'HKD', 'THB', 'TRY', 'ZAR', 'NGN',
  'KES', 'BRL', 'MXN', 'RUB', 'SEK', 'NOK', 'DKK', 'PLN',
];

/// Pick any currency: the common ones as chips, or type your own code or symbol.
Future<void> pickCurrency(BuildContext context, Store store) {
  final custom = TextEditingController();
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Pal.surface,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(16, 18, 16, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Currency', style: ui(22, weight: FontWeight.w800, color: Colors.white)),
        const SizedBox(height: 4),
        Text('Only changes the label. COUNTER never converts money.', style: ui(13, color: Pal.muted)),
        const SizedBox(height: 14),
        Flexible(
          child: SingleChildScrollView(
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in _currencies)
                ChoiceChip(
                  label: Text(c, style: pixel(10)),
                  selected: store.opt('currency') == c,
                  onSelected: (_) {
                    store.put('currency', c);
                    Navigator.pop(ctx);
                  },
                ),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: TextField(
              controller: custom,
              maxLength: 5,
              textCapitalization: TextCapitalization.characters,
              style: ui(16, color: Colors.white),
              decoration: const InputDecoration(
                  counterText: '', labelText: 'OR TYPE YOUR OWN', hintText: 'e.g. €, \$, PTS'),
              onSubmitted: (v) {
                if (v.trim().isEmpty) return;
                store.put('currency', v.trim());
                Navigator.pop(ctx);
              },
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            onPressed: () {
              if (custom.text.trim().isEmpty) return;
              store.put('currency', custom.text.trim());
              Navigator.pop(ctx);
            },
            child: const Text('USE'),
          ),
        ]),
      ]),
    ),
  );
}



const _kBuild = String.fromEnvironment('BUILD');
const _kVersion = String.fromEnvironment('VERSION', defaultValue: '1.0.0');

/// "1.0.81", or "TEST 81" on test builds, or "DEV" when built by hand.
String appVersion() =>
    _kBuild.isEmpty ? (kDev ? 'DEV' : _kVersion) : (kDev ? 'TEST $_kBuild' : _kVersion);

/// The maker's card at the bottom of settings: who built it and where the code lives.
class MakerCard extends StatelessWidget {
  const MakerCard({super.key, required this.tint});
  final Color tint;

  static const _repo = 'https://github.com/LeanderDLima/counter';

  Future<void> _open(BuildContext context, String url) async {
    buzz('tick');
    final ok = await Launch.i.openUrl(url);
    if (!ok && context.mounted) {
      await Clipboard.setData(ClipboardData(text: url));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('LINK COPIED')));
      }
    }
  }

  Widget _link(BuildContext context, String label, String url) => Expanded(
        child: Pressable(
          onTap: () => _open(context, url),
          child: Container(
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Pal.surface2,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Pal.line),
            ),
            child: Text(label, style: pixel(8, color: Colors.white)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    // frosted glass: a pale, grainy pane with a lit top edge
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: alpha(Colors.white, 0.14)),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [alpha(Colors.white, 0.10), alpha(Colors.white, 0.04)],
            ),
          ),
          child: Stack(children: [
            const Positioned.fill(child: TextureLayer('sand')),
            // a faint pixel grid, like the website
            Positioned.fill(child: CustomPaint(painter: _GridPainter(alpha(tint, 0.06)))),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const SizedBox(width: 22, height: 22, child: CustomPaint(painter: LogoPainter(1))),
                  const SizedBox(width: 10),
                  Text('COUNTER', style: pixel(10, color: Colors.white)),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: alpha(tint, 0.15), borderRadius: BorderRadius.circular(6)),
                    child: Text(appVersion(), style: pixel(8, color: tint)),
                  ),
                ]),
                const SizedBox(height: 22),
                Text('MADE BY', style: pixel(8, color: Pal.muted)),
                const SizedBox(height: 4),
                Text('Leander', style: mono(44, color: Colors.white)),
                const SizedBox(height: 2),
                Text('@LeanderDLima · built by one person, in the open', style: ui(13, color: Pal.muted)),
                const SizedBox(height: 18),
                Row(children: [
                  _link(context, 'SOURCE', _repo),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Pressable(
                      onTap: () {
                        buzz('tick');
                        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CreditsPage(tint: tint)));
                      },
                      child: Container(
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Pal.surface2,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Pal.line),
                        ),
                        child: Text('CREDITS', style: pixel(8, color: Colors.white)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _link(context, 'REPORT BUG', '$_repo/issues/new'),
                ]),
                const SizedBox(height: 10),
                Text('LINKS OPEN IN YOUR BROWSER. COUNTER ITSELF NEVER GOES ONLINE.',
                    textAlign: TextAlign.center, style: pixel(7, color: Pal.faint)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// End credits, rolling up the screen like the end of a film. Drag to scroll
/// yourself; it carries on rolling when you let go.
class CreditsPage extends StatefulWidget {
  const CreditsPage({super.key, required this.tint});
  final Color tint;

  @override
  State<CreditsPage> createState() => _CreditsPageState();
}

class _CreditsPageState extends State<CreditsPage> with SingleTickerProviderStateMixin {
  final _scroll = ScrollController();
  late final Ticker _roll = createTicker(_tick);
  bool _held = false;
  Duration _last = Duration.zero;

  static const _sections = <(String, List<String>)>[
    ('MADE BY', ['Leander']),
    ('TESTED BY', ['Aiden', 'Allen', 'Alwin', 'Arhaan', 'Bala', 'Dhrupath', 'Himanish', 'Milan']),
    ('BUILT WITH', ['Flutter and Dart']),
    ('BARCODES', ['ZXing, via flutter_zxing', 'barcode_widget']),
    ('TYPE', ['Inter Tight', 'Silkscreen', 'VT323', 'The dirham sign, drawn for COUNTER']),
    ('ALSO INSIDE', [
      'shared_preferences · image · image_picker',
      'local_auth · file_picker · path_provider',
      'share_plus · open_filex · android_intent_plus',
      'sensors_plus · audioplayers · cryptography',
      'archive · pdf · timezone',
      'flutter_local_notifications',
    ]),
    ('INSPIRED BY', ['Balatro, for the editions', 'Cashew, for the gradients', 'Every receipt ever printed']),
    ('NO SERVERS WERE USED', ['in the making of your wallet']),
  ];

  @override
  void initState() {
    super.initState();
    if (!Perf.calm) _roll.start();
  }

  void _tick(Duration now) {
    final dt = _last == Duration.zero ? 0.016 : (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (_held || !_scroll.hasClients) return;
    final p = _scroll.position;
    if (p.pixels >= p.maxScrollExtent) return;
    _scroll.jumpTo(math.min(p.maxScrollExtent, p.pixels + 38 * dt));
  }

  @override
  void dispose() {
    _roll.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tint = widget.tint;
    final h = MediaQuery.of(context).size.height;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, title: Text('CREDITS', style: pixel(12))),
      body: Listener(
        onPointerDown: (_) => _held = true,
        onPointerUp: (_) => _held = false,
        onPointerCancel: (_) => _held = false,
        child: ShaderMask(
          // fade in at the bottom, out at the top, like a film
          shaderCallback: (r) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
            stops: [0, 0.14, 0.86, 1],
          ).createShader(r),
          blendMode: BlendMode.dstIn,
          child: ListView(
            controller: _scroll,
            padding: EdgeInsets.fromLTRB(24, h * 0.35, 24, h * 0.45),
            children: [
              const Center(child: SizedBox(width: 72, height: 72, child: CustomPaint(painter: LogoPainter(1)))),
              const SizedBox(height: 16),
              Center(child: Text('COUNTER', style: mono(44, color: Colors.white))),
              Center(child: Text(appVersion(), style: pixel(9, color: tint))),
              const SizedBox(height: 60),
              for (final (title, names) in _sections) ...[
                Center(child: Text(title, style: pixel(9, color: tint))),
                const SizedBox(height: 10),
                for (final n in names)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(n, textAlign: TextAlign.center, style: mono(26, color: Colors.white, height: 1.05)),
                  ),
                const SizedBox(height: 44),
              ],
              Center(
                child: OutlinedButton(
                  onPressed: () => showLicensePage(
                    context: context,
                    applicationName: 'COUNTER',
                    applicationVersion: appVersion(),
                  ),
                  child: const Text('EVERY LICENCE, IN FULL'),
                ),
              ),
              const SizedBox(height: 60),
              // the sign-off
              Center(
                child: Text.rich(
                  TextSpan(style: mono(22, color: Pal.muted, height: 1.25), children: [
                    const TextSpan(text: 'I never expected anyone else\nto use this, so thank '),
                    TextSpan(
                        text: 'you.',
                        style: mono(22, color: const Color(0xFFE5484D)).copyWith(fontWeight: FontWeight.w900, shadows: const [
                          // VT323 has no bold, so the word is drawn twice, a pixel apart
                          Shadow(color: Color(0xFFE5484D), offset: Offset(0.9, 0)),
                        ])),
                  ]),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 28),
              Center(child: Text('NO SIGNAL NEEDED.', style: mono(30, color: alpha(Colors.white, 0.8)))),
            ],
          ),
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    const step = 16.0;
    for (var x = step; x < size.width; x += step) {
      for (var y = step; y < size.height; y += step) {
        canvas.drawRect(Rect.fromLTWH(x, y, 2, 2), p);
      }
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.color != color;
}


/// Drag cards into your own order. Saving switches Card order to "Yours".
class ArrangeCardsPage extends StatefulWidget {
  const ArrangeCardsPage({super.key, required this.store});
  final Store store;

  @override
  State<ArrangeCardsPage> createState() => _ArrangeCardsPageState();
}

class _ArrangeCardsPageState extends State<ArrangeCardsPage> {
  late final List<CardItem> _cards =
      widget.store.sortedByUse(widget.store.cards.where((c) => c.type != 'ticket'));

  Future<void> _save() async {
    await widget.store.put('myOrder', _cards.map((c) => c.id).toList());
    await widget.store.put('cardOrder', 'manual');
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Pal.bg,
      appBar: AppBar(
        title: Text('ARRANGE CARDS', style: pixel(12)),
        actions: [
          TextButton(onPressed: _save, child: Text('SAVE', style: pixel(10, color: widget.store.tint))),
        ],
      ),
      body: _cards.isEmpty
          ? Center(child: Text('No cards yet.', style: ui(15, color: Pal.muted)))
          : ReorderableListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              itemCount: _cards.length,
              onReorder: (from, to) => setState(() {
                if (to > from) to -= 1;
                _cards.insert(to, _cards.removeAt(from));
                buzz('tick');
              }),
              itemBuilder: (_, i) {
                final c = _cards[i];
                return Container(
                  key: ValueKey(c.id),
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                  decoration: BoxDecoration(
                    color: Pal.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Pal.line),
                  ),
                  child: Row(children: [
                    CardChip.of(c, size: 34),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(c.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: ui(15, weight: FontWeight.w600)),
                    ),
                    ReorderableDragStartListener(
                      index: i,
                      child: const Padding(
                        padding: EdgeInsets.all(10),
                        child: Icon(Icons.drag_indicator_rounded, color: Pal.faint),
                      ),
                    ),
                  ]),
                );
              },
            ),
    );
  }
}
