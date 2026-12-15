import 'store.dart';
import 'theme.dart';

/// One short pixel line about a card, by type. Used in lists and search.
String summaryOf(CardItem c) {
  switch (c.type) {
    case 'points':
      final pts = c.n('points');
      final rate = c.n('rate', 0);
      final v = rate > 0 ? pts / rate : 0;
      return '${fmtNum(pts)} PTS${rate > 0 ? ' · ≈ ${aed(v)}' : ''}';
    case 'stamps':
      if (c.data['stampsOff'] == true) return '';
      final s = c.n('stamps').toInt();
      final t = c.n('total', 10).toInt();
      if (c.data['rewardOn'] == false) return s >= t ? '$s/$t · CARD FULL' : '$s/$t STAMPS';
      if (s >= t) return 'REWARD READY';
      return '$s/$t · FREE IN ${t - s}';
    case 'member':
      final r = c.date('renews');
      final v = c.visitsThisMonth();
      final parts = <String>[
        '$v VISIT${v == 1 ? '' : 'S'} THIS MONTH',
        if (r != null) 'RENEWS ${inDays(daysUntil(r))}',
      ];
      return parts.join(' · ');
    case 'gift':
      return '${aed(c.n('balance'))} LEFT';
    case 'ticket':
      final w = c.date('when');
      if (w == null) return 'NO DATE';
      final d = w.difference(DateTime.now());
      if (d.isNegative) return 'STARTED ${dateTimeLabel(w)}';
      if (d.inHours < 24) return 'IN ${countdown(d)}';
      return dateTimeLabel(w);
    case 'id':
      final due = c.date('due');
      if (due != null) {
        final label = c.s('dueLabel');
        return '${label.isEmpty ? 'DUE' : label.toUpperCase()} · ${inDays(daysUntil(due))}';
      }
      final code = c.code;
      return code.length > 4 ? '•••• ${code.substring(code.length - 4)}' : code;
    default:
      return '';
  }
}

/// Something worth warning about, or null.
String? alertOf(CardItem c) {
  switch (c.type) {
    case 'points':
      final e = c.date('expiry');
      if (e != null && c.n('points') > 0) {
        final d = daysUntil(e);
        if (d < 0) return 'POINTS EXPIRED';
        if (d <= 30) return 'POINTS EXPIRE ${inDays(d)}';
      }
      return null;
    case 'stamps':
      return c.n('stamps') >= c.n('total', 10) ? 'REWARD READY' : null;
    case 'member':
      final r = c.date('renews');
      if (r != null) {
        final d = daysUntil(r);
        if (d < 0) return 'EXPIRED';
        if (d <= 14) return 'RENEWS ${inDays(d)}';
      }
      return null;
    case 'gift':
      final e = c.date('expiry');
      if (e != null && c.n('balance') > 0) {
        final d = daysUntil(e);
        if (d < 0) return 'EXPIRED';
        if (d <= 30) return 'EXPIRES ${inDays(d)}';
      }
      return null;
    case 'id':
      final due = c.date('due');
      if (due != null) {
        final d = daysUntil(due);
        if (d < 0) return 'OVERDUE';
        if (d <= 3) return 'DUE ${inDays(d)}';
      }
      final ie = c.date('idExpiry');
      if (ie != null) {
        final d = daysUntil(ie);
        if (d < 0) return 'ID EXPIRED';
        if (d <= 30) return 'ID EXPIRES ${inDays(d)}';
      }
      return null;
    default:
      return null;
  }
}
