/// Calendar logic with no Flutter dependency (unit-tested): merge events and pickups,
/// repeat weekly events, find driving clashes, and lay out weeks and months.
/// All times are family wall time held as UTC-naive DateTimes.
library;

import 'models.dart';

const pickupLength = Duration(minutes: 30);

DateTime dayOf(DateTime t) => DateTime.utc(t.year, t.month, t.day);
DateTime startOfWeek(DateTime t) => dayOf(t).subtract(Duration(days: t.weekday - 1));
bool sameDate(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// 'YYYY-MM-DDTHH:MM:00' for timestamp parameters (Postgres applies the family timezone).
String wallParam(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}-${_two(t.month)}-${_two(t.day)}T${_two(t.hour)}:${_two(t.minute)}:00';

String _two(int n) => n.toString().padLeft(2, '0');

/// Every day shown in a month view: whole weeks, Monday first, from the week of the 1st to the week of the last day.
List<DateTime> monthGrid(DateTime month) {
  final first = DateTime.utc(month.year, month.month, 1);
  final last = DateTime.utc(month.year, month.month + 1, 0);
  final start = startOfWeek(first);
  final end = startOfWeek(last).add(const Duration(days: 7));
  return [for (var d = start; d.isBefore(end); d = d.add(const Duration(days: 1))) d];
}

List<DateTime> weekDays(DateTime anyDay) {
  final start = startOfWeek(anyDay);
  return [for (var i = 0; i < 7; i++) start.add(Duration(days: i))];
}

/// One thing on the calendar: an event occurrence or a school pickup.
class CalItem {
  const CalItem({
    required this.key,
    required this.title,
    required this.category,
    required this.start,
    required this.end,
    this.allDay = false,
    this.location,
    this.driverId,
    this.forIds = const [],
    this.event,
    this.pickup,
    this.document,
  });
  final String key;
  final String title;
  final EventCategory category;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final String? location;

  /// Who drives (events) or who picks up (pickups).
  final String? driverId;
  final List<String> forIds;
  final FamilyEvent? event;
  final Pickup? pickup;

  /// Set for Vault renewals (an all-day item on the expiry date).
  final VaultDoc? document;

  bool get isPickup => pickup != null;
  bool get isRenewal => document != null;

  bool overlaps(CalItem other) =>
      !allDay && !other.allDay && start.isBefore(other.end) && other.start.isBefore(end);

  bool onDay(DateTime day) {
    final d = dayOf(day);
    final next = d.add(const Duration(days: 1));
    if (end.isAtSameMomentAs(start)) return sameDate(start, d);
    return start.isBefore(next) && end.isAfter(d);
  }
}

/// Events and pickups touching [from, to), weekly events repeated, sorted (all-day first, then by start).
List<CalItem> calendarItems({
  required List<FamilyEvent> events,
  required List<Pickup> pickups,
  required DateTime from,
  required DateTime to,
  List<VaultDoc> documents = const [],
}) {
  final items = <CalItem>[];
  bool touches(DateTime s, DateTime e) => s.isBefore(to) && (e.isAfter(from) || (e.isAtSameMomentAs(s) && !s.isBefore(from)));
  for (final e in events) {
    final length = e.end.difference(e.start);
    if (!e.weekly) {
      if (touches(e.start, e.end)) items.add(_fromEvent(e, e.start, length));
      continue;
    }
    var s = e.start;
    if (s.isBefore(from)) {
      final weeks = from.difference(s).inDays ~/ 7;
      if (weeks > 1) s = s.add(Duration(days: 7 * (weeks - 1)));
    }
    for (var i = 0; i < 600 && s.isBefore(to); i++, s = s.add(const Duration(days: 7))) {
      if (touches(s, s.add(length))) items.add(_fromEvent(e, s, length));
    }
  }
  for (final p in pickups) {
    if (p.status == PickupStatus.declined) continue;
    final s = parseWall(p.localDue);
    if (s == null) continue;
    final e = s.add(pickupLength);
    if (touches(s, e)) {
      items.add(CalItem(
        key: 'pickup-${p.id}',
        title: p.title,
        category: EventCategory.school,
        start: s,
        end: e,
        driverId: p.assigneeId,
        pickup: p,
      ));
    }
  }
  for (final d in documents) {
    final day = d.expiresOn;
    if (day == null || !d.remind || day.isBefore(from) || !day.isBefore(to)) continue;
    items.add(CalItem(
      key: 'vault-${d.id}',
      title: '${d.title} expires',
      category: EventCategory.other,
      start: day,
      end: day.add(const Duration(hours: 23, minutes: 59)),
      allDay: true,
      forIds: [if (d.belongsTo != null) d.belongsTo!],
      document: d,
    ));
  }
  items.sort((a, b) {
    if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
    final c = a.start.compareTo(b.start);
    return c != 0 ? c : a.title.compareTo(b.title);
  });
  return items;
}

CalItem _fromEvent(FamilyEvent e, DateTime start, Duration length) => CalItem(
      key: '${e.id}@${start.toIso8601String()}',
      title: e.title,
      category: e.category,
      start: start,
      end: start.add(length),
      allDay: e.allDay,
      location: e.location,
      driverId: e.driverId,
      forIds: e.forIds,
      event: e,
    );

/// CA5 — two plans at the same time with the same driver.
class Clash {
  const Clash(this.first, this.second);
  final CalItem first;
  final CalItem second;
  String get driverId => first.driverId!;
}

List<Clash> driverClashes(List<CalItem> items) {
  final clashes = <Clash>[];
  for (var i = 0; i < items.length; i++) {
    for (var j = i + 1; j < items.length; j++) {
      final a = items[i], b = items[j];
      if (a.driverId != null && a.driverId == b.driverId && a.overlaps(b)) clashes.add(Clash(a, b));
    }
  }
  return clashes;
}

/// Members with nothing else to drive while [item] happens (ignoring [item] itself).
List<String> freeDrivers(CalItem item, List<CalItem> sameDay, List<String> memberIds) => [
      for (final id in memberIds)
        if (!sameDay.any((o) => o.key != item.key && o.driverId == id && o.overlaps(item))) id,
    ];

/// '4:30 PM' style for lists; '16:30' style when [twentyFour].
String clock(DateTime t, {bool twentyFour = false}) {
  if (twentyFour) return '${_two(t.hour)}:${_two(t.minute)}';
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${_two(t.minute)} ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// 'in 2h 10m', 'in 25m', 'now', or null when it's in the past or more than a day away.
String? startsIn(DateTime start, DateTime now) {
  final d = start.difference(now);
  if (d.isNegative) return null;
  if (d.inMinutes < 1) return 'now';
  if (d.inHours >= 24) return null;
  final h = d.inHours, m = d.inMinutes % 60;
  return h == 0 ? 'in ${m}m' : (m == 0 ? 'in ${h}h' : 'in ${h}h ${m}m');
}

const monthNames = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September',
  'October', 'November', 'December'];
const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const weekdayLong = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// 'Friday 20 November'
String longDay(DateTime t) => '${weekdayLong[t.weekday - 1]} ${t.day} ${monthNames[t.month - 1]}';
