import 'package:famliq/data/calendar.dart';
import 'package:famliq/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

FamilyEvent event(String id, String start, String end, {bool weekly = false, String? driver, bool allDay = false}) =>
    FamilyEvent.fromRow({
      'id': id,
      'title': id,
      'category': 'sports',
      'local_start': start,
      'local_end': end,
      'all_day': allDay,
      'driver_id': driver,
      'for_ids': <String>[],
      'repeat': weekly ? 'weekly' : 'none',
    });

Pickup pickup(String id, String due, String assignee, {String status = 'Pending'}) =>
    Pickup.fromRow({'id': id, 'title': 'School pickup', 'status': status, 'assignee_id': assignee, 'local_due': due});

void main() {
  test('family wall time parses without timezone shifts', () {
    expect(parseWall('2026-12-03 16:30'), DateTime.utc(2026, 12, 3, 16, 30));
    expect(parseWall('2026-12-03T07:05:00'), DateTime.utc(2026, 12, 3, 7, 5));
    expect(parseWall('soon'), isNull);
    expect(wallParam(DateTime.utc(2026, 1, 9, 8, 0)), '2026-01-09T08:00:00');
  });

  test('event rows from famliq_events()', () {
    final e = FamilyEvent.fromRow({'id': 'e1', 'title': 'Dentist', 'category': 'health', 'local_start': '2026-12-03 16:30',
        'local_end': '2026-12-03 17:15', 'all_day': false, 'location': 'Smile Clinic', 'notes': null,
        'driver_id': 'u1', 'for_ids': ['u2'], 'repeat': 'none', 'created_by': 'u1'});
    expect(e.category, EventCategory.health);
    expect(e.end.difference(e.start), const Duration(minutes: 45));
    expect(e.forIds, ['u2']);
    expect(e.weekly, isFalse);
    expect(FamilyEvent.fromRow({'id': 'x', 'category': 'party', 'local_start': '2026-12-03 10:00'}).category,
        EventCategory.other);
  });

  test('weeks start on Monday and months fill whole weeks', () {
    expect(startOfWeek(DateTime.utc(2026, 11, 28)), DateTime.utc(2026, 11, 23)); // Sat → Mon
    final grid = monthGrid(DateTime.utc(2026, 11, 1)); // Nov 2026 starts on a Sunday
    expect(grid.first, DateTime.utc(2026, 10, 26));
    expect(grid.length % 7, 0);
    expect(grid.last, DateTime.utc(2026, 12, 6));
    expect(weekDays(DateTime.utc(2026, 11, 28)).map((d) => d.day), [23, 24, 25, 26, 27, 28, 29]);
  });

  test('weekly events repeat into the requested range; declined pickups are left out', () {
    final items = calendarItems(
      events: [event('Football', '2026-11-05 16:30', '2026-11-05 18:00', weekly: true)],
      pickups: [
        pickup('p1', '2026-12-03 15:30', 'maya'),
        pickup('p2', '2026-12-03 15:30', 'omar', status: 'Declined'),
      ],
      from: DateTime.utc(2026, 12, 1),
      to: DateTime.utc(2026, 12, 8),
    );
    expect(items.map((i) => i.title), ['School pickup', 'Football']);
    expect(items.last.start, DateTime.utc(2026, 12, 3, 16, 30));
    expect(items.first.isPickup, isTrue);
    expect(items.first.end, DateTime.utc(2026, 12, 3, 16, 0));
  });

  test('a driver with two plans at once is a clash; free drivers exclude them', () {
    final items = calendarItems(
      events: [
        event('Football', '2026-12-03 16:30', '2026-12-03 18:00', driver: 'maya'),
        event('Dentist', '2026-12-03 16:30', '2026-12-03 17:15', driver: 'maya'),
        event('Lunch', '2026-12-03 12:00', '2026-12-03 13:00', driver: 'maya'),
        event('Holiday', '2026-12-03 00:00', '2026-12-03 23:59', driver: 'maya', allDay: true),
      ],
      pickups: [pickup('p1', '2026-12-03 16:45', 'sam')],
      from: DateTime.utc(2026, 12, 3),
      to: DateTime.utc(2026, 12, 4),
    );
    final clashes = driverClashes(items);
    expect(clashes.length, 1);
    expect({clashes.single.first.title, clashes.single.second.title}, {'Football', 'Dentist'});
    final football = items.firstWhere((i) => i.title == 'Football');
    expect(freeDrivers(football, items, ['maya', 'sam', 'omar']), ['omar']);
  });

  test('times read naturally', () {
    expect(clock(DateTime.utc(2026, 1, 1, 16, 30)), '4:30 PM');
    expect(clock(DateTime.utc(2026, 1, 1, 0, 5)), '12:05 AM');
    expect(clock(DateTime.utc(2026, 1, 1, 9, 0), twentyFour: true), '09:00');
    final now = DateTime.utc(2026, 11, 20, 14, 20);
    expect(startsIn(DateTime.utc(2026, 11, 20, 16, 30), now), 'in 2h 10m');
    expect(startsIn(DateTime.utc(2026, 11, 20, 14, 45), now), 'in 25m');
    expect(startsIn(DateTime.utc(2026, 11, 20, 13, 0), now), isNull);
    expect(longDay(DateTime.utc(2026, 11, 20)), 'Friday 20 November');
  });

  test('family clock follows the server offset', () {
    const snap = FamilySnapshot(pickups: [], members: [], invites: [], clockOffset: Duration(hours: 4));
    expect(snap.familyNow(DateTime(2026, 11, 28, 12, 0)), DateTime.utc(2026, 11, 28, 16, 0));
  });
}
