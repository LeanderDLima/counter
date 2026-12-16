import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Color, DartPluginRegistrant;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
        onDidReceiveNotificationResponse: (r) async {
          if (r.actionId == 'snooze' || r.actionId == 'done') {
            await _act(r.actionId!, r.payload);
            _changed();
            return;
          }
          _open(r.payload);
        },
        onDidReceiveBackgroundNotificationResponse: counterNotificationAction,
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

  /// A tap on a notification (or its Open card button): the statement, or
  /// the card it's about, on its own page.
  static void _open(String? p) {
    final id = _cardOf(p);
    if (id.isEmpty) return;
    Launch.i.push(id == 'statement' ? 'counter://statement' : 'counter://card/$id');
  }

  /// A reminder's payload: plain card id (older ones), or JSON with the card,
  /// the date it's about, and its words (for Tomorrow).
  static Map<String, dynamic> _payload(String? p) {
    if (p == null || !p.startsWith('{')) return {'c': p ?? ''};
    try {
      return Map<String, dynamic>.from(jsonDecode(p) as Map);
    } catch (_) {
      return {'c': ''};
    }
  }

  static String _cardOf(String? p) => '${_payload(p)['c'] ?? ''}';

  /// What's scheduled, soonest first, for Coming up in Settings and on a card.
  final List<({DateTime when, String title, String body, String card})> upcoming = [];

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
        notificationDetails: NotificationDetails(android: _details(withButtons: false)),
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
      // Done and Tomorrow, pressed on a notification (maybe while COUNTER was
      // closed, so read fresh from disk)
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final done = (prefs.getStringList(_doneKey) ?? const <String>[]).toSet();
      final snoozed = prefs.getStringList(_snoozeKey) ?? const <String>[];
      final lead = s.number('remindDays').toInt().clamp(1, 30).toInt();
      final hour = s.number('remindHour').toInt().clamp(0, 23).toInt();
      final minute = s.number('remindMinute').toInt().clamp(0, 59).toInt();
      // collected first, then the soonest 60 are scheduled
      final plan = <({DateTime when, String title, String body, String id, int about, String kind, bool exact})>[];
      // kind picks the Android channel: 'ticket' pops up, 'date' arrives
      // normally, 'gentle' lands quietly in the shade
      Future<void> at(DateTime when, String title, String body, String cardId,
          {bool timed = false, DateTime? about, String kind = 'date', bool own = false}) async {
        final card = s.byId(cardId);
        // this card's own choice: off, or its own words added to the reminder.
        // Reminders you added yourself keep their own note and aren't switched off
        if (!own) {
          if (card != null && card.data['remind'] == 'off') return;
          final note = card?.s('remindNote') ?? '';
          if (note.isNotEmpty) body = '$body · $note';
        }
        final aboutDay = about == null ? 0 : DateTime(about.year, about.month, about.day).millisecondsSinceEpoch;
        // Done on an earlier reminder for this same date: nothing more about it
        if (aboutDay != 0 && done.contains('$cardId|$aboutDay')) return;
        // quiet nights: a note due in your quiet hours waits for them to end.
        // Not the ones tied to a set time, like doors opening
        // compared in minutes of the day, so 22:30 to 07:15 works too
        final qf = s.number('quietFrom') * 60 + s.number('quietFromMinute');
        final qt = s.number('quietTo') * 60 + s.number('quietToMinute');
        final m = when.hour * 60 + when.minute;
        final spansMidnight = qf > qt;
        final inQuiet = spansMidnight ? (m >= qf || m < qt) : (m >= qf && m < qt);
        if (!timed && s.flag('quietNights') && qf != qt && inQuiet) {
          final morning = DateTime(when.year, when.month, when.day, qt ~/ 60, (qt % 60).toInt());
          when = (spansMidnight && m >= qf) ? morning.add(const Duration(days: 1)) : morning;
        }
        if (when.isBefore(now.add(const Duration(minutes: 1)))) return;
        plan.add((when: when, title: title, body: body, id: cardId, about: aboutDay, kind: kind, exact: timed));
      }

      for (final c in s.all) {
        // a card can have its own lead time; otherwise the one in Settings
        final own = c.data['remind'];
        final cardLead = own is int ? own : lead;
        // date reminders arrive at your chosen hour, that many days ahead
        DateTime ahead(DateTime d, [int? days]) => DateTime(d.year, d.month, d.day - (days ?? cardLead), hour, minute);
        switch (c.type) {
          case 'ticket':
            final w = c.date('when');
            if (w == null) break;
            final doors = w.subtract(Duration(minutes: c.n('doors', 30).toInt()));
            if (s.flag('ticketEve')) {
              await at(DateTime(w.year, w.month, w.day - 1, 19), '${c.name} is tomorrow',
                  '${clockLabel(w)}${c.s('venue').isEmpty ? '' : ' at ${c.s('venue')}'}', c.id, about: w, kind: 'ticket');
            }
            await at(doors.subtract(const Duration(minutes: 30)), 'Doors open in 30 min',
                '${c.name}${c.s('seats').isEmpty ? '' : ' · ${c.s('seats')}'}', c.id, timed: true, about: w, kind: 'ticket');
            break;
          case 'points':
          case 'gift':
            final e = c.date('expiry');
            if (e == null) break;
            if ((c.type == 'points' ? c.n('points') : c.n('balance')) <= 0) break;
            await at(ahead(e), 'Use it or lose it', '${c.name}: ${summaryOf(c)} expires ${_inDays(cardLead)}', c.id, about: e);
            break;
          case 'member':
            final r = c.date('renews');
            if (r != null) await at(ahead(r), '${c.name} renews soon', 'Renews ${dateLabel(r)}', c.id, about: r);
            break;
          case 'id':
            final d = c.date('due');
            if (d != null) {
              await at(ahead(d), 'Due ${_inDays(cardLead)}',
                  '${c.name}${c.s('dueLabel').isEmpty ? '' : ': ${c.s('dueLabel')}'}', c.id, about: d);
            }
            final ie = c.date('idExpiry');
            if (ie != null) {
              // an ID takes a while to renew: a month's notice at least
              await at(ahead(ie, cardLead < 30 ? 30 : cardLead), '${c.name} expires soon', 'Time to renew it', c.id, about: ie);
            }
            break;
        }
      }

      // reminders you added to a card yourself: once, or every week, month or
      // year, at the time you chose (quiet nights don't move them)
      for (final c in s.all) {
        for (final r in customRemindersOf(c)) {
          final when = nextOccurrence(r, now);
          if (when == null) continue;
          final note = '${r['note'] ?? ''}'.trim();
          await at(when, note.isEmpty ? c.name : note, note.isEmpty ? 'Your reminder' : c.name, c.id,
              timed: true, about: when, own: true);
        }
      }

      // the 1st of next month: last month's statement is printed
      if (s.flag('notifyStatement')) {
        final first = DateTime(now.year, now.month + 1, 1, hour, minute);
        final last = DateTime(first.year, first.month - 1);
        await at(first, 'Your ${_month(last.month)} statement is printed',
            'Times shown, most used, busiest day. Tap to read it.', 'statement', kind: 'gentle');
      }

      // the 15th: one card you haven't shown in 60 days, the longest asleep
      if (s.flag('notifySleeping')) {
        final cut = now.subtract(const Duration(days: 60)).millisecondsSinceEpoch;
        final asleep = s.activeCards.where((c) => (c.lastUsed ?? c.created) < cut).toList()
          ..sort((a, b) => (a.lastUsed ?? a.created).compareTo(b.lastUsed ?? b.created));
        if (asleep.isNotEmpty) {
          final c = asleep.first;
          final mid = DateTime(now.year, now.month + (now.day >= 15 ? 1 : 0), 15, hour, minute);
          await at(mid, 'Still using ${c.name}?',
              'Not shown in a while. Keep it, or archive it from its menu.', c.id, kind: 'gentle');
        }
      }

      // Tomorrow, pressed on a notification: it comes back a day later
      for (final e in snoozed) {
        final m = _payload(e);
        final w = DateTime.fromMillisecondsSinceEpoch((m['w'] as num?)?.toInt() ?? 0);
        if (w.isAfter(now)) {
          plan.add((when: w, title: '${m['ti'] ?? ''}', body: '${m['b'] ?? ''}', id: '${m['c'] ?? ''}',
              about: (m['a'] as num?)?.toInt() ?? 0, kind: '${m['k'] ?? 'date'}', exact: false));
        }
      }

      plan.sort((a, b) => a.when.compareTo(b.when));
      final soon = plan.take(60).toList();
      var id = 1;
      for (final r in soon) {
        upcoming.add((when: r.when, title: plainMoney(r.title), body: plainMoney(r.body), card: r.id));
        await _schedule(id++, r.when, r.title, r.body, r.id, r.about,
            kind: r.kind, exact: r.exact, color: s.byId(r.id)?.main);
      }
      // two or more at the same minute: one 'N reminders' heading that opens
      // into them, instead of a stack of separate banners
      final byMinute = <int, int>{};
      for (final r in soon) {
        final k = r.when.millisecondsSinceEpoch ~/ 60000;
        byMinute[k] = (byMinute[k] ?? 0) + 1;
      }
      var g = 700;
      for (final e in byMinute.entries) {
        if (e.value < 2 || g > 760) continue;
        try {
          await _n.zonedSchedule(
            id: g++,
            scheduledDate: tz.TZDateTime.from(DateTime.fromMillisecondsSinceEpoch(e.key * 60000).toUtc(), tz.UTC),
            notificationDetails: NotificationDetails(
                android: _details(kind: 'date', withButtons: false, summary: true)),
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            title: 'COUNTER',
            body: '${e.value} reminders',
            payload: '',
          );
        } catch (_) {}
      }
    } catch (_) {}
  }

  static String _inDays(int n) => n == 1 ? 'tomorrow' : 'in $n days';
  static String _month(int m) => const [
        'January', 'February', 'March', 'April', 'May', 'June',
        'July', 'August', 'September', 'October', 'November', 'December'
      ][m - 1];

  Future<void> _schedule(int id, DateTime when, String title, String body, String cardId, int about,
      {String kind = 'date', bool exact = false, Color? color}) async {
    // notifications use the phone's font, which can't draw the dirham sign yet
    title = plainMoney(title);
    body = plainMoney(body);
    Future<void> go(AndroidScheduleMode mode) => _n.zonedSchedule(
          id: id,
          scheduledDate: tz.TZDateTime.from(when.toUtc(), tz.UTC),
          notificationDetails: NotificationDetails(
              android: _details(kind: kind, withButtons: cardId != 'statement', color: color)),
          androidScheduleMode: mode,
          title: title,
          body: body,
          payload: jsonEncode({'c': cardId, 'a': about, 'ti': title, 'b': body, 'k': kind}),
        );
    try {
      // doors opening is on the minute; everything else may drift a little
      await go(exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle);
    } catch (_) {
      // no permission for exact alarms: still remind, a little less precisely
      try {
        await go(AndroidScheduleMode.inexactAllowWhileIdle);
      } catch (_) {}
    }
  }

  /// Asks once (Android 12+) to let doors-open reminders arrive on the minute.
  Future<void> askExact(Store store) async {
    if (store.flag('askedExact')) return;
    await store.put('askedExact', true);
    try {
      final a = _n.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (await a?.canScheduleExactNotifications() ?? true) return;
      await a?.requestExactAlarmsPermission();
    } catch (_) {}
  }

  /// Three channels, so each can be tuned in Android's own settings too:
  /// tickets pop up, dates arrive normally, gentle ones land quietly.
  static AndroidNotificationDetails _details(
          {String kind = 'date', bool withButtons = true, Color? color, bool summary = false}) =>
      AndroidNotificationDetails(
        kind == 'ticket' ? 'counter_tickets' : (kind == 'gentle' ? 'counter_gentle' : 'counter_dates'),
        kind == 'ticket' ? 'Tickets' : (kind == 'gentle' ? 'Gentle' : 'Dates'),
        channelDescription: kind == 'ticket'
            ? 'The night before and doors opening'
            : (kind == 'gentle'
                ? 'Your monthly statement and sleeping cards, quietly'
                : 'Expiring points, renewals and due dates'),
        importance: kind == 'ticket' ? Importance.high : (kind == 'gentle' ? Importance.low : Importance.defaultImportance),
        priority: kind == 'ticket' ? Priority.high : (kind == 'gentle' ? Priority.low : Priority.defaultPriority),
        // the card's own colour on the icon, so you know which card at a glance
        color: color,
        groupKey: 'counter.reminders',
        setAsGroupSummary: summary,
        actions: withButtons
            ? const [
                AndroidNotificationAction('open', 'Open card', showsUserInterface: true),
                AndroidNotificationAction('snooze', 'Tomorrow'),
                AndroidNotificationAction('done', 'Done'),
              ]
            : null,
      );
}

/// Reminders you added to a card yourself: {id, at (ms), repeat, note}.
List<Map<String, dynamic>> customRemindersOf(CardItem c) {
  final v = c.data['reminders'];
  if (v is! List) return [];
  return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
}

/// The next time a reminder you added goes off, from [now]; null when a
/// one-off has already passed.
///
/// Every occurrence is worked out from the first one by calendar date, never
/// by adding hours: a weekly 9:00 stays 9:00 across daylight saving, a
/// monthly reminder on the 31st lands on the last day of shorter months and
/// comes back to the 31st, and 29 February falls on the 28th in other years.
DateTime? nextOccurrence(Map<String, dynamic> r, DateTime now) {
  final first = DateTime.fromMillisecondsSinceEpoch((r['at'] as num?)?.toInt() ?? 0);
  final rep = '${r['repeat'] ?? 'once'}';
  int lastDay(int y, int m) => DateTime(y, m + 1, 0).day;
  DateTime nth(int n) {
    switch (rep) {
      case 'week':
        return DateTime(first.year, first.month, first.day + 7 * n, first.hour, first.minute);
      case 'month':
        final m0 = DateTime(first.year, first.month + n);
        final d = first.day.clamp(1, lastDay(m0.year, m0.month)).toInt();
        return DateTime(m0.year, m0.month, d, first.hour, first.minute);
      case 'year':
        final y = first.year + n;
        final d = first.day.clamp(1, lastDay(y, first.month)).toInt();
        return DateTime(y, first.month, d, first.hour, first.minute);
      default:
        return first;
    }
  }

  if (!first.isBefore(now)) return first;
  if (rep != 'week' && rep != 'month' && rep != 'year') return null;
  // jump close to now, then step forward to the first one still ahead
  var n = switch (rep) {
    'week' => now.difference(first).inDays ~/ 7,
    'month' => (now.year - first.year) * 12 + now.month - first.month,
    _ => now.year - first.year,
  };
  if (n < 0) n = 0;
  for (var i = 0; i < 3; i++) {
    final t = nth(n + i);
    if (!t.isBefore(now)) return t;
  }
  return nth(n + 3);
}

const _doneKey = 'remindDone';
const _snoozeKey = 'remindSnooze';

/// Tomorrow or Done, pressed on a reminder. Works with COUNTER closed: it's
/// written straight to the phone, and Tomorrow schedules the reminder again
/// for this time tomorrow.
Future<void> _act(String action, String? payload) async {
  final m = Reminders._payload(payload);
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final now = DateTime.now();
  if (action == 'done') {
    final l = prefs.getStringList(_doneKey) ?? <String>[];
    l.add('${m['c']}|${m['a'] ?? 0}');
    // keep the list short: only the last 200 marked done
    await prefs.setStringList(_doneKey, l.length > 200 ? l.sublist(l.length - 200) : l);
    return;
  }
  final when = now.add(const Duration(days: 1));
  final entry = jsonEncode({...m, 'w': when.millisecondsSinceEpoch});
  final l = (prefs.getStringList(_snoozeKey) ?? <String>[])
    ..removeWhere((e) => (Reminders._payload(e)['w'] as num? ?? 0) < now.millisecondsSinceEpoch)
    ..add(entry);
  await prefs.setStringList(_snoozeKey, l);
  try {
    tzdata.initializeTimeZones();
    final n = FlutterLocalNotificationsPlugin();
    await n.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_counter_tile'),
      ),
    );
    await n.zonedSchedule(
      id: 800 + (when.millisecondsSinceEpoch ~/ 1000) % 99,
      scheduledDate: tz.TZDateTime.from(when.toUtc(), tz.UTC),
      notificationDetails: NotificationDetails(android: Reminders._details()),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: '${m['ti'] ?? 'COUNTER'}',
      body: '${m['b'] ?? ''}',
      payload: jsonEncode({'c': m['c'], 'a': m['a'], 'ti': m['ti'], 'b': m['b']}),
    );
  } catch (_) {}
}

/// Called by Android for a button pressed while COUNTER isn't open.
@pragma('vm:entry-point')
void counterNotificationAction(NotificationResponse r) {
  DartPluginRegistrant.ensureInitialized();
  final a = r.actionId;
  if (a == 'snooze' || a == 'done') _act(a!, r.payload);
}
