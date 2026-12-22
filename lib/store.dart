import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'files.dart';
import 'perf.dart';
import 'theme.dart';
import 'vault.dart';
import 'sounds.dart';

/// One card. `data` holds the fields of its type:
///  points: points, rate (points per AED), expiry (ms), goal
///  stamps: stamps, total, reward, redeemed
///  member: plan, renews (ms)
///  gift:   balance, start, pin, expiry (ms), spends [{a, t}]
///  id:     due (ms), dueLabel
///  ticket: when (ms), venue, seats
class CardItem {
  CardItem({
    required this.id,
    required this.type,
    required this.name,
    required this.code,
    required this.format,
    required this.color,
    this.color2,
    this.note = '',
    Map<String, dynamic>? data,
    List<int>? log,
    this.uses = 0,
    required this.created,
  })  : data = data ?? <String, dynamic>{},
        log = log ?? <int>[];

  final String id;
  String type;
  String name;
  String code;
  String format;
  int color;
  int? color2;
  String note;
  Map<String, dynamic> data;

  /// Every time the card was shown (ms since epoch), newest last. Capped.
  List<int> log;
  int uses;
  final int created;

  Color get main => Color(color);
  Color get second {
    if (color2 != null) return Color(color2!);
    final h = HSLColor.fromColor(Color(color));
    return h
        .withHue((h.hue + 38) % 360)
        .withLightness((h.lightness + 0.08).clamp(0.0, 0.8))
        .toColor();
  }

  int? get lastUsed => log.isEmpty ? null : log.last;

  // typed getters
  num n(String k, [num d = 0]) {
    final v = data[k];
    if (v is num) return v;
    if (v is String) return num.tryParse(v) ?? d;
    return d;
  }

  String s(String k, [String d = '']) {
    final v = data[k];
    return v == null ? d : v.toString();
  }

  DateTime? date(String k) {
    final v = data[k];
    if (v is int && v > 0) return DateTime.fromMillisecondsSinceEpoch(v);
    return null;
  }

  /// How long after the start a ticket is filed away (a setting).
  static int archiveHours = 6;

  /// Tickets more than [archiveHours] past their start are filed away.
  bool get isPast {
    if (type != 'ticket') return false;
    final w = date('when');
    if (w == null) return false;
    return DateTime.now().isAfter(w.add(Duration(hours: archiveHours)));
  }

  int visitsThisMonth() {
    final now = DateTime.now();
    return log.where((t) {
      final d = DateTime.fromMillisecondsSinceEpoch(t);
      return d.year == now.year && d.month == now.month;
    }).length;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'name': name,
        'code': code,
        'format': format,
        'color': color,
        'color2': color2,
        'note': note,
        'data': data,
        'log': log,
        'uses': uses,
        'created': created,
      };

  static CardItem fromJson(Map<String, dynamic> j) {
    final rawLog = j['log'];
    final log = rawLog is List
        ? rawLog.whereType<num>().map((e) => e.toInt()).toList()
        : <int>[];
    if (log.isEmpty && j['lastUsed'] is int) log.add(j['lastUsed'] as int);
    final rawData = j['data'];
    return CardItem(
      id: j['id'] as String,
      type: (j['type'] ?? 'id') as String,
      name: (j['name'] ?? '') as String,
      code: (j['code'] ?? '') as String,
      format: (j['format'] ?? 'code128') as String,
      color: (j['color'] ?? 0xFFE5484D) as int,
      color2: j['color2'] as int?,
      note: (j['note'] ?? '') as String,
      data: rawData is Map ? Map<String, dynamic>.from(rawData) : null,
      log: log,
      uses: (j['uses'] ?? log.length) as int,
      created: (j['created'] ?? 0) as int,
    );
  }

  CardItem copy() => CardItem.fromJson(
      jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>);
}

/// Settings with their defaults.
const defaultSettings = <String, Object>{
  'layout': 'stack', // data | minimal | grid | stack (wallet is the default)
  'openSearch': false, // optional: open the app straight into search (fresh launch only)
  'seenWhatsNew': 0, // last What's new sheet shown
  'hintCard': '', // the first card you added: its page gets two quiet hints
  'hintCodeDone': false, // you've tapped a code for full screen
  'hintFlipDone': false, // you've flipped a card
  'hintVisits': 0, // times that first card has been opened with hints showing
  'whatsNew': true, // show What's new after an update
  'countOnOpen': true, // opening a card counts a visit (with undo)
  'unlockEditions': false, // on: editions open as you show cards. Off (default): all open
  'editionsOpenOnce': false, // one-time: everything unlocked for existing installs
  'konami': false, // the secret seal
  'widgetCard': '', // the card on the home screen widget ('' = automatic)
  'codeNumber': 'big', // the number under a barcode: big | small
  'autoBackup': false, // weekly .counter file into a folder you picked
  'autoBackupDir': '',
  'autoBackupAt': 0, // last automatic backup (ms)
  'lastBackupAt': 0, // last backup of any kind (ms)
  'backupNudge': true, // remind after 30 days without a backup
  'backupNudgedAt': 0,
  'tabToday': true, // show the Today tab
  'tabStats': true, // show the Stats tab
  'todayDue': true, // Today receipt: due and expiring
  'todayWeek': true, // Today receipt: this week
  'todayWallet': true, // Today receipt: wallet totals
  'todayNeed': true, // Today receipt: the card you'll probably need
  'paper': 'cream', // receipt paper: cream | white | pink | mint
  'gloss': true, // glossy plastic shine on cards
  'emboss': true, // raised card number on cards
  'faceLogo': true, // the logo in the top corner of the card page
  'weekStart': 'mon', // mon | sun
  'searchFirstOnce': false, // one-time switch of existing installs to open in search
  'searchOffOnce': false, // 1.0.1: search on launch becomes opt-in, turned off once for everyone
  'walletOnce': false, // 2.0: everyone starts in the Wallet layout once; they can switch after
  'brightness': false, // max brightness on a card page: opt-in
  'blockTapPay': false, // NFC reader mode on card pages, so a bank card can't fire: opt-in
  'awake': true,
  'haptics': true,
  'rotate': 'off', // off | on
  'quiet': 16, // px of white around the barcode
  'hideNumbers': false,
  'lock': false,
  'commands': true,
  'raw': false,
  'measure': true,
  'dither': true,
  'motion': true,
  'blur': true,
  'tabBlur': true,
  'glassBlur': false, // glass cards in the wallet stack blur the card behind them (costly, opt-in)
  'blurOffOnce': false, // 2.3: Real glass starts off for everyone once
  'memberLook': <String, dynamic>{}, // your member card's own looks (see member.dart)
  'memberGameBest': 0, // best score in the tilt game on the back of your member card
  'cardOrder': 'auto', // auto: pinned, most used, newest | manual: your own order
  'myOrder': <String>[], // card ids in the order you arranged them // a quick soft focus as a tab opens
  'sounds': false, // quiet unless you turn it on
  'tilt': true,
  'memberEdition': 'foil',
  'panic': 'off', // off | triple_any | triple_top | facedown
  'shake': 'off', // off | today | search | ticket | top | panic
  'saver': 'auto', // battery saver: auto (follows the phone) | on | off
  // what battery saver turns off (Power user). The defaults are how battery
  // saver always behaved
  'saverDrift': true, // drifting backgrounds, blinking, colour bloom
  'saverAnim': false, // every animation and transition
  'saverBlur': true,
  'saverDither': true,
  'saverTilt': true,
  'saverGlass': true, // real glass
  'saver120': false, // drop Force 120 Hz
  'saverOneBit': false, // switch the whole app to 1-bit
  'hz120': false, // force the fastest refresh rate (warmer phone)
  'ultra': false, // ultra minimal: black and white, retro, just the essentials
  // power user
  'startTab': 'today', // today | cards | tickets | search
  'clock24': true,
  'currency': 'AED',
  'archiveHours': 6, // tickets file themselves away this long after the start
  'showTags': true, // C-01 style ids on cards
  'statusStrip': true, // the clock / offline strip on top
  'confirmDelete': false, // ask before deleting (undo is always there)
  'swipe': true, // swipe a row right to open, left for actions
  'autoLockMin': 0, // lock again after this many minutes away (0 = right away)
  'suggest': true, // suggest a card at the top based on habit
  'reminders': false, // local notifications, scheduled on the phone
  'remindDays': 7, // how many days ahead expiries, renewals and due dates warn you
  'remindHour': 10, // the hour date reminders arrive
  'quietNights': true, // nothing in the quiet hours; it waits for the morning
  'quietFrom': 22, // quiet hours start
  'quietTo': 8, // and end
  'remindMinute': 0, // minutes for the times above, picked on the clock
  'quietFromMinute': 0,
  'quietToMinute': 0,
  'ticketEve': true, // the evening-before note for a ticket
  'notifyStatement': false, // a note on the 1st when last month's statement is printed
  'notifySleeping': false, // once a month: a card you haven't shown in 60 days
  'askedExact': false, // asked once to let doors-open reminders be exact
  'soundSet': 'square', // square | soft | blip
  'volume': 60,
  'bigText': false,
  'contrast': false, // high contrast: no blur, dither or tilt
  'lang': 'en', // en | ar
  'scrapbook': false, // past tickets as a scrapbook grid
};

/// Everything the app knows lives here, on the phone. There is no network
/// code anywhere in this app, and Android doesn't give it the permission.
class Store extends ChangeNotifier {
  Store._(this._p);

  final SharedPreferences _p;
  /// Every card, including ones hidden in the vault.
  List<CardItem> all = [];

  /// Cards you can see right now. Vault cards only show while it's open.
  List<CardItem> get cards => all
      .where((c) => c.data['archived'] != true && (vaultOpen || c.data['vault'] != true))
      .toList();

  /// Cards you've put away: kept, just out of sight.
  List<CardItem> get archived => all.where((c) => c.data['archived'] == true).toList();

  Future<void> setArchived(CardItem c, bool on) => update(c, (x) {
        if (on) {
          x.data['archived'] = true;
        } else {
          x.data.remove('archived');
        }
      });

  /// The vault opens with fingerprint/face/PIN and closes when you leave.
  bool vaultOpen = false;
  bool get hasVault => all.any((c) => c.data['vault'] == true);
  void setVault(bool open) {
    vaultOpen = open;
    notifyListeners();
  }

  /// Where you parked, or null. Kept on the phone only.
  Map<String, dynamic>? parking;

  /// Past spots, newest first (up to 20).
  List<Map<String, dynamic>> parkHistory = [];

  Future<void> setParking(Map<String, dynamic>? p) async {
    if (parking != null && p == null) {
      parkHistory.insert(0, {...parking!, 'left': DateTime.now().millisecondsSinceEpoch});
      if (parkHistory.length > 20) parkHistory = parkHistory.sublist(0, 20);
    }
    parking = p;
    await _p.setString('parking', jsonEncode({'now': parking, 'history': parkHistory}));
    notifyListeners();
  }

  /// Folder names in use, A to Z.
  List<String> get folders {
    final f = cards
        .map((c) => c.s('folder').trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return f;
  }
  bool onboarded = false;
  Color accent = const Color(0xFFE5484D);

  /// The accent as the app uses it: [accent] made readable on black.
  Color get tint => readable(accent);
  String memberName = '';
  Set<int> signature = {};
  int memberSince = 0;

  /// Member card profile. Optional, stored only on this phone.
  int dob = 0;
  String city = '';
  int avatar = 0;
  String pattern = 'dots';

  /// Signature ink (0 = default) and style: pixel | dots | neon
  int sigColor = 0;
  String sigStyle = 'pixel';
  Map<String, Object> settings = Map.of(defaultSettings);

  /// Milliseconds from app open to a barcode on screen, newest last.
  List<int> ttb = [];

  /// Which card each time-to-barcode belongs to (same order as ttb).
  List<String> ttbCard = [];

  /// When the app was last opened or brought back, for time-to-barcode.
  DateTime openedAt = DateTime.now();
  bool _measuredThisOpen = false;

  /// Set by onboarding when the user taps 'Add your first card'.
  bool pendingAdd = false;

  static Future<Store> load() async {
    final p = await SharedPreferences.getInstance();
    final s = Store._(p);
    s.onboarded = p.getBool('onboarded') ?? false;
    s.accent = Color(p.getInt('accent') ?? 0xFFE5484D);
    s.memberName = p.getString('memberName') ?? '';
    s.memberSince = p.getInt('memberSince') ?? 0;
    s.dob = p.getInt('dob') ?? 0;
    s.city = p.getString('city') ?? '';
    s.avatar = p.getInt('avatar') ?? 0;
    s.pattern = p.getString('pattern') ?? 'dots';
    s.sigColor = p.getInt('sigColor') ?? 0;
    s.sigStyle = p.getString('sigStyle') ?? 'pixel';
    s.signature = (p.getStringList('signature') ?? const [])
        .map(int.tryParse)
        .whereType<int>()
        .toSet();
    for (final e in p.getStringList('ttb') ?? const <String>[]) {
      final parts = e.split('|');
      final ms = int.tryParse(parts[0]);
      if (ms == null) continue;
      s.ttb.add(ms);
      s.ttbCard.add(parts.length > 1 ? parts[1] : '');
    }
    final rawSettings = p.getString('settings');
    if (rawSettings != null) {
      try {
        final m = jsonDecode(rawSettings) as Map<String, dynamic>;
        // Calm mode is gone (Animations and the other switches do the same
        // job one by one): anyone who had it on gets Animations off instead
        if (m.remove('calm') == true) m['motion'] = false;
        m.forEach((k, v) {
          if (v is Object && defaultSettings.containsKey(k)) s.settings[k] = v;
        });
        // 1.0 build 26: search-first becomes the default for everyone, once
        if (s.settings['searchFirstOnce'] != true) {
          s.settings['openSearch'] = true;
          s.settings['searchFirstOnce'] = true;
        }
        // 1.0.1: search waits for a tap; anyone can turn the launch search back on
        if (s.settings['searchOffOnce'] != true) {
          s.settings['openSearch'] = false;
          s.settings['searchOffOnce'] = true;
        }
        // 2.0: Wallet is the layout for everyone, set once; other layouts stay a tap away
        if (s.settings['walletOnce'] != true) {
          s.settings['layout'] = 'stack';
          s.settings['walletOnce'] = true;
        }
        // 2.3: Real glass blur warms the phone, so it starts off; Settings turns it back on
        if (s.settings['blurOffOnce'] != true) {
          s.settings['glassBlur'] = false;
          s.settings['blurOffOnce'] = true;
        }
        // every look is open from the start; earning editions is opt-in now
        if (s.settings['editionsOpenOnce'] != true) {
          s.settings['unlockEditions'] = false;
          s.settings['editionsOpenOnce'] = true;
        }
      } catch (_) {}
    }
    try {
      final pk = jsonDecode(p.getString('parking') ?? '{}') as Map<String, dynamic>;
      if (pk['now'] is Map) s.parking = Map<String, dynamic>.from(pk['now'] as Map);
      if (pk['history'] is List) {
        s.parkHistory = (pk['history'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    Sfx.i.enabled = s.flag('sounds');
    Sfx.i.configure(s.opt('soundSet'), s.number('volume'));
    s._applyGlobals();
    await Vault.init();
    final raw = p.getString('cards');
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List<dynamic>;
        s.all = list.map((e) {
          final m = Map<String, dynamic>.from(e as Map);
          if (m['data'] is Map) m['data'] = Vault.back(m['data']);
          return CardItem.fromJson(m);
        }).toList();
        // tidy away pictures nothing points to any more, in the background
        Vault.sweep(raw);
      } catch (_) {
        // couldn't read the wallet: start empty, but keep a spare of exactly
        // what was saved, so it can still be recovered later
        s.all = [];
        await p.setString('cardsUnreadable', raw);
      }
    }
    return s;
  }

  // ---------- settings ----------

  bool flag(String k) {
    if (Perf.saver.value) {
      if (k == 'ultra' && settings['saverOneBit'] == true && !_oneBitDismissed) return true;
      final off = _saverTurnsOff[k];
      if (off != null && settings[off] == true) return false;
    }
    if (settings['contrast'] == true && (k == 'blur' || k == 'dither' || k == 'tilt')) {
      return false;
    }
    return settings[k] == true;
  }

  /// Which setting, under Power user > When battery saver is on, turns each
  /// visual off while battery saver is on.
  static const _saverTurnsOff = {
    'motion': 'saverAnim',
    'blur': 'saverBlur',
    'dither': 'saverDither',
    'tilt': 'saverTilt',
    'glassBlur': 'saverGlass',
    'hz120': 'saver120',
  };

  /// EXIT pressed in 1-bit while battery saver put the app there: stay out
  /// until battery saver next turns on.
  bool _oneBitDismissed = false;
  bool get oneBitFromSaver => Perf.saver.value && settings['saverOneBit'] == true && settings['ultra'] != true;
  void leaveSaverOneBit() {
    _oneBitDismissed = true;
    notifyListeners();
  }

  /// Battery saver may have changed (opened the app, or changed the setting):
  /// re-read it, then apply what it turns off.
  Future<void> refreshSaver() async {
    final was = Perf.saver.value;
    await Perf.refreshSaver(opt('saver'));
    if (!was && Perf.saver.value) _oneBitDismissed = false;
    Perf.highRefresh(flag('hz120'));
    notifyListeners();
  }
  String opt(String k) => (settings[k] ?? defaultSettings[k]).toString();
  int number(String k) {
    final v = settings[k];
    return v is int ? v : (defaultSettings[k] as int? ?? 0);
  }

  Future<void> put(String k, Object v) async {
    settings[k] = v;
    if (k == 'sounds') Sfx.i.enabled = v == true;
    _applyGlobals();
    if (k == 'saver') refreshSaver();
    if (k == 'hz120' || k == 'saver120') Perf.highRefresh(flag('hz120'));
    if (k == 'soundSet' || k == 'volume') {
      Sfx.i.configure(opt('soundSet'), number('volume'));
    }
    await _p.setString('settings', jsonEncode(settings));
    notifyListeners();
  }

  /// Settings that formatting helpers read directly.
  void _applyGlobals() {
    CardItem.archiveHours = number('archiveHours');
    currencyLabel = opt('currency').trim().isEmpty ? 'AED' : opt('currency').trim();
    clock24 = flag('clock24');
    bigCodeNumber = opt('codeNumber') != 'small';
    showCodes = flag('showTags');
    hapticsOn = flag('haptics');
    faceLogoOn = flag('faceLogo');
    Perf.quietInSaver = settings['saverDrift'] == true;
    Perf.stillInSaver = settings['saverTilt'] == true;
  }

  // ---------- cards ----------

  // pictures go to their own files (Vault); the save holds just references,
  // so a stamp or an edit doesn't rewrite every picture in the wallet
  Future<void> _saveCards() {
    return _p.setString(
        'cards',
        jsonEncode(all.map((c) {
          final j = c.toJson();
          j['data'] = Vault.out(j['data']);
          return j;
        }).toList()));
  }

  List<CardItem> get activeCards =>
      cards.where((c) => c.type != 'ticket').toList();

  List<CardItem> get upcomingTickets {
    final l = cards.where((c) => c.type == 'ticket' && !c.isPast).toList();
    l.sort((a, b) => (a.n('when')).compareTo(b.n('when')));
    return l;
  }

  List<CardItem> get pastTickets {
    final l = cards.where((c) => c.type == 'ticket' && c.isPast).toList();
    l.sort((a, b) => (b.n('when')).compareTo(a.n('when')));
    return l;
  }

  /// Pinned first, then most used, then newest. Or, if you've chosen your own
  /// order (Power user), exactly the order you dragged them into; new cards go last.
  List<CardItem> sortedByUse(Iterable<CardItem> src) {
    final l = List<CardItem>.of(src);
    if (opt('cardOrder') == 'manual') {
      final order = <String, int>{};
      final saved = settings['myOrder'];
      if (saved is List) {
        for (var i = 0; i < saved.length; i++) {
          order[saved[i].toString()] = i;
        }
      }
      l.sort((a, b) {
        final ia = order[a.id] ?? 1 << 30, ib = order[b.id] ?? 1 << 30;
        if (ia != ib) return ia.compareTo(ib);
        return a.created.compareTo(b.created);
      });
      return l;
    }
    l.sort((a, b) {
      final pa = a.data['pinned'] == true ? 0 : 1;
      final pb = b.data['pinned'] == true ? 0 : 1;
      if (pa != pb) return pa.compareTo(pb);
      final u = b.uses.compareTo(a.uses);
      if (u != 0) return u;
      return b.created.compareTo(a.created);
    });
    return l;
  }

  CardItem? byId(String id) {
    for (final c in all) {
      if (c.id == id) return c;
    }
    return null;
  }

  String newId() {
    final r = Random();
    return DateTime.now().microsecondsSinceEpoch.toRadixString(36) +
        r.nextInt(1 << 20).toRadixString(36);
  }

  /// A short HUD id like C-03, by order of creation.
  String tagOf(CardItem c) {
    final l = List<CardItem>.of(all)
      ..sort((a, b) => a.created.compareTo(b.created));
    final i = l.indexWhere((x) => x.id == c.id) + 1;
    final p = c.type == 'ticket' ? 'T' : 'C';
    return '$p-${two2(i)}';
  }

  /// A card's label: its code and kind (C-03 · MEMBERSHIP), or just the
  /// kind when codes are switched off.
  String labelOf(CardItem c, String kind) => flag('showTags') ? '${tagOf(c)} · $kind' : kind;

  static String two2(int n) => n.toString().padLeft(2, '0');

  Future<void> upsert(CardItem c) async {
    final i = all.indexWhere((x) => x.id == c.id);
    if (i >= 0) {
      all[i] = c;
    } else {
      all.add(c);
    }
    await _saveCards();
    notifyListeners();
  }

  Future<void> update(CardItem c, void Function(CardItem) change) async {
    change(c);
    await _saveCards();
    notifyListeners();
  }

  /// The last deleted card, so it can be undone.
  CardItem? lastDeleted;

  Future<void> delete(String id, {bool keepFiles = false}) async {
    lastDeleted = byId(id);
    all.removeWhere((x) => x.id == id);
    if (!keepFiles) {
      // files are removed a little later so an undo can still restore them
      Future<void>.delayed(const Duration(seconds: 8), () {
        if (byId(id) == null) deleteCardFiles(id);
      });
    }
    await _saveCards();
    notifyListeners();
  }

  /// Takes back the last use (opened by mistake).
  Future<void> unmarkUsed(CardItem c) async {
    if (c.uses > 0) c.uses -= 1;
    if (c.log.isNotEmpty) c.log.removeLast();
    await _saveCards();
    notifyListeners();
  }

  /// Called whenever a barcode is shown.
  Future<void> markUsed(CardItem c) async {
    final now = DateTime.now();
    c.uses += 1;
    c.log.add(now.millisecondsSinceEpoch);
    if (c.log.length > 400) c.log.removeRange(0, c.log.length - 400);
    if (flag('measure') && !_measuredThisOpen) {
      final ms = now.difference(openedAt).inMilliseconds;
      _measuredThisOpen = true;
      if (ms > 0 && ms < 60000) {
        ttb.add(ms);
        ttbCard.add(c.id);
        if (ttb.length > 60) {
          ttb.removeRange(0, ttb.length - 60);
          ttbCard.removeRange(0, ttbCard.length - 60);
        }
        await _p.setStringList('ttb',
            [for (var i = 0; i < ttb.length; i++) '${ttb[i]}|${ttbCard[i]}']);
      }
    }
    await _saveCards();
    notifyListeners();
  }

  void markOpened() {
    openedAt = DateTime.now();
    _measuredThisOpen = false;
  }

  int? get medianTtb {
    if (ttb.isEmpty) return null;
    final l = List<int>.of(ttb)..sort();
    return l[l.length ~/ 2];
  }

  /// The card that is slowest to get to on average, and its median ms.
  MapEntry<CardItem, int>? get slowestCard {
    final by = <String, List<int>>{};
    for (var i = 0; i < ttb.length; i++) {
      by.putIfAbsent(ttbCard[i], () => []).add(ttb[i]);
    }
    MapEntry<CardItem, int>? worst;
    by.forEach((id, l) {
      final c = byId(id);
      if (c == null || l.length < 2) return;
      l.sort();
      final m = l[l.length ~/ 2];
      if (worst == null || m > worst!.value) worst = MapEntry(c, m);
    });
    return worst;
  }

  /// All shows across all cards, newest first.
  List<MapEntry<CardItem, int>> get usage {
    final out = <MapEntry<CardItem, int>>[];
    for (final c in cards) {
      for (final t in c.log) {
        out.add(MapEntry(c, t));
      }
    }
    out.sort((a, b) => b.value.compareTo(a.value));
    return out;
  }

  String toCsv() {
    String q(Object? v) => '"${(v ?? '').toString().replaceAll('"', '""')}"';
    final b = StringBuffer('type,name,code,format,note,shows,created,data\n');
    for (final c in cards) {
      b.writeln([
        q(c.type),
        q(c.name),
        q(c.code),
        q(c.format),
        q(c.note),
        c.uses,
        q(DateTime.fromMillisecondsSinceEpoch(c.created).toIso8601String()),
        q(jsonEncode(c.data)),
      ].join(','));
    }
    return b.toString();
  }

  // ---------- onboarding / identity ----------

  Future<void> saveProfile(
      {required Color accent,
      required String name,
      required Set<int> signature,
      required int dob,
      required String city,
      required int avatar,
      required String pattern,
      int? sigColor,
      String? sigStyle}) async {
    if (sigColor != null) this.sigColor = sigColor;
    if (sigStyle != null) this.sigStyle = sigStyle;
    await _p.setInt('sigColor', this.sigColor);
    await _p.setString('sigStyle', this.sigStyle);
    this.accent = accent;
    memberName = name.trim();
    this.signature = signature;
    this.dob = dob;
    this.city = city.trim();
    this.avatar = avatar;
    this.pattern = pattern;
    if (memberSince == 0) memberSince = DateTime.now().millisecondsSinceEpoch;
    await _p.setInt('dob', dob);
    await _p.setString('city', this.city);
    await _p.setInt('avatar', avatar);
    await _p.setString('pattern', pattern);
    await _p.setInt('accent', accent.toARGB32());
    await _p.setString('memberName', memberName);
    await _p.setStringList(
        'signature', signature.map((e) => e.toString()).toList());
    await _p.setInt('memberSince', memberSince);
    notifyListeners();
  }

  /// Shows the intro again. Your cards stay; finishing it re-issues your member card.
  void replayOnboarding() {
    onboarded = false;
    notifyListeners();
  }

  Future<void> completeOnboarding() async {
    onboarded = true;
    await _p.setBool('onboarded', true);
    notifyListeners();
  }

  Future<void> setAccent(Color c) async {
    accent = c;
    await _p.setInt('accent', c.toARGB32());
    notifyListeners();
  }

  /// Everything as one JSON map, for the encrypted backup.
  Map<String, dynamic> toBackup() => {
        'app': 'COUNTER',
        'v': 1,
        'cards': all.map((c) => c.toJson()).toList(),
        'settings': settings,
        'profile': {
          'accent': accent.toARGB32(),
          'memberName': memberName,
          'memberSince': memberSince,
          'dob': dob,
          'city': city,
          'avatar': avatar,
          'pattern': pattern,
          'sigColor': sigColor,
          'sigStyle': sigStyle,
          'signature': signature.toList(),
        },
      };

  /// Only the pictures from a backup, only where a card has none now.
  Future<int> fillPicturesFrom(Map<String, dynamic> b) async {
    final list = b['cards'];
    if (list is! List) return 0;
    var n = 0;
    for (final e in list.whereType<Map>()) {
      final i = all.indexWhere((c) => c.id == e['id']);
      if (i >= 0) n += fillPictures(all[i].data, e['data']);
    }
    if (n > 0) {
      await _saveCards();
      notifyListeners();
    }
    return n;
  }

  /// The cards in a backup, all read before anything here changes: a damaged
  /// file throws and leaves the wallet as it was.
  static List<CardItem> cardsIn(Map<String, dynamic> b) {
    final list = b['cards'];
    if (list is! List) return [];
    return [for (final e in list.whereType<Map>()) CardItem.fromJson(Map<String, dynamic>.from(e))];
  }

  /// Already here: the same card, or another one with the same number.
  bool hasCard(CardItem c) {
    String bare(String x) => x.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
    final code = bare(c.code);
    return all.any((x) => x.id == c.id || (code.isNotEmpty && x.type == c.type && bare(x.code) == code));
  }

  /// "Add to my wallet": only the cards that aren't here yet. Yours, and your
  /// settings, stay exactly as they are.
  Future<int> addMissing(Map<String, dynamic> b) async {
    final missing = <CardItem>[];
    for (final c in cardsIn(b)) {
      if (!hasCard(c) && !missing.any((x) => x.id == c.id)) missing.add(c);
    }
    if (missing.isNotEmpty) await addAll(missing);
    return missing.length;
  }

  /// "Replace my wallet": the phone ends up holding what the backup holds.
  /// Settings and the member card only change if the backup has them.
  Future<int> restore(Map<String, dynamic> b) async {
    final cards = cardsIn(b);
    all
      ..clear()
      ..addAll(cards);
    final n = cards.length;
    final st = b['settings'];
    if (st is Map) {
      settings
        ..clear()
        ..addAll(defaultSettings);
      st.forEach((k, v) {
        if (k is String && v is Object && defaultSettings.containsKey(k)) {
          settings[k] = v;
        }
      });
      _applyGlobals();
      Sfx.i.enabled = flag('sounds');
      Sfx.i.configure(opt('soundSet'), number('volume'));
      await _p.setString('settings', jsonEncode(settings));
    }
    final pr = b['profile'];
    if (pr is Map) {
      final sig = pr['signature'];
      await saveProfile(
        accent: Color((pr['accent'] as num?)?.toInt() ?? accent.toARGB32()),
        name: (pr['memberName'] ?? memberName).toString(),
        signature: sig is List ? sig.whereType<num>().map((e) => e.toInt()).toSet() : signature,
        dob: (pr['dob'] as num?)?.toInt() ?? dob,
        city: (pr['city'] ?? city).toString(),
        avatar: (pr['avatar'] as num?)?.toInt() ?? avatar,
        pattern: (pr['pattern'] ?? pattern).toString(),
        sigColor: (pr['sigColor'] as num?)?.toInt(),
        sigStyle: pr['sigStyle']?.toString(),
      );
      final ms = (pr['memberSince'] as num?)?.toInt();
      if (ms != null && ms > 0) {
        memberSince = ms;
        await _p.setInt('memberSince', ms);
      }
    }
    await _saveCards();
    notifyListeners();
    return n;
  }

  /// Adds cards that came from another app or another phone.
  Future<void> addAll(List<CardItem> list) async {
    all.addAll(list);
    await _saveCards();
    notifyListeners();
  }

  Future<void> undoDelete() async {
    final c = lastDeleted;
    if (c == null) return;
    lastDeleted = null;
    await upsert(c);
  }

  Future<void> eraseEverything() async {
    await _p.clear();
    await deleteAllFiles();
    await Vault.clear();
    sigColor = 0;
    sigStyle = 'pixel';
    all = [];
    vaultOpen = false;
    onboarded = false;
    memberName = '';
    signature = {};
    memberSince = 0;
    dob = 0;
    city = '';
    avatar = 0;
    pattern = 'dots';
    ttb = [];
    ttbCard = [];
    settings = Map.of(defaultSettings);
    accent = const Color(0xFFE5484D);
    notifyListeners();
  }
}
