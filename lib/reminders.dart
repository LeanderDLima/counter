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
        onDidReceiveNotificationResponse: (r) {
          final id = r.payload;
          if (id != null && id.isNotEmpty) Launch.i.push('counter://card/$id');
        },
      );
      final launch = await _n.getNotificationAppLaunchDetails();
      final p = launch?.notificationResponse?.payload;
      if (launch?.didNotificationLaunchApp == true && p != null && p.isNotEmpty) {
        Future<void>.delayed(const Duration(milliseconds: 800),
            () => Launch.i.push('counter://card/$p'));
      }
      _ready = true;
    } catch (_) {
      _ready = false;
    }
    store.addListener(_changed);
    _changed();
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
      if (!s.flag('reminders')) return;
      final now = DateTime.now();
      var id = 1;
      Future<void> at(DateTime when, String title, String body, String cardId) async {
        // notifications use the phone's font, which can't draw the dirham sign yet
        title = plainMoney(title);
        body = plainMoney(body);
        if (when.isBefore(now.add(const Duration(minutes: 1)))) return;
        if (id > 60) return;
        await _n.zonedSchedule(
          id: id++,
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

      for (final c in s.all) {
        switch (c.type) {
          case 'ticket':
            final w = c.date('when');
            if (w == null) break;
            final doors = w.subtract(Duration(minutes: c.n('doors', 30).toInt()));
            await at(DateTime(w.year, w.month, w.day - 1, 19), '${c.name} is tomorrow',
                '${clockLabel(w)}${c.s('venue').isEmpty ? '' : ' at ${c.s('venue')}'}', c.id);
            await at(doors.subtract(const Duration(minutes: 30)), 'Doors open in 30 min',
                '${c.name}${c.s('seats').isEmpty ? '' : ' · ${c.s('seats')}'}', c.id);
            break;
          case 'points':
          case 'gift':
            final e = c.date('expiry');
            if (e == null) break;
            if ((c.type == 'points' ? c.n('points') : c.n('balance')) <= 0) break;
            await at(DateTime(e.year, e.month, e.day - 7, 10), 'Use it or lose it',
                '${c.name}: ${summaryOf(c)} expires in a week', c.id);
            break;
          case 'member':
            final r = c.date('renews');
            if (r != null) {
              await at(DateTime(r.year, r.month, r.day - 3, 10), '${c.name} renews soon',
                  'Renews ${dateLabel(r)}', c.id);
            }
            break;
          case 'id':
            final d = c.date('due');
            if (d != null) {
              await at(DateTime(d.year, d.month, d.day - 1, 10), 'Due tomorrow',
                  '${c.name}${c.s('dueLabel').isEmpty ? '' : ': ${c.s('dueLabel')}'}', c.id);
            }
            final ie = c.date('idExpiry');
            if (ie != null) {
              await at(DateTime(ie.year, ie.month, ie.day - 30, 10), '${c.name} expires in a month',
                  'Time to renew it', c.id);
            }
            break;
        }
      }
    } catch (_) {}
  }
}
