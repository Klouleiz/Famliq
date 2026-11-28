import 'dart:math' as math;

import 'calendar.dart';
import 'models.dart';

/// Pay tracker (PT1–PT16): what the family pays, and when. Famliq only reminds and records —
/// it never moves money. Dates are UTC-naive calendar dates in the family's timezone.

enum PayKind { plan, bill, once }

enum PayCategory { rent, power, water, internet, mobile, school, car, phone, furniture, loan, insurance, visa, other }

/// Filter groups (PT14).
enum PayGroup { home, car, school, utilities, other }

extension PayCategoryInfo on PayCategory {
  String get label => switch (this) {
        PayCategory.rent => 'Rent',
        PayCategory.power => 'Electricity',
        PayCategory.water => 'Water',
        PayCategory.internet => 'Internet',
        PayCategory.mobile => 'Mobile',
        PayCategory.school => 'School',
        PayCategory.car => 'Car',
        PayCategory.phone => 'Phone',
        PayCategory.furniture => 'Furniture',
        PayCategory.loan => 'Loan',
        PayCategory.insurance => 'Insurance',
        PayCategory.visa => 'Visa',
        PayCategory.other => 'Other',
      };

  PayGroup get group => switch (this) {
        PayCategory.rent || PayCategory.furniture => PayGroup.home,
        PayCategory.car => PayGroup.car,
        PayCategory.school => PayGroup.school,
        PayCategory.power || PayCategory.water || PayCategory.internet || PayCategory.mobile || PayCategory.phone =>
          PayGroup.utilities,
        _ => PayGroup.other,
      };
}

String payGroupLabel(PayGroup g) => switch (g) {
      PayGroup.home => 'Home',
      PayGroup.car => 'Car',
      PayGroup.school => 'School',
      PayGroup.utilities => 'Utilities',
      PayGroup.other => 'Other',
    };

String payKindLabel(PayKind k) => switch (k) {
      PayKind.plan => 'Plans',
      PayKind.bill => 'Regular bills',
      PayKind.once => 'One-time',
    };

const planCategories = [PayCategory.car, PayCategory.phone, PayCategory.furniture, PayCategory.loan];
const billCategories = [
  PayCategory.rent, PayCategory.power, PayCategory.internet, PayCategory.mobile,
  PayCategory.school, PayCategory.water, PayCategory.car, PayCategory.other,
];
const onceCategories = [PayCategory.insurance, PayCategory.visa, PayCategory.school, PayCategory.car, PayCategory.other];

class PayItem {
  const PayItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.category,
    required this.amount,
    required this.startOn,
    this.total,
    this.alreadyPaid = 0,
    this.everyMonths,
    this.amountChanges = false,
    this.autoPay = false,
    this.remindDays,
    this.payerId,
    this.reference,
    this.vaultDocId,
    this.notes,
    this.createdBy,
  });

  factory PayItem.fromRow(Map<String, dynamic> row) => PayItem(
        id: row['id'] as String,
        kind: PayKind.values.firstWhere((k) => k.name == row['kind'], orElse: () => PayKind.once),
        title: (row['title'] as String?) ?? '',
        category: PayCategory.values.firstWhere((c) => c.name == row['category'], orElse: () => PayCategory.other),
        amount: _num(row['amount']) ?? 0,
        total: _num(row['total']),
        alreadyPaid: _num(row['already_paid']) ?? 0,
        everyMonths: (row['every_months'] as num?)?.toInt(),
        startOn: _dateOnly(row['start_on']) ?? DateTime.utc(2000),
        amountChanges: row['amount_changes'] == true,
        autoPay: row['auto_pay'] == true,
        remindDays: (row['remind_days'] as num?)?.toInt(),
        payerId: row['payer_id'] as String?,
        reference: row['reference'] as String?,
        vaultDocId: row['vault_doc_id'] as String?,
        notes: row['notes'] as String?,
        createdBy: row['created_by'] as String?,
      );

  final String id;
  final PayKind kind;
  final String title;
  final PayCategory category;

  /// Each payment: the monthly amount of a plan, the (typical) bill, or the one-time amount.
  final double amount;

  /// Plans: the whole amount to pay off, and what was paid before it was added to Famliq.
  final double? total;
  final double alreadyPaid;

  /// Bills: every 1, 3, 6 or 12 months.
  final int? everyMonths;

  /// First payment Famliq tracks (plans and bills), or the one-time due date.
  final DateTime startOn;
  final bool amountChanges;

  /// Paid automatically (direct debit): counts as paid on its due date.
  final bool autoPay;

  /// Days before to remind; null uses the family default.
  final int? remindDays;
  final String? payerId;
  final String? reference;
  final String? vaultDocId;
  final String? notes;
  final String? createdBy;

  /// Day of the month payments fall on (clamped in short months).
  int get day => startOn.day;

  PayItem copyWith({String? id}) => PayItem(
        id: id ?? this.id,
        kind: kind,
        title: title,
        category: category,
        amount: amount,
        startOn: startOn,
        total: total,
        alreadyPaid: alreadyPaid,
        everyMonths: everyMonths,
        amountChanges: amountChanges,
        autoPay: autoPay,
        remindDays: remindDays,
        payerId: payerId,
        reference: reference,
        vaultDocId: vaultDocId,
        notes: notes,
        createdBy: createdBy,
      );
}

class PayRecord {
  const PayRecord({
    required this.id,
    required this.itemId,
    required this.dueOn,
    required this.paidOn,
    required this.amount,
    this.paidBy,
    this.receiptDocId,
    this.createdBy,
  });

  factory PayRecord.fromRow(Map<String, dynamic> row) => PayRecord(
        id: row['id'] as String,
        itemId: row['item_id'] as String,
        dueOn: _dateOnly(row['due_on']) ?? DateTime.utc(2000),
        paidOn: _dateOnly(row['paid_on']) ?? DateTime.utc(2000),
        amount: _num(row['amount']) ?? 0,
        paidBy: row['paid_by'] as String?,
        receiptDocId: row['receipt_doc_id'] as String?,
        createdBy: row['created_by'] as String?,
      );

  final String id;
  final String itemId;
  final DateTime dueOn;
  final DateTime paidOn;
  final double amount;
  final String? paidBy;
  final String? receiptDocId;
  final String? createdBy;
}

class PaySettings {
  const PaySettings({this.currency = 'AED', this.remindDays = 3, this.remindTime = '09:00', this.hiddenFrom = const []});

  factory PaySettings.fromRow(Map<String, dynamic> row) => PaySettings(
        currency: (row['currency'] as String?) ?? 'AED',
        remindDays: (row['remind_days'] as num?)?.toInt() ?? 3,
        remindTime: ((row['remind_time'] as String?) ?? '09:00').substring(0, 5),
        hiddenFrom: [for (final id in (row['hidden_from'] as List?) ?? const []) id as String],
      );

  final String currency;
  final int remindDays;

  /// 'HH:MM'
  final String remindTime;

  /// Adults who don't see the Pay tracker (never the organizer).
  final List<String> hiddenFrom;
}

double? _num(Object? v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);
DateTime? _dateOnly(Object? v) {
  final text = v as String?;
  if (text == null || text.length < 10) return null;
  return parseWall('${text.substring(0, 10)} 00:00');
}

// ── Dates ──────────────────────────────────────────────────────────────────

int daysInMonth(int year, int month) => DateTime.utc(year, month + 1, 0).day;

/// [start] moved [months] months on, on [day] (or the last day of a shorter month).
DateTime addMonths(DateTime start, int months, [int? day]) {
  final index = start.year * 12 + (start.month - 1) + months;
  final y = index ~/ 12, m = index % 12 + 1;
  return DateTime.utc(y, m, math.min(day ?? start.day, daysInMonth(y, m)));
}

int monthsBetween(DateTime a, DateTime b) => (b.year - a.year) * 12 + (b.month - a.month);

// ── One payment that falls due ─────────────────────────────────────────────

enum PayState { paid, late, today, upcoming }

class PayDue {
  const PayDue({required this.item, required this.dueOn, required this.amount, this.record, this.index, this.count});
  final PayItem item;
  final DateTime dueOn;

  /// Expected amount (the last plan payment can be smaller).
  final double amount;
  final PayRecord? record;

  /// Plans: payment number and how many in all.
  final int? index;
  final int? count;

  bool paidAutomatically(DateTime today) => record == null && item.autoPay && !dueOn.isAfter(today);
  bool isPaid(DateTime today) => record != null || paidAutomatically(today);

  PayState state(DateTime today) {
    if (isPaid(today)) return PayState.paid;
    if (dueOn.isBefore(today)) return PayState.late;
    if (sameDate(dueOn, today)) return PayState.today;
    return PayState.upcoming;
  }

  int daysLate(DateTime today) => today.difference(dueOn).inDays;
  double get paidAmount => record?.amount ?? amount;
  String get key => '${item.id}@${dueOn.toIso8601String().substring(0, 10)}';
}

/// Scheduled plan payments: what is left after "already paid", every month from startOn.
List<PayDue> _planSchedule(PayItem item, Map<DateTime, PayRecord> paid) {
  final total = item.total ?? 0;
  if (item.amount <= 0 || total <= 0) return const [];
  final remaining = total - item.alreadyPaid;
  if (remaining <= 0.004) return const [];
  final before = (item.alreadyPaid / item.amount + 1e-9).floor();
  final count = math.min(600, math.max(1, (remaining / item.amount - 1e-9).ceil()));
  final out = <PayDue>[];
  for (var k = 0; k < count; k++) {
    final due = addMonths(item.startOn, k, item.day);
    final amount = math.min(item.amount, _round(remaining - k * item.amount));
    out.add(PayDue(item: item, dueOn: due, amount: amount, record: paid[due], index: before + k + 1, count: before + count));
  }
  return out;
}

double _round(double v) => (v * 100).roundToDouble() / 100;

Map<String, Map<DateTime, PayRecord>> _recordsByItem(List<PayRecord> records) {
  final map = <String, Map<DateTime, PayRecord>>{};
  for (final r in records) {
    (map[r.itemId] ??= {})[r.dueOn] = r;
  }
  return map;
}

/// Every payment due between [from] and [to] (inclusive), soonest first.
/// Plan payments after a plan is paid off are left out.
List<PayDue> payDues(List<PayItem> items, List<PayRecord> records, DateTime from, DateTime to) {
  final byItem = _recordsByItem(records);
  final out = <PayDue>[];
  for (final item in items) {
    final paid = byItem[item.id] ?? const {};
    switch (item.kind) {
      case PayKind.once:
        if (!item.startOn.isBefore(from) && !item.startOn.isAfter(to)) {
          out.add(PayDue(item: item, dueOn: item.startOn, amount: item.amount, record: paid[item.startOn]));
        }
      case PayKind.plan:
        final left = planLeft(item, records);
        for (final d in _planSchedule(item, paid)) {
          if (d.dueOn.isBefore(from) || d.dueOn.isAfter(to)) continue;
          if (d.record == null && left <= 0.004) continue;
          out.add(d);
        }
      case PayKind.bill:
        final every = item.everyMonths ?? 1;
        var k = math.max(0, (monthsBetween(item.startOn, from) ~/ every) - 1);
        while (true) {
          final due = addMonths(item.startOn, k * every, item.day);
          if (due.isAfter(to)) break;
          if (!due.isBefore(from)) out.add(PayDue(item: item, dueOn: due, amount: item.amount, record: paid[due]));
          k++;
          if (k > 2400) break;
        }
    }
  }
  out.sort((a, b) {
    final c = a.dueOn.compareTo(b.dueOn);
    return c != 0 ? c : a.item.title.toLowerCase().compareTo(b.item.title.toLowerCase());
  });
  return out;
}

/// The one payment of [item] due on [dueOn], if it is part of its schedule.
PayDue? payDueOn(PayItem item, List<PayRecord> records, DateTime dueOn) {
  final list = payDues([item], records, dueOn, dueOn);
  return list.isEmpty ? null : list.first;
}

// ── Plans ──────────────────────────────────────────────────────────────────

double planPaid(PayItem item, List<PayRecord> records) =>
    item.alreadyPaid + records.where((r) => r.itemId == item.id).fold<double>(0, (s, r) => s + r.amount);

double planLeft(PayItem item, List<PayRecord> records) => math.max(0, _round((item.total ?? 0) - planPaid(item, records)));

class PlanProgress {
  const PlanProgress({
    required this.paid,
    required this.left,
    required this.fraction,
    required this.count,
    required this.paidCount,
    required this.leftCount,
    this.next,
    this.lastDue,
  });
  final double paid;
  final double left;
  final double fraction;
  final int count;
  final int paidCount;
  final int leftCount;
  final PayDue? next;
  final DateTime? lastDue;
  bool get done => left <= 0.004;
}

PlanProgress planProgress(PayItem item, List<PayRecord> records) {
  final byDue = _recordsByItem(records)[item.id] ?? const {};
  final schedule = _planSchedule(item, byDue);
  final paid = planPaid(item, records);
  final left = planLeft(item, records);
  final total = item.total ?? 0;
  final open = left <= 0.004 ? const <PayDue>[] : schedule.where((d) => d.record == null).toList();
  final before = schedule.isEmpty ? 0 : schedule.first.index! - 1;
  final recorded = records.where((r) => r.itemId == item.id).length;
  return PlanProgress(
    paid: paid,
    left: left,
    fraction: total <= 0 ? 0 : (paid / total).clamp(0, 1).toDouble(),
    count: schedule.isEmpty ? before : schedule.first.count!,
    paidCount: before + recorded,
    leftCount: open.length,
    next: open.isEmpty ? null : open.first,
    lastDue: open.isEmpty ? (schedule.isEmpty ? null : schedule.last.dueOn) : open.last.dueOn,
  );
}

/// What a new plan works out to (PT3 summary), before it is saved.
({int left, DateTime? last}) planPreview({required double total, required double alreadyPaid, required double monthly, required DateTime first}) {
  final remaining = total - alreadyPaid;
  if (monthly <= 0 || remaining <= 0) return (left: 0, last: null);
  final count = (remaining / monthly - 1e-9).ceil();
  if (count > 600) return (left: count, last: null);
  return (left: count, last: addMonths(first, count - 1, first.day));
}

// ── Summaries ─────────────────────────────────────────────────────────────

/// How far back unpaid payments count as late.
const lateWindowDays = 365;

class PaySummary {
  const PaySummary({
    required this.next30,
    required this.paidThisMonth,
    required this.stillThisMonth,
    required this.late,
    required this.upcoming,
  });

  /// Unpaid (including late) due in the next 30 days.
  final double next30;
  final double paidThisMonth;

  /// Unpaid and due by the end of this month (late ones included).
  final double stillThisMonth;
  final List<PayDue> late;

  /// Not yet paid, due from today on (next 60 days).
  final List<PayDue> upcoming;
}

PaySummary paySummary(List<PayItem> items, List<PayRecord> records, DateTime today) {
  final dues = payDues(items, records, today.subtract(const Duration(days: lateWindowDays)), today.add(const Duration(days: 60)));
  final monthEnd = DateTime.utc(today.year, today.month + 1, 0);
  final in30 = today.add(const Duration(days: 30));
  final late = <PayDue>[], upcoming = <PayDue>[];
  var next30 = 0.0, still = 0.0;
  for (final d in dues) {
    final s = d.state(today);
    if (s == PayState.paid) continue;
    if (s == PayState.late) late.add(d);
    if (s != PayState.late) upcoming.add(d);
    if (!d.dueOn.isAfter(in30)) next30 += d.amount;
    if (!d.dueOn.isAfter(monthEnd)) still += d.amount;
  }
  final paid = paidBetween(items, records, DateTime.utc(today.year, today.month, 1), today);
  late.sort((a, b) => a.dueOn.compareTo(b.dueOn));
  return PaySummary(
    next30: _round(next30),
    paidThisMonth: _round(paid.fold(0.0, (s, p) => s + p.amount)),
    stillThisMonth: _round(still),
    late: late,
    upcoming: upcoming,
  );
}

/// A payment that was made: recorded, or an automatic one on its due date.
class PaidEntry {
  const PaidEntry({required this.item, required this.paidOn, required this.amount, required this.dueOn, this.record});
  final PayItem item;
  final DateTime paidOn;
  final DateTime dueOn;
  final double amount;
  final PayRecord? record;
  bool get automatic => record == null;
}

/// Payments made between [from] and [to] (inclusive), newest first. Automatic ones count on their due date.
List<PaidEntry> paidBetween(List<PayItem> items, List<PayRecord> records, DateTime from, DateTime to) {
  final byId = {for (final i in items) i.id: i};
  final out = <PaidEntry>[
    for (final r in records)
      if (byId[r.itemId] != null && !r.paidOn.isBefore(from) && !r.paidOn.isAfter(to))
        PaidEntry(item: byId[r.itemId]!, paidOn: r.paidOn, dueOn: r.dueOn, amount: r.amount, record: r),
  ];
  final autos = items.where((i) => i.autoPay).toList();
  if (autos.isNotEmpty) {
    for (final d in payDues(autos, records, from, to)) {
      if (d.paidAutomatically(to)) {
        out.add(PaidEntry(item: d.item, paidOn: d.dueOn, dueOn: d.dueOn, amount: d.amount));
      }
    }
  }
  out.sort((a, b) {
    final c = b.paidOn.compareTo(a.paidOn);
    return c != 0 ? c : a.item.title.compareTo(b.item.title);
  });
  return out;
}

/// PT8 — totals for each of the next 12 months, starting with this one (paid + still to pay).
List<({DateTime month, double total, List<PayDue> dues})> nextTwelveMonths(
    List<PayItem> items, List<PayRecord> records, DateTime today) {
  final first = DateTime.utc(today.year, today.month, 1);
  final dues = payDues(items, records, first, DateTime.utc(today.year, today.month + 12, 0));
  return [
    for (var i = 0; i < 12; i++)
      () {
        final m = addMonths(first, i, 1);
        final list = dues.where((d) => d.dueOn.year == m.year && d.dueOn.month == m.month).toList();
        final total = list.fold<double>(0, (s, d) => s + d.paidAmount);
        return (month: m, total: _round(total), dues: list);
      }(),
  ];
}

/// "March and August are heavy — School fees land then." (null when no month stands out)
String? heavyMonthsNote(List<({DateTime month, double total, List<PayDue> dues})> months) {
  final totals = [for (final m in months) m.total]..sort();
  if (totals.isEmpty || totals.last <= 0) return null;
  final median = totals[totals.length ~/ 2];
  final heavy = months.where((m) => m.total > median * 1.4 && m.total - median > 500).toList();
  if (heavy.isEmpty || heavy.length > 4) return null;
  // What makes them heavy: the item that only lands in heavy months, with the biggest amount.
  final heavyItems = <String, double>{};
  for (final m in heavy) {
    for (final d in m.dues) {
      heavyItems[d.item.title] = (heavyItems[d.item.title] ?? 0) + d.amount;
    }
  }
  final usual = {for (final m in months.where((m) => !heavy.contains(m))) for (final d in m.dues) d.item.title};
  final drivers = heavyItems.entries.where((e) => !usual.contains(e.key)).toList()..sort((a, b) => b.value.compareTo(a.value));
  final names = [for (final m in heavy) monthNames[m.month.month - 1]];
  final when = names.length == 1 ? names.first : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
  final verb = names.length == 1 ? 'is' : 'are';
  if (drivers.isEmpty) return '$when $verb heavy months.';
  return '$when $verb heavy — ${drivers.first.key} ${names.length == 1 ? 'lands' : 'land'} then.';
}

// ── Filters (PT14) ─────────────────────────────────────────────────────────

class PayFilter {
  const PayFilter({this.kinds = const {}, this.payers = const {}, this.groups = const {}});
  final Set<PayKind> kinds;
  final Set<String> payers;
  final Set<PayGroup> groups;
  bool get isEmpty => kinds.isEmpty && payers.isEmpty && groups.isEmpty;
  int get count => kinds.length + payers.length + groups.length;

  bool matches(PayItem i) =>
      (kinds.isEmpty || kinds.contains(i.kind)) &&
      (payers.isEmpty || (i.payerId != null && payers.contains(i.payerId))) &&
      (groups.isEmpty || groups.contains(i.category.group));
}

// ── Text ──────────────────────────────────────────────────────────────────

/// 24650 → "24,650"; 389.5 → "389.50".
String money(double v) {
  final negative = v < 0;
  final cents = (v.abs() * 100).round();
  final whole = cents ~/ 100, frac = cents % 100;
  final digits = whole.toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
    buf.write(digits[i]);
  }
  final text = frac == 0 ? buf.toString() : '$buf.${frac.toString().padLeft(2, '0')}';
  return negative ? '-$text' : text;
}

/// "1,850", "1850.5", " 640 " → number; null when it isn't one.
double? parseMoney(String text) {
  final cleaned = text.replaceAll(RegExp(r'[,\s]'), '').replaceAll(RegExp(r'[A-Za-z]'), '');
  if (cleaned.isEmpty) return null;
  final v = double.tryParse(cleaned);
  if (v == null || v.isNaN || v.isInfinite) return null;
  return _round(v);
}

String ordinal(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  return switch (n % 10) { 1 => '${n}st', 2 => '${n}nd', 3 => '${n}rd', _ => '${n}th' };
}

String shortDay(DateTime d) => '${weekdayShort[d.weekday - 1]} ${d.day} ${monthNames[d.month - 1].substring(0, 3)}';
String dayMonth(DateTime d) => '${d.day} ${monthNames[d.month - 1].substring(0, 3)}';
String dayMonthYear(DateTime d) => '${d.day} ${monthNames[d.month - 1].substring(0, 3)} ${d.year}';
String monthYear(DateTime d) => '${monthNames[d.month - 1].substring(0, 3)} ${d.year}';

String repeatText(PayItem i) => switch (i.kind) {
      PayKind.once => 'Once on ${dayMonthYear(i.startOn)}',
      PayKind.plan => 'Monthly on the ${ordinal(i.day)}',
      PayKind.bill => switch (i.everyMonths ?? 1) {
          1 => 'Monthly on the ${ordinal(i.day)}',
          12 => 'Yearly on ${dayMonth(i.startOn)}',
          final n => 'Every $n months from ${dayMonth(i.startOn)}',
        },
    };

String everyLabel(int months) => switch (months) { 1 => 'Monthly', 3 => 'Every 3 months', 6 => 'Every 6 months', _ => 'Yearly' };

String remindLabel(int days) => switch (days) {
      0 => 'On the day',
      1 => '1 day before',
      7 => '1 week before',
      14 => '2 weeks before',
      _ => '$days days before',
    };

/// "2 days late", "Due today", "Due tomorrow", "In 5 days", "Paid".
String dueLabel(PayDue d, DateTime today) => switch (d.state(today)) {
      PayState.paid => d.paidAutomatically(today) ? 'Paid automatically' : 'Paid',
      PayState.late => d.daysLate(today) == 1 ? '1 day late' : '${d.daysLate(today)} days late',
      PayState.today => 'Due today',
      PayState.upcoming => d.dueOn.difference(today).inDays == 1 ? 'Due tomorrow' : 'In ${d.dueOn.difference(today).inDays} days',
    };

/// CSV for "Export to spreadsheet" (PT10) and a plan's history (PT15).
String payCsv(List<PaidEntry> paid, List<PayDue> upcoming, String Function(String? id) nameOf, String currency) {
  String q(String s) => s.contains(RegExp(r'[",\n]')) ? '"${s.replaceAll('"', '""')}"' : s;
  String d(DateTime t) => t.toIso8601String().substring(0, 10);
  final rows = <String>['Status,Name,Category,Due,Paid on,Amount ($currency),Who pays / paid'];
  for (final p in paid) {
    rows.add([
      'Paid', q(p.item.title), p.item.category.label, d(p.dueOn), d(p.paidOn), p.amount.toStringAsFixed(2),
      q(p.automatic ? 'Automatic' : nameOf(p.record?.paidBy)),
    ].join(','));
  }
  for (final u in upcoming) {
    rows.add(['To pay', q(u.item.title), u.item.category.label, d(u.dueOn), '', u.amount.toStringAsFixed(2), q(nameOf(u.item.payerId))]
        .join(','));
  }
  return '${rows.join('\n')}\n';
}
