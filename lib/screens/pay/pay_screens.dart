import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/calendar.dart';
import '../../data/pay.dart';
import '../../state/app_settings.dart';
import '../../state/family_controller.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/people.dart';
import 'pay_detail.dart';
import 'pay_forms.dart';
import 'pay_widgets.dart';

/// PT1 / PT9 / PT13 — Pay tracker: Upcoming, Plans, Paid. PT11 when empty.
class PayTrackerScreen extends StatefulWidget {
  const PayTrackerScreen({super.key, required this.family, this.initialTab = 0});
  final FamilyController family;
  final int initialTab;

  @override
  State<PayTrackerScreen> createState() => _PayTrackerScreenState();
}

class _PayTrackerScreenState extends State<PayTrackerScreen> {
  late int _tab = widget.initialTab;
  PayFilter _filter = const PayFilter();
  FamilyController get f => widget.family;

  Future<void> _openFilter() async {
    final picked = await showModalBottomSheet<PayFilter>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _FilterSheet(family: f, initial: _filter),
    );
    if (picked != null && mounted) setState(() => _filter = picked);
  }

  void _openSettings() =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PaySettingsScreen(family: f)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: f,
        builder: (context, _) {
          if (!f.canSeePay) {
            return Scaffold(
              appBar: const SubPageBar(title: 'Pay tracker'),
              body: PageBody(children: [
                const SizedBox(height: 60),
                const Center(child: IconBadge(Icons.lock_outline_rounded, color: FamliqColors.muted, size: 96)),
                const SizedBox(height: 20),
                Text('The organizer keeps the Pay tracker private',
                    textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Text('Ask ${f.nameFor(f.family.ownerId)} to turn it on for you in Pay tracker settings.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ]),
            );
          }
          if (f.payItems.isEmpty) return _empty(context);
          final items = f.payItems.where(_filter.matches).toList();
          final tabBody = switch (_tab) {
            0 => _upcoming(context, items),
            1 => _plans(context, items),
            _ => _paid(context, items),
          };
          return Scaffold(
            appBar: SubPageBar(
              title: 'Pay tracker',
              action: Row(mainAxisSize: MainAxisSize.min, children: [
                RoundIconButton(
                  icon: Icons.filter_list_rounded,
                  tooltip: 'Filter',
                  badge: _filter.count,
                  onPressed: _openFilter,
                ),
                const SizedBox(width: 10),
                RoundIconButton(icon: Icons.settings_outlined, tooltip: 'Settings', onPressed: _openSettings),
              ]),
            ),
            floatingActionButton: FloatingActionButton(
              tooltip: 'Add a payment',
              onPressed: () => startAddPayment(context, f),
              shape: const CircleBorder(),
              child: const Icon(Icons.add_rounded, size: 30),
            ),
            body: RefreshIndicator(
              onRefresh: f.load,
              child: PageBody(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 110),
                children: [
                  if (_tab == 0) ..._upcomingTop(context, items),
                  Segmented(
                    labels: const ['Upcoming', 'Plans', 'Paid'],
                    index: _tab,
                    onChanged: (i) => setState(() => _tab = i),
                  ),
                  if (!_filter.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Row(children: [
                        Expanded(
                          child: Text('Filtered · ${items.length} of ${f.payItems.length}',
                              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                        ),
                        TextButton(onPressed: () => setState(() => _filter = const PayFilter()), child: const Text('Clear')),
                      ]),
                    ),
                  ...tabBody,
                ],
              ),
            ),
          );
        },
      );

  // ── PT11 ──
  Widget _empty(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: SubPageBar(
        title: 'Pay tracker',
        action: RoundIconButton(icon: Icons.settings_outlined, tooltip: 'Settings', onPressed: _openSettings),
      ),
      body: PageBody(children: [
        const SizedBox(height: 40),
        const Center(child: IconBadge(Icons.account_balance_wallet_outlined, color: FamliqColors.warning, size: 112)),
        const SizedBox(height: 24),
        Text('Never miss a payment', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 10),
        Text(
          'Track rent, bills and installments. Famliq reminds whoever pays — it never touches your money.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, height: 1.45, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: () => startAddPayment(context, f),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add first payment'),
        ),
        const SizedBox(height: 40),
        MenuGroup(children: [
          MenuRow(
            icon: Icons.bar_chart_rounded,
            title: 'Paying something off',
            subtitle: 'Car, phone, loan',
            onTap: () => openPayEditor(context, f, kind: PayKind.plan),
          ),
          MenuRow(
            icon: Icons.repeat_rounded,
            color: FamliqColors.success,
            title: 'A regular bill',
            subtitle: 'Rent, electricity, internet',
            onTap: () => openPayEditor(context, f, kind: PayKind.bill),
          ),
        ]),
      ]),
    );
  }

  // ── PT1 ──
  List<Widget> _upcomingTop(BuildContext context, List<PayItem> items) {
    final scheme = Theme.of(context).colorScheme;
    final s = paySummary(items, f.payRecords, f.familyToday());
    Widget tile(String label, double v, Color? color) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
              const SizedBox(height: 2),
              Text(money(v), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: color ?? scheme.onSurface)),
            ]),
          ),
        );
    return [
      SoftCard(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PayYearScreen(family: f, filter: _filter))),
        padding: const EdgeInsets.all(18),
        child: Column(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Next 30 days', style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                MoneyText(s.next30, currency: f.currency, size: 38),
              ]),
            ),
            const IconBadge(Icons.account_balance_wallet_outlined, color: FamliqColors.warning, size: 52),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            tile('Paid this month', s.paidThisMonth, FamliqColors.success),
            const SizedBox(width: 10),
            tile('Still to pay', s.stillThisMonth, null),
          ]),
        ]),
      ),
      for (final d in s.late) ...[const SizedBox(height: 12), LateBanner(family: f, due: d)],
      const SizedBox(height: 16),
    ];
  }

  List<Widget> _upcoming(BuildContext context, List<PayItem> items) {
    final today = f.familyToday();
    final s = paySummary(items, f.payRecords, today);
    final weekEnd = today.add(const Duration(days: 6));
    final groups = <String, List<PayDue>>{};
    for (final d in s.upcoming) {
      final key = !d.dueOn.isAfter(weekEnd)
          ? 'This week'
          : (d.dueOn.month == today.month && d.dueOn.year == today.year)
              ? 'Later this month'
              : monthNames[d.dueOn.month - 1];
      (groups[key] ??= []).add(d);
    }
    if (groups.isEmpty) {
      return [
        const SizedBox(height: 16),
        const SoftCard(
          padding: EdgeInsets.all(18),
          child: Text('Nothing due in the next two months.', style: TextStyle(fontSize: 15)),
        ),
      ];
    }
    return [
      for (final e in groups.entries) ...[
        GroupHeading(e.key),
        _list([for (final d in e.value) PayDueRow(family: f, due: d)]),
      ],
    ];
  }

  // ── PT9 ──
  List<Widget> _plans(BuildContext context, List<PayItem> items) {
    final scheme = Theme.of(context).colorScheme;
    final today = f.familyToday();
    final plans = items.where((i) => i.kind == PayKind.plan).toList();
    final progress = {for (final p in plans) p.id: planProgress(p, f.recordsOf(p.id))};
    final active = plans.where((p) => !progress[p.id]!.done).toList()
      ..sort((a, b) => (progress[a.id]!.next?.dueOn ?? today).compareTo(progress[b.id]!.next?.dueOn ?? today));
    final done = plans.where((p) => progress[p.id]!.done).toList();
    final left = active.fold<double>(0, (s, p) => s + progress[p.id]!.left);
    final monthly = active.fold<double>(0, (s, p) => s + p.amount);
    final bills = items.where((i) => i.kind == PayKind.bill).toList()..sort((a, b) => a.title.compareTo(b.title));
    final once = payDues(items.where((i) => i.kind == PayKind.once).toList(), f.payRecords, DateTime.utc(2000), DateTime.utc(2100))
        .where((d) => !d.isPaid(today))
        .toList();
    return [
      const SizedBox(height: 16),
      if (plans.isNotEmpty) ...[
        SoftCard(
          padding: const EdgeInsets.all(18),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Left on all plans', style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                MoneyText(left, currency: f.currency, size: 36),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('Monthly', style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
              Text(money(monthly), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            ]),
          ]),
        ),
        for (final p in active) ...[const SizedBox(height: 12), PlanCard(family: f, item: p)],
        if (done.isNotEmpty) ...[
          const GroupHeading('Paid off'),
          for (final p in done) ...[PlanCard(family: f, item: p), const SizedBox(height: 12)],
        ],
      ] else
        SoftCard(
          onTap: () => openPayEditor(context, f, kind: PayKind.plan),
          padding: const EdgeInsets.all(18),
          child: const Row(children: [
            IconBadge(Icons.bar_chart_rounded, size: 48),
            SizedBox(width: 14),
            Expanded(child: Text('No plans yet. Add a car, phone or loan you’re paying off.', style: TextStyle(fontSize: 15))),
          ]),
        ),
      if (bills.isNotEmpty) ...[
        const GroupHeading('Regular bills'),
        _list([
          for (final b in bills)
            _ItemRow(
              family: f,
              item: b,
              subtitle: [repeatText(b), if (payerText(f, b).isNotEmpty) payerText(f, b)].join(' · '),
            ),
        ]),
      ],
      if (once.isNotEmpty) ...[
        const GroupHeading('One-time'),
        _list([for (final d in once) PayDueRow(family: f, due: d)]),
      ],
    ];
  }

  // ── PT13 ──
  List<Widget> _paid(BuildContext context, List<PayItem> items) {
    final scheme = Theme.of(context).colorScheme;
    final today = f.familyToday();
    final from = addMonths(DateTime.utc(today.year, today.month, 1), -11, 1);
    final paid = paidBetween(items, f.payRecords, from, today);
    final thisMonth = paid.where((e) => e.paidOn.year == today.year && e.paidOn.month == today.month);
    final total = thisMonth.fold<double>(0, (s, e) => s + e.amount);
    final groups = <String, List<PaidEntry>>{};
    for (final e in paid) {
      final key = e.paidOn.year == today.year ? monthNames[e.paidOn.month - 1] : '${monthNames[e.paidOn.month - 1]} ${e.paidOn.year}';
      (groups[key] ??= []).add(e);
    }
    return [
      const SizedBox(height: 16),
      SoftCard(
        padding: const EdgeInsets.all(18),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Paid in ${monthNames[today.month - 1]}', style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
              MoneyText(total, currency: f.currency, size: 36),
            ]),
          ),
          const IconBadge(Icons.check_rounded, color: FamliqColors.success, size: 56),
        ]),
      ),
      if (groups.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 16),
          child: SoftCard(
            padding: EdgeInsets.all(18),
            child: Text('Nothing marked paid yet. Payments you mark show here.', style: TextStyle(fontSize: 15)),
          ),
        ),
      for (final e in groups.entries) ...[
        GroupHeading(e.key),
        _list([for (final p in e.value) PaidRow(family: f, entry: p)]),
      ],
    ];
  }

  Widget _list(List<Widget> rows) => SoftCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(indent: 76, endIndent: 18),
            rows[i],
          ],
        ]),
      );
}

/// A bill in the Plans tab: name, how often, amount; opens its next payment.
class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.family, required this.item, required this.subtitle});
  final FamilyController family;
  final PayItem item;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final today = family.familyToday();
    final next = payDues([item], family.payRecords, today.subtract(const Duration(days: lateWindowDays)),
            today.add(const Duration(days: 400)))
        .where((d) => !d.isPaid(today))
        .firstOrNull;
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => next == null
            ? PayHistoryScreen(family: family, itemId: item.id)
            : PaymentDetailScreen(family: family, itemId: item.id, dueOn: next.dueOn),
      )),
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(children: [
          IconBadge(payIcon(item.category), color: payColor(item.category), size: 46),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
            ]),
          ),
          const SizedBox(width: 10),
          MoneyText(item.amount, currency: family.currency, approx: item.amountChanges),
        ]),
      ),
    );
  }
}

/// PT14 — Filter payments.
class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.family, required this.initial});
  final FamilyController family;
  final PayFilter initial;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late final _kinds = {...widget.initial.kinds};
  late final _payers = {...widget.initial.payers};
  late final _groups = {...widget.initial.groups};
  FamilyController get f => widget.family;

  PayFilter get _filter => PayFilter(kinds: _kinds, payers: _payers, groups: _groups);

  Widget _chip(String label, bool on, VoidCallback onTap, {Widget? avatar}) {
    final scheme = Theme.of(context).colorScheme;
    return FilterChip(
      avatar: avatar,
      label: Text(label),
      selected: on,
      showCheckmark: false,
      selectedColor: scheme.secondaryContainer,
      side: BorderSide(color: on ? scheme.primary : scheme.outlineVariant),
      onSelected: (_) => setState(onTap),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final today = f.familyToday();
    final summary = paySummary(f.payItems.where(_filter.matches).toList(), f.payRecords, today);
    final count = summary.late.length + summary.upcoming.length;
    Widget heading(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
          child: Text(t, style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
        );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('Filter payments', style: Theme.of(context).textTheme.titleLarge)),
            TextButton(
              onPressed: () => setState(() {
                _kinds.clear();
                _payers.clear();
                _groups.clear();
              }),
              child: const Text('Reset'),
            ),
          ]),
          heading('Type'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in PayKind.values)
              _chip(payKindLabel(k), _kinds.contains(k), () => _kinds.contains(k) ? _kinds.remove(k) : _kinds.add(k)),
          ]),
          heading('Who pays'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in f.payPeople)
              _chip(p.name, _payers.contains(p.id), () => _payers.contains(p.id) ? _payers.remove(p.id) : _payers.add(p.id),
                  avatar: Icon(Icons.person_rounded, size: 18, color: personColor(f, p.id))),
          ]),
          heading('Category'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final g in PayGroup.values)
              _chip(payGroupLabel(g), _groups.contains(g), () => _groups.contains(g) ? _groups.remove(g) : _groups.add(g)),
          ]),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_filter),
            child: Text('Show $count ${count == 1 ? 'payment' : 'payments'}'),
          ),
        ]),
      ),
    );
  }
}

/// PT8 — Next 12 months.
class PayYearScreen extends StatefulWidget {
  const PayYearScreen({super.key, required this.family, this.filter = const PayFilter()});
  final FamilyController family;
  final PayFilter filter;

  @override
  State<PayYearScreen> createState() => _PayYearScreenState();
}

class _PayYearScreenState extends State<PayYearScreen> {
  int _selected = 0;
  FamilyController get f => widget.family;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SubPageBar(title: 'Next 12 months'),
        body: ListenableBuilder(
          listenable: f,
          builder: (context, _) {
            final scheme = Theme.of(context).colorScheme;
            final items = f.payItems.where(widget.filter.matches).toList();
            final months = nextTwelveMonths(items, f.payRecords, f.familyToday());
            final sel = months[_selected];
            final max = months.fold<double>(0, (m, x) => x.total > m ? x.total : m);
            final note = heavyMonthsNote(months);
            final school = sel.dues.any((d) => d.item.category == PayCategory.school);
            return PageBody(children: [
              SoftCard(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${monthNames[sel.month.month - 1]} ${sel.month.year}',
                            style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                        MoneyText(sel.total, currency: f.currency, size: 36),
                      ]),
                    ),
                    if (school) const StatusPill('School term', color: FamliqColors.teal),
                  ]),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 150,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      for (var i = 0; i < months.length; i++)
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => setState(() => _selected = i),
                            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                              Container(
                                height: max <= 0 ? 6 : 6 + 112 * (months[i].total / max),
                                margin: const EdgeInsets.symmetric(horizontal: 3),
                                decoration: BoxDecoration(
                                  color: i == _selected ? FamliqColors.accent : FamliqColors.accent.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(monthNames[months[i].month.month - 1].substring(0, 3),
                                  maxLines: 1,
                                  overflow: TextOverflow.clip,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: i == _selected ? FontWeight.w700 : FontWeight.w400,
                                    color: i == _selected ? scheme.onSurface : scheme.onSurfaceVariant,
                                  )),
                            ]),
                          ),
                        ),
                    ]),
                  ),
                ]),
              ),
              if (note != null) ...[
                const SizedBox(height: 12),
                SoftCard(
                  color: FamliqColors.accentSoft.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.12 : 1),
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    const FamliqMark(size: 34),
                    const SizedBox(width: 12),
                    Expanded(child: Text(note, style: const TextStyle(fontSize: 15, height: 1.35))),
                  ]),
                ),
              ],
              GroupHeading(monthNames[sel.month.month - 1],
                  trailing: Text('${sel.dues.length} ${sel.dues.length == 1 ? 'payment' : 'payments'}',
                      style: const TextStyle(color: FamliqColors.accentText, fontWeight: FontWeight.w600))),
              if (sel.dues.isEmpty)
                const SoftCard(padding: EdgeInsets.all(18), child: Text('Nothing due this month.', style: TextStyle(fontSize: 15)))
              else
                SoftCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    for (var i = 0; i < sel.dues.length; i++) ...[
                      if (i > 0) const Divider(indent: 76, endIndent: 18),
                      PayDueRow(family: f, due: sel.dues[i]),
                    ],
                  ]),
                ),
            ]);
          },
        ),
      );
}

/// PT10 — Pay tracker settings. The organizer changes them; others can see them.
class PaySettingsScreen extends StatefulWidget {
  const PaySettingsScreen({super.key, required this.family});
  final FamilyController family;

  @override
  State<PaySettingsScreen> createState() => _PaySettingsScreenState();
}

class _PaySettingsScreenState extends State<PaySettingsScreen> {
  bool _busy = false;
  FamilyController get f => widget.family;

  static const _currencies = ['AED', 'SAR', 'QAR', 'KWD', 'BHD', 'OMR', 'USD', 'EUR', 'GBP', 'INR', 'PHP', 'PKR'];

  Future<void> _save(PaySettings s) async {
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.savePaySettings(s));
    if (ok && mounted) showMessage(context, 'Saved.');
  }

  PaySettings _with({String? currency, int? remindDays, String? remindTime, List<String>? hiddenFrom}) {
    final s = f.paySettings;
    return PaySettings(
      currency: currency ?? s.currency,
      remindDays: remindDays ?? s.remindDays,
      remindTime: remindTime ?? s.remindTime,
      hiddenFrom: hiddenFrom ?? s.hiddenFrom,
    );
  }

  Future<T?> _choose<T>(String title, List<(T, String)> options, T current) => showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        builder: (sheet) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(sheet).size.height * 0.7),
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(22, 0, 22, 18), children: [
              Text(title, style: Theme.of(sheet).textTheme.titleLarge),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (value, label) in options)
                  ChoiceChip(
                    label: Text(label),
                    selected: value == current,
                    showCheckmark: false,
                    onSelected: (_) => Navigator.of(sheet).pop(value),
                  ),
              ]),
            ]),
          ),
        ),
      );

  Future<void> _export() async {
    final today = f.familyToday();
    final paid = paidBetween(f.payItems, f.payRecords, addMonths(today, -12), today);
    final next = payDues(f.payItems, f.payRecords, today.subtract(const Duration(days: lateWindowDays)),
            today.add(const Duration(days: 365)))
        .where((d) => !d.isPaid(today))
        .toList();
    final csv = payCsv(paid, next, (id) => id == null ? '' : f.nameFor(id), f.currency);
    const name = 'famliq-payments.csv';
    await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(utf8.encode(csv), mimeType: 'text/csv', name: name)],
      fileNameOverrides: const [name],
      subject: '${f.family.name} — payments',
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SubPageBar(title: 'Pay tracker settings'),
        body: ListenableBuilder(
          listenable: f,
          builder: (context, _) {
            final scheme = Theme.of(context).colorScheme;
            final s = f.paySettings;
            final owner = f.isOwner && !_busy;
            final members = f.data?.members ?? const [];
            return PageBody(children: [
              MenuGroup(children: [
                MenuRow(
                  icon: Icons.language_rounded,
                  color: FamliqColors.info,
                  title: 'Currency',
                  value: s.currency,
                  onTap: !owner
                      ? null
                      : () async {
                          final c = await _choose('Currency', [for (final c in _currencies) (c, c)], s.currency);
                          if (c != null && c != s.currency) await _save(_with(currency: c));
                        },
                ),
                MenuRow(
                  icon: Icons.notifications_none_rounded,
                  color: FamliqColors.accent,
                  title: 'Reminder',
                  value: remindLabel(s.remindDays),
                  onTap: !owner
                      ? null
                      : () async {
                          final d = await _choose('Default reminder', [for (final d in const [0, 1, 2, 3, 5, 7, 14]) (d, remindLabel(d))],
                              s.remindDays);
                          if (d != null && d != s.remindDays) await _save(_with(remindDays: d));
                        },
                ),
                MenuRow(
                  icon: Icons.schedule_rounded,
                  color: FamliqColors.warning,
                  title: 'Remind at',
                  value: _time(s.remindTime),
                  onTap: !owner
                      ? null
                      : () async {
                          final parts = s.remindTime.split(':');
                          final t = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay(hour: int.tryParse(parts[0]) ?? 9, minute: int.tryParse(parts[1]) ?? 0),
                          );
                          if (t != null) {
                            await _save(_with(remindTime: '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}'));
                          }
                        },
                ),
              ]),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 0),
                child: Text(
                  'Reminders show on Home and in Notifications for whoever pays. Phone notifications are coming soon.',
                  style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                ),
              ),
              GroupHeading('Who can see'),
              MenuGroup(children: [
                for (final m in members)
                  MenuRow(
                    icon: Icons.person_rounded,
                    color: personColor(f, m.userId),
                    title: m.userId == f.userId ? 'Me' : f.nameFor(m.userId),
                    subtitle: m.userId == f.family.ownerId ? 'Organizer' : 'Adult',
                    trailing: m.userId == f.family.ownerId
                        ? Text('Always', style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant))
                        : Switch(
                            value: !s.hiddenFrom.contains(m.userId),
                            onChanged: !owner
                                ? null
                                : (on) => _save(_with(hiddenFrom: on
                                    ? [for (final id in s.hiddenFrom) if (id != m.userId) id]
                                    : [...s.hiddenFrom, m.userId])),
                          ),
                  ),
              ]),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 0),
                child: Text(
                  f.isOwner
                      ? 'Children don’t have their own accounts yet, so they never see it.'
                      : 'Only ${f.nameFor(f.family.ownerId)} (the organizer) can change these settings.',
                  style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                ),
              ),
              const SizedBox(height: 18),
              MenuGroup(children: [
                ValueListenableBuilder<bool>(
                  valueListenable: PayPrefs.hideAmounts,
                  builder: (context, hide, _) => MenuRow(
                    icon: Icons.lock_outline_rounded,
                    color: FamliqColors.muted,
                    title: 'Hide amounts',
                    subtitle: 'On Home · this phone only',
                    trailing: Switch(value: hide, onChanged: (v) => PayPrefs.set(v)),
                  ),
                ),
                MenuRow(
                  icon: Icons.download_outlined,
                  color: FamliqColors.success,
                  title: 'Export to spreadsheet',
                  subtitle: 'Last 12 months paid and the next 12 to pay (CSV)',
                  onTap: f.payItems.isEmpty ? null : _export,
                ),
              ]),
            ]);
          },
        ),
      );

  static String _time(String hhmm) {
    final p = hhmm.split(':');
    final h = int.tryParse(p[0]) ?? 9, m = int.tryParse(p.length > 1 ? p[1] : '0') ?? 0;
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '$h12:${m.toString().padLeft(2, '0')} ${h < 12 ? 'AM' : 'PM'}';
  }
}
