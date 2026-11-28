/// Health logic with no Flutter dependency (unit-tested): today's doses, the week view, vaccinations due.
/// Days and times are family wall time (UTC-naive DateTimes, 'HH:MM' strings).
library;

import 'calendar.dart';
import 'models.dart';

enum DoseState { given, skipped, missed, due, upcoming }

class DoseSlot {
  const DoseSlot({required this.medicine, required this.day, required this.time, required this.state, this.log});
  final Medicine medicine;
  final DateTime day;
  final String time;
  final DoseState state;
  final DoseLog? log;

  DateTime get at => day.add(Duration(hours: int.parse(time.substring(0, 2)), minutes: int.parse(time.substring(3, 5))));
  bool get done => state == DoseState.given || state == DoseState.skipped;
}

DoseLog? _logFor(List<DoseLog> logs, String medicineId, DateTime day, String time) {
  for (final l in logs) {
    if (l.medicineId == medicineId && sameDate(l.on, day) && l.time == time) return l;
  }
  return null;
}

/// Every scheduled dose on [day], in time order. "Due" from 30 minutes before until 2 hours after;
/// after that an unmarked dose counts as missed.
List<DoseSlot> dosesOn(DateTime day, List<Medicine> medicines, List<DoseLog> logs, DateTime now) {
  final d = dayOf(day);
  final slots = <DoseSlot>[];
  for (final m in medicines) {
    if (!m.runsOn(d)) continue;
    for (final t in m.times) {
      final log = _logFor(logs, m.id, d, t);
      final at = d.add(Duration(hours: int.parse(t.substring(0, 2)), minutes: int.parse(t.substring(3, 5))));
      final DoseState state;
      if (log != null) {
        state = log.status == DoseStatus.given ? DoseState.given : DoseState.skipped;
      } else if (now.isAfter(at.add(const Duration(hours: 2)))) {
        state = DoseState.missed;
      } else if (!now.isBefore(at.subtract(const Duration(minutes: 30)))) {
        state = DoseState.due;
      } else {
        state = DoseState.upcoming;
      }
      slots.add(DoseSlot(medicine: m, day: d, time: t, state: state, log: log));
    }
  }
  slots.sort((a, b) {
    final c = a.time.compareTo(b.time);
    return c != 0 ? c : a.medicine.name.compareTo(b.medicine.name);
  });
  return slots;
}

/// The next dose that isn't marked yet (today or tomorrow), or null.
DoseSlot? nextDose(Medicine m, List<DoseLog> logs, DateTime now) {
  for (final day in [dayOf(now), dayOf(now).add(const Duration(days: 1))]) {
    for (final s in dosesOn(day, [m], logs, now)) {
      if (!s.done && s.state != DoseState.missed) return s;
    }
  }
  return null;
}

enum DayMark { allGiven, someMissed, none, future, notTaken }

/// HE3 "This week": the last seven days ending today, oldest first.
List<(DateTime, DayMark)> weekMarks(Medicine m, List<DoseLog> logs, DateTime now) {
  final today = dayOf(now);
  return [
    for (var i = 6; i >= 0; i--)
      () {
        final day = today.subtract(Duration(days: i));
        if (!m.runsOn(day) || m.asNeeded) return (day, DayMark.notTaken);
        final slots = dosesOn(day, [m], logs, now);
        if (slots.every((s) => s.state == DoseState.given)) return (day, DayMark.allGiven);
        if (slots.any((s) => s.state == DoseState.missed || s.state == DoseState.skipped)) return (day, DayMark.someMissed);
        return (day, i == 0 ? DayMark.future : DayMark.none);
      }(),
  ];
}

/// '5 of 6 given' counts for the last seven days.
(int given, int total) weekCounts(Medicine m, List<DoseLog> logs, DateTime now) {
  var given = 0, total = 0;
  final today = dayOf(now);
  for (var i = 6; i >= 0; i--) {
    for (final s in dosesOn(today.subtract(Duration(days: i)), [m], logs, now)) {
      if (s.state == DoseState.upcoming || s.state == DoseState.due) continue;
      total++;
      if (s.state == DoseState.given) given++;
    }
  }
  return (given, total);
}

enum VaccineState { done, due, overdue, planned }

VaccineState vaccineState(Vaccination v, DateTime today) {
  final due = v.dueOn;
  if (due == null || (v.givenOn != null && !due.isAfter(v.givenOn!))) return VaccineState.done;
  final days = due.difference(dayOf(today)).inDays;
  if (days < 0) return VaccineState.overdue;
  if (days <= 31) return VaccineState.due;
  return v.givenOn != null ? VaccineState.done : VaccineState.planned;
}

/// '1 drop · 8:00 PM daily', '5 ml · 3× a day', 'As needed'.
String scheduleText(Medicine m) {
  final dose = (m.dose ?? '').trim();
  final when = m.asNeeded
      ? 'as needed'
      : m.times.length == 1
          ? '${clock(DateTime.utc(2000, 1, 1, int.parse(m.times.first.substring(0, 2)), int.parse(m.times.first.substring(3, 5))))} daily'
          : '${m.times.length}× a day';
  return [if (dose.isNotEmpty) dose, when].join(' · ');
}

String timeLabel(String hhmm) =>
    clock(DateTime.utc(2000, 1, 1, int.parse(hhmm.substring(0, 2)), int.parse(hhmm.substring(3, 5))));
