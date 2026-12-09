/// Quick add: guess the card type (and a starting colour) from a name.
/// Works offline from a small built-in list plus plain keywords.
library;

class Guess {
  const Guess(this.type, [this.color]);
  final String type;
  final int? color;
}

const _stores = <String, Guess>{
  // supermarkets and shops: points
  'nesto': Guess('points', 0xFFE31E24),
  'carrefour': Guess('points', 0xFF1E5BC6),
  'lulu': Guess('points', 0xFF00843D),
  'share': Guess('points', 0xFF1A1A1A),
  'noon': Guess('points', 0xFFFEEE00),
  'union coop': Guess('points', 0xFF0B7A3E),
  'spinneys': Guess('points', 0xFF5B2D82),
  'waitrose': Guess('points', 0xFF5C8A2E),
  'sharaf': Guess('points', 0xFF0057A8),
  'emax': Guess('points', 0xFF0B2E6E),
  'ikea': Guess('points', 0xFF0058A3),
  'boots': Guess('points', 0xFF05054B),
  'skywards': Guess('points', 0xFFC8102E),
  'etihad': Guess('points', 0xFFBD8B13),
  'smiles': Guess('points', 0xFF00A0DF),
  // coffee and food: stamps
  'starbucks': Guess('stamps', 0xFF00704A),
  'costa': Guess('stamps', 0xFF6D1F37),
  'tim hortons': Guess('stamps', 0xFFC8102E),
  'caribou': Guess('stamps', 0xFF5A3A22),
  'dunkin': Guess('stamps', 0xFFFF671F),
  'barber': Guess('stamps', 0xFF2B2B2B),
  // memberships
  'fitness first': Guess('member', 0xFFD2232A),
  'gold': Guess('member', 0xFFF4B400),
  'gym': Guess('member', 0xFF1A1A1A),
  'club': Guess('member', 0xFF2A4D8F),
  // gift cards
  'amazon': Guess('gift', 0xFFFF9900),
  'gift': Guess('gift'),
  'voucher': Guess('gift'),
  // IDs
  'library': Guess('id', 0xFF8C6A3F),
  'uni': Guess('id'),
  'student': Guess('id'),
  'staff': Guess('id'),
  'insurance': Guess('id', 0xFF0A6EBD),
  // tickets
  'vox': Guess('ticket', 0xFFE31F26),
  'reel': Guess('ticket', 0xFF1B1B1B),
  'novo': Guess('ticket', 0xFF6A1B9A),
  'cinema': Guess('ticket'),
  'movie': Guess('ticket'),
  'concert': Guess('ticket'),
  'match': Guess('ticket'),
  'ticket': Guess('ticket'),
};

const _words = <String, String>{
  'coffee': 'stamps',
  'cafe': 'stamps',
  'car wash': 'stamps',
  'rewards': 'points',
  'points': 'points',
  'miles': 'points',
  'market': 'points',
  'mart': 'points',
  'card': 'points',
};

/// Best guess for [name], or null when there's nothing to go on.
Guess? guessType(String name) {
  final n = name.toLowerCase().trim();
  if (n.isEmpty) return null;
  for (final e in _stores.entries) {
    if (n.contains(e.key)) return e.value;
  }
  for (final e in _words.entries) {
    if (n.contains(e.key)) return Guess(e.value);
  }
  return null;
}
