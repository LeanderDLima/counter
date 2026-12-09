import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'store.dart';

/// Built with --dart-define=DEV=true: the COUNTER DEV test app.
const kDev = bool.fromEnvironment('DEV');

/// Fills a fresh DEV install with a believable wallet so nothing needs typing.
Future<void> seedDemo(Store s) async {
  final now = DateTime.now();
  final r = math.Random(7);
  int ms(DateTime d) => d.millisecondsSinceEpoch;

  /// Visits spread over the last [weeks] weeks, around [hour].
  List<int> visits(int count, int weeks, int hour, {List<int>? days}) {
    final out = <int>[];
    for (var i = 0; i < count; i++) {
      var d = now.subtract(Duration(days: r.nextInt(weeks * 7) + 1));
      if (days != null) {
        while (!days.contains(d.weekday)) {
          d = d.subtract(const Duration(days: 1));
        }
      }
      out.add(ms(DateTime(d.year, d.month, d.day, hour, r.nextInt(50))));
    }
    out.sort();
    return out;
  }

  DateTime at(int days, int hour, [int minute = 0]) {
    final d = now.add(Duration(days: days));
    return DateTime(d.year, d.month, d.day, hour, minute);
  }

  final created = ms(now.subtract(const Duration(days: 120)));
  final cards = <CardItem>[
    CardItem(
      id: 'demo-nesto',
      type: 'points',
      name: 'Nesto',
      code: '11221612',
      format: 'code128',
      color: 0xFFF2B233,
      color2: 0xFF7A4A12,
      data: {
        'points': 556,
        'rate': 20,
        'earn': 0.19,
        'tier': 'Normal',
        'goal': 1000,
        'goalLabel': 'AED 50 voucher',
        'rewards': '500 = AED 25 voucher\n1000 = AED 50 voucher\n2000 = AED 110 voucher',
        'expiry': ms(at(24, 0)),
        'pattern': 'dots',
        'finish': 'gradient',
        'edition': 'gold',
        'seal': 'gold',
        'ptsLog': [
          [ms(now.subtract(const Duration(days: 17))), 7.22],
          [ms(now.subtract(const Duration(days: 17))), 28.92],
          [ms(now.subtract(const Duration(days: 14))), 8.25],
          [ms(now.subtract(const Duration(days: 3))), 13.11],
          [ms(now.subtract(const Duration(days: 3))), 45.85],
        ],
      },
      log: visits(14, 10, 11),
      uses: 14,
      created: created,
    ),
    CardItem(
      id: 'demo-starbucks',
      type: 'stamps',
      name: 'Starbucks',
      code: '6041 2288 9910 3375',
      format: 'qr',
      color: 0xFF00704A,
      color2: 0xFF0B3D2E,
      data: {
        'stamps': 6,
        'total': 10,
        'reward': 'Free drink',
        'usual': 'Iced Spanish latte, oat milk, no sugar',
        'stampDesign': 1,
        'pattern': 'grid',
        'finish': 'glass',
        'edition': 'holo',
        'stickers': [0, 7],
        'stampLog': visits(6, 5, 8, days: [2, 4, 6]),
      },
      log: visits(22, 12, 8, days: [2, 4, 6]),
      uses: 22,
      created: created,
    ),
    CardItem(
      id: 'demo-gym',
      type: 'member',
      name: 'Fitness First',
      code: 'FF-0098812',
      format: 'code128',
      color: 0xFFE5484D,
      color2: 0xFF3A0D10,
      data: {
        'plan': 'Platinum',
        'renews': ms(at(9, 0)),
        'fee': 349,
        'guests': 2,
        'hours': '6:00 to 23:00',
        'weekGoal': 4,
        'locker': '112 · 4471',
        'classes': 'Spin Tue 7pm · Legs Thu',
        'pattern': 'stripes',
        'finish': 'metal',
        'seal': 'red',
      },
      log: visits(34, 12, 18, days: [1, 2, 4, 6]),
      uses: 34,
      created: created,
    ),
    CardItem(
      id: 'demo-gift',
      type: 'gift',
      name: 'Amazon gift card',
      code: 'AQ7F-22KD-91XM',
      format: 'code128',
      color: 0xFF232F3E,
      color2: 0xFFFF9900,
      data: {
        'balance': 64.5,
        'start': 100,
        'pin': '4471',
        'expiry': ms(at(160, 0)),
        'where': 'amazon.ae',
        'pattern': 'waves',
        'finish': 'noir',
      },
      log: visits(3, 6, 21),
      uses: 3,
      created: created,
    ),
    CardItem(
      id: 'demo-library',
      type: 'id',
      name: 'Dubai Public Library',
      code: '2900113377',
      format: 'code39',
      color: 0xFF5B8DEF,
      color2: 0xFF14213D,
      data: {
        'dueLabel': '2 books',
        'due': ms(at(2, 0)),
        'issuer': 'Dubai Public Library',
        'idExpiry': ms(at(300, 0)),
        'pattern': 'topo',
        'finish': 'solid',
        'font': 'terminal',
      },
      log: visits(5, 10, 16),
      uses: 5,
      created: created,
    ),
    CardItem(
      id: 'demo-movie',
      type: 'ticket',
      name: 'Avengers: Doomsday',
      code: 'VOX-48213-MOE',
      format: 'qr',
      color: 0xFF1ED760,
      color2: 0xFF0B3D1E,
      data: {
        'kind': 'movie',
        'when': ms(now.add(const Duration(hours: 2, minutes: 40))),
        'venue': 'VOX Mall of the Emirates',
        'screen': 'MAX 1',
        'format2': 'IMAX',
        'rating': 'PG15 · English',
        'seatList': ['M-12', 'M-13', 'M-14'],
        'seats': 'M-12 · M-13 · M-14',
        'admit': 3,
        'runtime': 151,
        'doors': 20,
        'ads': 20,
        'snack': 'Combo 2 · code 4821',
        'ref': 'VX-48213',
        'price': 165,
        'parking': 'P2 Blue, lift to VOX',
        'bookedBy': 'Leander',
        'pattern': 'dots',
      },
      created: ms(now.subtract(const Duration(days: 2))),
    ),
    CardItem(
      id: 'demo-concert',
      type: 'ticket',
      name: 'Arctic Monkeys',
      code: 'ETIHAD-ARENA-55192',
      format: 'qr',
      color: 0xFFB36BFF,
      color2: 0xFF1A0B2E,
      data: {
        'kind': 'concert',
        'when': ms(at(12, 20, 0)),
        'venue': 'Etihad Arena, Abu Dhabi',
        'zone': 'Floor GA',
        'gate': 'Gate 3',
        'support': 'The Opener',
        'headliner': '21:15',
        'curfew': '23:00',
        'admit': 2,
        'doors': 90,
        'runtime': 210,
        'ref': 'EA-55192',
        'pattern': 'waves',
        'edition': 'foil',
      },
      created: ms(now.subtract(const Duration(days: 10))),
    ),
    CardItem(
      id: 'demo-match',
      type: 'ticket',
      name: 'Al Wasl vs Al Ain',
      code: 'ZABEEL-9921',
      format: 'qr',
      color: 0xFFF2C14E,
      color2: 0xFF2B2200,
      data: {
        'kind': 'sport',
        'when': ms(at(5, 19, 30)),
        'venue': 'Zabeel Stadium',
        'home': 'Al Wasl',
        'away': 'Al Ain',
        'comp': 'UAE Pro League',
        'stand': 'North',
        'gate': 'Gate C',
        'block': '112',
        'seatList': ['14-7', '14-8'],
        'seats': '14-7 · 14-8',
        'admit': 2,
        'pattern': 'grid',
      },
      created: ms(now.subtract(const Duration(days: 4))),
    ),
    CardItem(
      id: 'demo-past',
      type: 'ticket',
      name: 'Dune: Part Two',
      code: 'REEL-2210',
      format: 'qr',
      color: 0xFFD9A066,
      color2: 0xFF3B2412,
      data: {
        'kind': 'movie',
        'when': ms(now.subtract(const Duration(days: 20))),
        'venue': 'Reel Cinemas, Dubai Mall',
        'screen': 'Screen 7',
        'seatList': ['F-9', 'F-10'],
        'seats': 'F-9 · F-10',
        'pattern': 'dots',
      },
      created: ms(now.subtract(const Duration(days: 25))),
    ),
  ];
  await s.addAll(cards);
  await s.saveProfile(
    accent: const Color(0xFFE5484D),
    name: 'Test User',
    signature: {for (var i = 4; i < 28; i++) 6 * 32 + i, for (var r = 2; r < 10; r++) r * 32 + 6, for (var r = 3; r < 9; r++) r * 32 + 14},
    dob: ms(DateTime(2008, 2, 2)),
    city: 'Dubai',
    avatar: 2,
    pattern: 'dots',
  );
  // a car parked an hour ago, for the PARK tab
  await s.setParking({
    'level': 'P2',
    'zone': 'Blue',
    'spot': '47',
    'mall': 'Mall of the Emirates',
    'entrance': 'VOX cinemas lift',
    'lat': 25.1181,
    'lng': 55.2001,
    'at': ms(now.subtract(const Duration(hours: 1))),
    'rate': 10,
    'free': 4,
  });
  await s.completeOnboarding();
}
