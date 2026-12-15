import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'platform.dart';
import 'store.dart';
import 'summary.dart';
import 'theme.dart';

/// Reminders are scheduled by Android on this phone. No server, no push.
class Reminders {
  Reminders._();
  static final Reminders i = Reminders._();

  final _n = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  Store? _store;
  Timer? _t;

  Future<void> init(Store store) async {
    _store = store;
    try {
      tzdata.initializeTimeZones();
      await _n.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_counter_tile'),
        ),
        onDidReceiveNotificationResponse: (r) => _open(r.payload),
      );
      final launch = await _n.getNotificationAppLaunchDetails();
      final p = launch?.notificationResponse?.payload;
      if (launch?.didNotificationLaunchApp == true && p != null && p.isNotEmpty) {
        Future<void>.delayed(const Duration(milliseconds: 800), () => _open(p));
      }
      _ready = true;
    } catch (_) {
      _ready = false;
    }
    store.addListener(_changed);
    _changed();
  }

  /// A tap on a notification: the statement, or the card it's about.
  static void _open(String? p) {
    if (p == null || p.isEmpty) return;
    Launch.i.push(p == 'statement' ? 'counter://statement' : 'counter://card/$p');
  }

  /// What's scheduled, soonest first, for the Coming up list in Settings.
  final List<({DateTime when, String title, String body})> upcoming = [];

  /// Whether Android lets COUNTER show notifications at all.
  Future<bool> allowed() async {
    try {
      final a = _n.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await a?.areNotificationsEnabled() ?? true;
    } catch (_) {
      return true;
    }
  }

  /// One right now, so you can see what they look like and that they arrive.
  Future<void> test() async {
    if (!_ready) return;
    try {
      await _n.show(
        id: 901,
        title: 'COUNTER',
        body: 'This is how a reminder looks. Nothing else to do.',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails('counter_reminders', 'Reminders',
              channelDescription: 'Tickets, expiring points, renewals and due dates',
              importance: Importance.high, priority: Priority.high),
        ),
        payload: '',
      );
    } catch (_) {}
  }

  /// Asks Android 13+ for permission to show notifications.
  Future<bool> askPermission() async {
    try {
      final a = _n.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await a?.requestNotificationsPermission() ?? true;
    } catch (_) {
      return false;
    }
  }

  void _changed() {
    _t?.cancel();
    _t = Timer(const Duration(seconds: 3), reschedule);
  }

  /// One reminder for the parking meter; null cancels it.
  Future<void> parkingReminder(DateTime? at, String spot) async {
    if (!_ready) return;
    try {
      await _n.cancel(id: 900);
      if (at == null || at.isBefore(DateTime.now())) return;
      await _n.zonedSchedule(
        id: 900,
        scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails('counter_parking', 'Parking',
              channelDescription: 'Free parking time running out',
              importance: Importance.high,
              priority: Priority.high),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: 'Free parking ends in 15 min',
        body: 'Your car: $spot',
        payload: '',
      );
    } catch (_) {}
  }

  Future<void> reschedule() async {
    final s = _store;
    if (s == null || !_ready) return;
    try {
      final pending = await _n.pendingNotificationRequests();
      for (final p in pending) {
        if (p.id != 900) await _n.cancel(id: p.id);
      }
      upcoming.clear();
      if (!s.flag('reminders')) return;
      final now = DateTime.now();
      final lead = s.number('remindDays').toInt().clamp(1, 30).toInt();
      final hour = s.number('remindHour').toInt().clamp(0, 23).toInt();
      // collected first, then the soonest 60 are scheduled
      final plan = <({DateTime when, String title, String body, String id})>[];
      Future<void> at(DateTime when, String title, String body, String cardId, {bool timed = false}) async {
        // quiet nights: a note due between 22:00 and 08:00 waits for 08:00.
        // Not the ones tied to a set time, like doors opening
        if (!timed && s.flag('quietNights') && (when.hour >= 22 || when.hour < 8)) {
          final morning = DateTime(when.year, when.month, when.day, 8);
          when = when.hour >= 22 ? morning.add(const Duration(days: 1)) : morning;
        }
        if (when.isBefore(now.add(const Duration(minutes: 1)))) return;
        plan.add((when: when, title: title, body: body, id: cardId));
      }
      // date reminders arrive at your chosen hour, [lead] days ahead
      DateTime ahead(DateTime d, [int? days]) => DateTime(d.year, d.month, d.day - (days ?? lead), hour);

      for (final c in s.all) {
        switch (c.type) {
          case 'ticket':
            final w = c.date('when');
            if (w == null) break;
            final doors = w.subtract(Duration(minutes: c.n('doors', 30).toInt()));
            if (s.flag('ticketEve')) {
              await at(DateTime(w.year, w.month, w.day - 1, 19), '${c.name} is tomorrow',
                  '${clockLabel(w)}${c.s('venue').isEmpty ? '' : ' at ${c.s('venue')}'}', c.id);
            }
            await at(doors.subtract(const Duration(minutes: 30)), 'Doors open in 30 min',
                '${c.name}${c.s('seats').isEmpty ? '' : ' · ${c.s('seats')}'}', c.id, timed: true);
            break;
          case 'points':
          case 'gift':
            final e = c.date('expiry');
            if (e == null) break;
            if ((c.type == 'points' ? c.n('points') : c.n('balance')) <= 0) break;
            await at(ahead(e), 'Use it or lose it', '${c.name}: ${summaryOf(c)} expires ${_inDays(lead)}', c.id);
            break;
          case 'member':
            final r = c.date('renews');
            if (r != null) await at(ahead(r), '${c.name} renews soon', 'Renews ${dateLabel(r)}', c.id);
            break;
          case 'id':
            final d = c.date('due');
            if (d != null) {
              await at(ahead(d), 'Due ${_inDays(lead)}',
                  '${c.name}${c.s('dueLabel').isEmpty ? '' : ': ${c.s('dueLabel')}'}', c.id);
            }
            final ie = c.date('idExpiry');
            if (ie != null) {
              // an ID takes a while to renew: a month's notice at least
              await at(ahead(ie, lead < 30 ? 30 : lead), '${c.name} expires soon', 'Time to renew it', c.id);
            }
            break;
        }
      }

      // the 1st of next month: last month's statement is printed
      if (s.flag('notifyStatement')) {
        final first = DateTime(now.year, now.month + 1, 1, hour);
        final last = DateTime(first.year, first.month - 1);
        await at(first, 'Your ${_month(last.month)} statement is printed',
            'Times shown, most used, busiest day. Tap to read it.', 'statement');
      }

      // the 15th: one card you haven't shown in 60 days, the longest asleep
      if (s.flag('notifySleeping')) {
        final cut = now.subtract(const Duration(days: 60)).millisecondsSinceEpoch;
        final asleep = s.activeCards.where((c) => (c.lastUsed ?? c.created) < cut).toList()
          ..sort((a, b) => (a.lastUsed ?? a.created).compareTo(b.lastUsed ?? b.created));
        if (asleep.isNotEmpty) {
          final c = asleep.first;
          final mid = DateTime(now.year, now.month + (now.day >= 15 ? 1 : 0), 15, hour);
          await at(mid, 'Still using ${c.name}?',
              'Not shown in a while. Keep it, or archive it from its menu.', c.id);
        }
      }

      plan.sort((a, b) => a.when.compareTo(b.when));
      var id = 1;
      for (final r in plan.take(60)) {
        upcoming.add((when: r.when, title: plainMoney(r.title), body: plainMoney(r.body)));
        await _schedule(id++, r.when, r.title, r.body, r.id);
      }
    } catch (_) {}
  }

  static String _inDays(int n) => n == 1 ? 'tomorrow' : 'in $n days';
  static String _month(int m) => const [
        'January', 'February', 'March', 'April', 'May', 'June',
        'July', 'August', 'September', 'October', 'November', 'December'
      ][m - 1];

  Future<void> _schedule(int id, DateTime when, String title, String body, String cardId) async {
        // notifications use the phone's font, which can't draw the dirham sign yet
        title = plainMoney(title);
        body = plainMoney(body);
        await _n.zonedSchedule(
          id: id,
          scheduledDate: tz.TZDateTime.from(when.toUtc(), tz.UTC),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'counter_reminders',
              'Reminders',
              channelDescription: 'Tickets, expiring points, renewals and due dates',
              importance: Importance.high,
              priority: Priority.high,
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: title,
          body: body,
          payload: cardId,
        );
  }
}
