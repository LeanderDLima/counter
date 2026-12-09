import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One card the user shows at a counter.
class CardItem {
  CardItem({
    required this.id,
    required this.name,
    required this.code,
    required this.format,
    required this.color,
    this.color2,
    this.note = '',
    this.uses = 0,
    this.lastUsed,
    required this.created,
  });

  final String id;
  String name;
  String code;

  /// code128, ean13, ean8, upca, upce, code39, code93, itf, codabar,
  /// qr, pdf417, aztec, datamatrix
  String format;
  int color;
  int? color2;
  String note;
  int uses;
  int? lastUsed;
  final int created;

  Color get main => Color(color);
  Color get second => color2 != null ? Color(color2!) : _auto(Color(color));

  static Color _auto(Color c) {
    final h = HSLColor.fromColor(c);
    return h
        .withHue((h.hue + 38) % 360)
        .withLightness((h.lightness + 0.08).clamp(0.0, 0.8))
        .toColor();
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'code': code,
        'format': format,
        'color': color,
        'color2': color2,
        'note': note,
        'uses': uses,
        'lastUsed': lastUsed,
        'created': created,
      };

  static CardItem fromJson(Map<String, dynamic> j) => CardItem(
        id: j['id'] as String,
        name: (j['name'] ?? '') as String,
        code: (j['code'] ?? '') as String,
        format: (j['format'] ?? 'code128') as String,
        color: (j['color'] ?? 0xFFE5484D) as int,
        color2: j['color2'] as int?,
        note: (j['note'] ?? '') as String,
        uses: (j['uses'] ?? 0) as int,
        lastUsed: j['lastUsed'] as int?,
        created: (j['created'] ?? 0) as int,
      );
}

/// Everything the app knows lives here, on the phone, in one place.
/// No network code exists anywhere in this app.
class Store extends ChangeNotifier {
  Store._(this._p);

  final SharedPreferences _p;
  List<CardItem> cards = [];
  bool onboarded = false;
  Color accent = const Color(0xFFE5484D);
  String memberName = '';
  Set<int> signature = {};
  int memberSince = 0;

  /// Set by onboarding when the user taps 'Add your first card'.
  bool pendingAdd = false;

  static Future<Store> load() async {
    final p = await SharedPreferences.getInstance();
    final s = Store._(p);
    s.onboarded = p.getBool('onboarded') ?? false;
    s.accent = Color(p.getInt('accent') ?? 0xFFE5484D);
    s.memberName = p.getString('memberName') ?? '';
    s.memberSince = p.getInt('memberSince') ?? 0;
    s.signature = (p.getStringList('signature') ?? const [])
        .map(int.tryParse)
        .whereType<int>()
        .toSet();
    final raw = p.getString('cards');
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(raw) as List<dynamic>;
        s.cards = list
            .map((e) => CardItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } catch (_) {
        s.cards = [];
      }
    }
    return s;
  }

  Future<void> _saveCards() =>
      _p.setString('cards', jsonEncode(cards.map((c) => c.toJson()).toList()));

  /// Most used first, then newest. The card you need is usually at the top.
  List<CardItem> get sorted {
    final l = List<CardItem>.of(cards);
    l.sort((a, b) {
      final u = b.uses.compareTo(a.uses);
      if (u != 0) return u;
      return b.created.compareTo(a.created);
    });
    return l;
  }

  String newId() {
    final r = Random();
    return DateTime.now().microsecondsSinceEpoch.toRadixString(36) +
        r.nextInt(1 << 20).toRadixString(36);
  }

  Future<void> finishOnboarding(
      {required Color accent,
      required String name,
      required Set<int> signature}) async {
    this.accent = accent;
    memberName = name.trim();
    this.signature = signature;
    onboarded = true;
    if (memberSince == 0) memberSince = DateTime.now().millisecondsSinceEpoch;
    await _p.setInt('accent', accent.toARGB32());
    await _p.setString('memberName', memberName);
    await _p.setStringList(
        'signature', signature.map((e) => e.toString()).toList());
    await _p.setInt('memberSince', memberSince);
    await _p.setBool('onboarded', true);
    notifyListeners();
  }

  Future<void> setAccent(Color c) async {
    accent = c;
    await _p.setInt('accent', c.toARGB32());
    notifyListeners();
  }

  Future<void> upsert(CardItem c) async {
    final i = cards.indexWhere((x) => x.id == c.id);
    if (i >= 0) {
      cards[i] = c;
    } else {
      cards.add(c);
    }
    await _saveCards();
    notifyListeners();
  }

  Future<void> delete(String id) async {
    cards.removeWhere((x) => x.id == id);
    await _saveCards();
    notifyListeners();
  }

  Future<void> markUsed(CardItem c) async {
    c.uses += 1;
    c.lastUsed = DateTime.now().millisecondsSinceEpoch;
    await _saveCards();
    notifyListeners();
  }

  Future<void> eraseEverything() async {
    await _p.clear();
    cards = [];
    onboarded = false;
    memberName = '';
    signature = {};
    memberSince = 0;
    accent = const Color(0xFFE5484D);
    notifyListeners();
  }
}
