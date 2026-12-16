// Repeating reminders must land on the right calendar date, every time.
import 'package:counter/reminders.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> r(DateTime first, String repeat) =>
    {'at': first.millisecondsSinceEpoch, 'repeat': repeat};

void main() {
  test('a one-off in the future is returned as is', () {
    final at = DateTime(2030, 5, 1, 9, 0);
    expect(nextOccurrence(r(at, 'once'), DateTime(2030, 4, 1)), at);
  });

  test('a one-off in the past is gone', () {
    expect(nextOccurrence(r(DateTime(2020, 1, 1, 9), 'once'), DateTime(2030, 1, 1)), isNull);
  });

  test('monthly on the 31st lands on the last day of short months, then returns to the 31st', () {
    final rem = r(DateTime(2027, 1, 31, 10, 0), 'month');
    expect(nextOccurrence(rem, DateTime(2027, 2, 1)), DateTime(2027, 2, 28, 10, 0));
    expect(nextOccurrence(rem, DateTime(2027, 3, 1)), DateTime(2027, 3, 31, 10, 0));
    expect(nextOccurrence(rem, DateTime(2027, 4, 1)), DateTime(2027, 4, 30, 10, 0));
  });

  test('yearly on 29 February falls on the 28th in other years and the 29th in leap years', () {
    final rem = r(DateTime(2028, 2, 29, 8, 0), 'year');
    expect(nextOccurrence(rem, DateTime(2028, 3, 1)), DateTime(2029, 2, 28, 8, 0));
    expect(nextOccurrence(rem, DateTime(2031, 3, 1)), DateTime(2032, 2, 29, 8, 0));
  });

  test('weekly keeps its clock time and weekday', () {
    final first = DateTime(2027, 3, 1, 9, 30); // a Monday
    final next = nextOccurrence(r(first, 'week'), DateTime(2027, 4, 2))!;
    expect(next.weekday, first.weekday);
    expect(next.hour, 9);
    expect(next.minute, 30);
    expect(next.isAfter(DateTime(2027, 4, 2)), isTrue);
  });

  test('the next repeat is never in the past', () {
    for (final rep in ['week', 'month', 'year']) {
      final rem = r(DateTime(2026, 6, 15, 12), rep);
      final now = DateTime(2027, 11, 20, 13);
      expect(nextOccurrence(rem, now)!.isBefore(now), isFalse, reason: rep);
    }
  });
}
