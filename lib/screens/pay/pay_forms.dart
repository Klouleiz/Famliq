import 'package:flutter/material.dart';

import '../../data/pay.dart';
import '../../state/family_controller.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/people.dart';
import 'pay_widgets.dart';

/// PT2 — "What are you adding?", then the matching form, then PT16 "All set".
Future<void> startAddPayment(BuildContext context, FamilyController f) async {
  await Navigator.of(context).push(MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => PayChooserScreen(family: f),
  ));
}

/// Edit an item (or add one of a known kind without the chooser).
Future<void> openPayEditor(BuildContext context, FamilyController f, {required PayKind kind, PayItem? item}) async {
  final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => PayItemEditor(family: f, kind: kind, item: item),
  ));
  if (saved == true && context.mounted) showMessage(context, item == null ? 'Added.' : 'Saved.');
}

class PayChooserScreen extends StatelessWidget {
  const PayChooserScreen({super.key, required this.family});
  final FamilyController family;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    void go(PayKind k) => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => PayItemEditor(family: family, kind: k, thenAllSet: true),
        ));
    return Scaffold(
      appBar: const SubPageBar(title: 'Add', close: true),
      body: PageBody(children: [
        Text('What are you adding?', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 30)),
        const SizedBox(height: 6),
        Text('Famliq reminds you — it never moves money.', style: TextStyle(fontSize: 16, color: scheme.onSurfaceVariant)),
        const SizedBox(height: 20),
        _KindCard(
          icon: Icons.bar_chart_rounded,
          color: FamliqColors.accent,
          title: 'Paying something off',
          text: 'A total split into monthly payments.',
          tags: const ['Car', 'Phone', 'Furniture', 'Loan'],
          onTap: () => go(PayKind.plan),
        ),
        const SizedBox(height: 12),
        _KindCard(
          icon: Icons.repeat_rounded,
          color: FamliqColors.success,
          title: 'A regular bill',
          text: 'Same bill every month or year.',
          tags: const ['Rent', 'Electricity', 'Internet', 'School fees'],
          onTap: () => go(PayKind.bill),
        ),
        const SizedBox(height: 12),
        _KindCard(
          icon: Icons.event_outlined,
          color: FamliqColors.info,
          title: 'A one-time payment',
          text: 'Pay once on a date.',
          tags: const ['Insurance', 'Visa renewal'],
          onTap: () => go(PayKind.once),
        ),
      ]),
    );
  }
}

class _KindCard extends StatelessWidget {
  const _KindCard({required this.icon, required this.color, required this.title, required this.text, required this.tags, required this.onTap});
  final IconData icon;
  final Color color;
  final String title;
  final String text;
  final List<String> tags;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SoftCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 18, 14, 18),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconBadge(icon, color: color, size: 52),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(text, style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant)),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [for (final t in tags) StatusPill(t, color: color)]),
          ]),
        ),
        Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
      ]),
    );
  }
}

/// PT3 (plan), PT5 (regular bill), PT12 (one-time) — add or edit.
class PayItemEditor extends StatefulWidget {
  const PayItemEditor({super.key, required this.family, required this.kind, this.item, this.thenAllSet = false});
  final FamilyController family;
  final PayKind kind;
  final PayItem? item;

  /// After adding, show PT16 "All set" instead of closing.
  final bool thenAllSet;

  @override
  State<PayItemEditor> createState() => _PayItemEditorState();
}

class _PayItemEditorState extends State<PayItemEditor> {
  FamilyController get f => widget.family;
  PayItem? get it => widget.item;
  PayKind get kind => widget.kind;

  late final _title = TextEditingController(text: it?.title ?? '');
  late final _amount = TextEditingController(text: it == null ? '' : money(it!.amount));
  late final _total = TextEditingController(text: it?.total == null ? '' : money(it!.total!));
  late final _already = TextEditingController(text: it == null || it!.alreadyPaid == 0 ? '' : money(it!.alreadyPaid));
  late final _reference = TextEditingController(text: it?.reference ?? '');
  late final _notes = TextEditingController(text: it?.notes ?? '');
  late PayCategory _category = it?.category ??
      switch (kind) { PayKind.plan => PayCategory.car, PayKind.bill => PayCategory.rent, PayKind.once => PayCategory.insurance };
  late int _every = it?.everyMonths ?? 1;
  late DateTime _start = it?.startOn ?? f.familyToday();
  late bool _changes = it?.amountChanges ?? false;
  late bool _auto = it?.autoPay ?? false;
  late int? _remind = it != null ? it!.remindDays : (kind == PayKind.once ? 7 : null);
  late String? _payer = it != null ? it!.payerId : f.userId;
  late String? _doc = it?.vaultDocId;
  bool _busy = false;
  String? _error;
  bool _titleTouched = false;

  @override
  void initState() {
    super.initState();
    _titleTouched = it != null;
    if (kind == PayKind.bill && it == null) _title.text = _category.label;
    for (final c in [_amount, _total, _already]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_title, _amount, _total, _already, _reference, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _screenTitle => switch (kind) {
        PayKind.plan => 'Paying off',
        PayKind.bill => 'Regular bill',
        PayKind.once => 'One-time payment',
      };

  Future<void> _save() async {
    final title = _title.text.trim();
    final amount = parseMoney(_amount.text);
    final total = parseMoney(_total.text);
    final already = parseMoney(_already.text) ?? 0;
    String? error;
    if (title.isEmpty) {
      error = kind == PayKind.once ? 'Say what it’s for' : 'Give it a name';
    } else if (kind == PayKind.plan && (total == null || total <= 0)) {
      error = 'Enter the total to pay off';
    } else if (kind == PayKind.plan && already >= total!) {
      error = 'Already paid must be less than the total';
    } else if (amount == null || amount <= 0) {
      error = kind == PayKind.plan ? 'Enter how much you pay each month' : 'Enter the amount';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() => _error = null);
    final navigator = Navigator.of(context);
    final item = PayItem(
      id: it?.id ?? '',
      kind: kind,
      title: title,
      category: _category,
      amount: amount!,
      total: kind == PayKind.plan ? total : null,
      alreadyPaid: kind == PayKind.plan ? already : 0,
      everyMonths: kind == PayKind.bill ? _every : null,
      startOn: _start,
      amountChanges: kind == PayKind.bill && _changes,
      autoPay: kind != PayKind.once && _auto,
      remindDays: _remind,
      payerId: _auto ? null : _payer,
      reference: _reference.text,
      vaultDocId: _doc,
      notes: _notes.text,
      createdBy: it?.createdBy ?? f.userId,
    );
    String? id;
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
      id = await f.savePayItem(item, isNew: it == null);
    });
    if (!ok) return;
    if (widget.thenAllSet && it == null) {
      navigator.pushReplacement(MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => PayAllSetScreen(family: f, itemId: id!),
      ));
    } else {
      navigator.pop(true);
    }
  }

  Future<void> _pickRemind() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Remind', style: Theme.of(sheet).textTheme.titleLarge),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              ActionChip(
                label: Text('Family default · ${remindLabel(f.paySettings.remindDays)}'),
                onPressed: () => Navigator.of(sheet).pop(-1),
              ),
              for (final d in const [0, 1, 3, 7, 14])
                ActionChip(label: Text(remindLabel(d)), onPressed: () => Navigator.of(sheet).pop(d)),
            ]),
          ]),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _remind = picked < 0 ? null : picked);
  }

  Future<void> _pickPayer() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Who pays', style: Theme.of(sheet).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text('They get the reminder.', style: TextStyle(color: Theme.of(sheet).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 12),
            MenuGroup(children: [
              for (final p in f.payPeople)
                MenuRow(
                  icon: Icons.person_rounded,
                  color: personColor(f, p.id),
                  title: p.name,
                  trailing: _payer == p.id ? const Icon(Icons.check_rounded, color: FamliqColors.accent) : null,
                  onTap: () => Navigator.of(sheet).pop(p.id),
                ),
              MenuRow(
                icon: Icons.group_outlined,
                color: FamliqColors.muted,
                title: 'Not set',
                subtitle: 'Anyone can pay it',
                trailing: _payer == null ? const Icon(Icons.check_rounded, color: FamliqColors.accent) : null,
                onTap: () => Navigator.of(sheet).pop(''),
              ),
            ]),
          ]),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _payer = picked.isEmpty ? null : picked);
  }

  Future<void> _pickDoc() async {
    final docs = f.vault.where((d) => !d.private).toList()..sort((a, b) => a.title.compareTo(b.title));
    if (docs.isEmpty) {
      showMessage(context, 'Add the document to the Vault first, then link it here.');
      return;
    }
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(sheet).size.height * 0.7),
          child: ListView(padding: const EdgeInsets.fromLTRB(22, 0, 22, 18), shrinkWrap: true, children: [
            Text('Link a document', style: Theme.of(sheet).textTheme.titleLarge),
            const SizedBox(height: 12),
            MenuGroup(children: [
              for (final d in docs)
                MenuRow(
                  icon: Icons.description_outlined,
                  color: FamliqColors.info,
                  title: d.title,
                  trailing: _doc == d.id ? const Icon(Icons.check_rounded, color: FamliqColors.accent) : null,
                  onTap: () => Navigator.of(sheet).pop(d.id),
                ),
              MenuRow(
                icon: Icons.link_off_rounded,
                color: FamliqColors.muted,
                title: 'No document',
                onTap: () => Navigator.of(sheet).pop(''),
              ),
            ]),
          ]),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _doc = picked.isEmpty ? null : picked);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(_start.year, _start.month, _start.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: kind == PayKind.once ? 'Due on' : 'Next payment',
    );
    if (picked != null && mounted) setState(() => _start = DateTime.utc(picked.year, picked.month, picked.day));
  }

  Future<void> _pickEvery() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Repeats', style: Theme.of(sheet).textTheme.titleLarge),
            const SizedBox(height: 12),
            MenuGroup(children: [
              for (final m in const [1, 3, 6, 12])
                MenuRow(
                  icon: Icons.repeat_rounded,
                  color: FamliqColors.teal,
                  title: everyLabel(m),
                  trailing: _every == m ? const Icon(Icons.check_rounded, color: FamliqColors.accent) : null,
                  onTap: () => Navigator.of(sheet).pop(m),
                ),
            ]),
          ]),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _every = picked);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final remindText = _remind == null ? remindLabel(f.paySettings.remindDays) : remindLabel(_remind!);
    final payerName = _payer == null ? 'Not set' : (_payer == f.userId ? 'Me' : f.nameFor(_payer!));
    final doc = _doc == null ? null : f.document(_doc!);
    final cur = f.currency;

    Widget money2(String label, TextEditingController c, {String? hint}) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _label(context, label),
            TextField(
              controller: c,
              enabled: !_busy,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(hintText: hint ?? '0', suffixText: cur),
            ),
          ]),
        );

    final dateRow = MenuRow(
      icon: Icons.calendar_today_outlined,
      color: FamliqColors.info,
      title: kind == PayKind.once ? 'Due' : 'Starts',
      value: kind == PayKind.bill && _every == 1
          ? '${dayMonth(_start)} · ${ordinal(_start.day)}'
          : dayMonthYear(_start),
      onTap: _busy ? null : _pickDate,
    );
    final common = <Widget>[
      if (!_auto)
        MenuRow(
          icon: Icons.notifications_none_rounded,
          color: FamliqColors.accent,
          title: 'Remind',
          value: remindText,
          onTap: _busy ? null : _pickRemind,
        ),
      if (!_auto)
        MenuRow(
          icon: Icons.group_outlined,
          color: FamliqColors.success,
          title: 'Who pays',
          value: payerName,
          onTap: _busy ? null : _pickPayer,
        ),
      if (kind != PayKind.once)
        MenuRow(
          icon: Icons.autorenew_rounded,
          color: FamliqColors.teal,
          title: 'Paid automatically',
          subtitle: 'Direct debit — marks itself paid',
          trailing: Switch(value: _auto, onChanged: _busy ? null : (v) => setState(() => _auto = v)),
        ),
      MenuRow(
        icon: Icons.folder_open_outlined,
        color: FamliqColors.muted,
        title: 'Link a document',
        subtitle: doc?.title ?? (kind == PayKind.once ? 'e.g. the insurance policy in Vault' : 'Contract or statement in Vault'),
        onTap: _busy ? null : _pickDoc,
      ),
    ];

    final total = parseMoney(_total.text), already = parseMoney(_already.text) ?? 0, monthly = parseMoney(_amount.text);
    ({int left, DateTime? last})? preview;
    if (kind == PayKind.plan && total != null && monthly != null && monthly > 0 && already < total) {
      if (it == null) {
        preview = planPreview(total: total, alreadyPaid: already, monthly: monthly, first: _start);
      } else {
        // Editing: count the payments already marked too.
        final p = planProgress(
          PayItem(id: it!.id, kind: kind, title: '', category: _category, amount: monthly, total: total,
              alreadyPaid: already, startOn: _start),
          f.recordsOf(it!.id),
        );
        preview = p.done ? null : (left: p.leftCount, last: p.lastDue);
      }
    }

    return Scaffold(
      appBar: SubPageBar(
        title: it == null ? _screenTitle : 'Edit',
        close: true,
        action: _busy
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2))
            : TextButton(onPressed: _save, child: const Text('Save')),
      ),
      body: PageBody(children: [
        if (kind == PayKind.bill) ...[
          _CategoryGrid(
            categories: billCategories,
            selected: _category,
            onChanged: _busy
                ? null
                : (c) => setState(() {
                      _category = c;
                      if (!_titleTouched) _title.text = c.label;
                    }),
          ),
          const SizedBox(height: 16),
          _label(context, 'Name'),
        ] else
          _label(context, kind == PayKind.plan ? 'What is it?' : 'What for?'),
        TextField(
          controller: _title,
          autofocus: it == null && kind != PayKind.bill,
          enabled: !_busy,
          maxLength: 80,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => _titleTouched = true,
          decoration: InputDecoration(
            hintText: switch (kind) {
              PayKind.plan => 'e.g. Car — Nissan Patrol',
              PayKind.bill => 'e.g. Internet · du',
              PayKind.once => 'e.g. Car insurance renewal',
            },
            errorText: _error,
            counterText: '',
          ),
        ),
        if (kind != PayKind.bill) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in kind == PayKind.plan ? planCategories : onceCategories)
              ChoiceChip(
                avatar: Icon(payIcon(c), size: 18, color: _category == c ? scheme.primary : scheme.onSurfaceVariant),
                label: Text(c.label),
                selected: _category == c,
                showCheckmark: false,
                selectedColor: scheme.secondaryContainer,
                side: BorderSide(color: _category == c ? scheme.primary : scheme.outlineVariant),
                onSelected: _busy ? null : (_) => setState(() => _category = c),
              ),
          ]),
        ],
        const SizedBox(height: 16),
        if (kind == PayKind.plan) ...[
          Row(children: [money2('Total', _total), const SizedBox(width: 12), money2('Already paid', _already)]),
          const SizedBox(height: 14),
          Row(children: [money2('Each month', _amount), const SizedBox(width: 12), const Spacer()]),
          const SizedBox(height: 14),
          MenuGroup(children: [dateRow]),
          if (preview != null && preview.last != null && preview.left > 0) ...[
            const SizedBox(height: 12),
            SoftCard(
              color: FamliqColors.success.withValues(alpha: 0.08),
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                const Icon(Icons.check_rounded, color: FamliqColors.success),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Done by ${monthYear(preview.last!)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    Text('${preview.left} ${preview.left == 1 ? 'payment' : 'payments'} left · last one ${dayMonthYear(preview.last!)}',
                        style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                  ]),
                ),
              ]),
            ),
          ],
        ] else if (kind == PayKind.bill) ...[
          Row(children: [
            money2('Amount', _amount, hint: _changes ? 'About how much' : '0'),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _label(context, 'Repeats'),
                SoftCard(
                  onTap: _busy ? null : _pickEvery,
                  padding: const EdgeInsets.fromLTRB(16, 15, 10, 15),
                  child: Row(children: [
                    Expanded(child: Text(everyLabel(_every), maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16))),
                    Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
                  ]),
                ),
              ]),
            ),
          ]),
          const SizedBox(height: 14),
          MenuGroup(children: [
            MenuRow(
              icon: Icons.tune_rounded,
              color: FamliqColors.warning,
              title: 'Amount changes',
              subtitle: 'Confirm when paid',
              trailing: Switch(value: _changes, onChanged: _busy ? null : (v) => setState(() => _changes = v)),
            ),
            dateRow,
          ]),
        ] else ...[
          Row(children: [money2('Amount', _amount), const SizedBox(width: 12), const Spacer()]),
          const SizedBox(height: 14),
          MenuGroup(children: [dateRow]),
        ],
        const SizedBox(height: 12),
        MenuGroup(children: common),
        if (kind == PayKind.bill) ...[
          const SizedBox(height: 16),
          _label(context, 'Account (optional)'),
          TextField(
            controller: _reference,
            enabled: !_busy,
            maxLength: 60,
            decoration: const InputDecoration(hintText: 'e.g. account ending 4417', counterText: ''),
          ),
        ],
        const SizedBox(height: 12),
        _label(context, 'Notes'),
        TextField(
          controller: _notes,
          enabled: !_busy,
          maxLength: 500,
          minLines: 2,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Optional', counterText: ''),
        ),
        const SizedBox(height: 22),
        BusyButton(label: it == null ? 'Save' : 'Save changes', busy: _busy, onPressed: _save),
      ]),
    );
  }
}

/// PT5 — category tiles for regular bills.
class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({required this.categories, required this.selected, required this.onChanged});
  final List<PayCategory> categories;
  final PayCategory selected;
  final ValueChanged<PayCategory>? onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(builder: (context, box) {
      final w = (box.maxWidth - 3 * 10) / 4;
      return Wrap(spacing: 10, runSpacing: 10, children: [
        for (final c in categories)
          SizedBox(
            width: w,
            child: SoftCard(
              onTap: onChanged == null ? null : () => onChanged!(c),
              color: c == selected ? scheme.secondaryContainer : null,
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(children: [
                IconBadge(payIcon(c), color: payColor(c), size: 40),
                const SizedBox(height: 6),
                Text(c.label, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: c == selected ? FontWeight.w600 : FontWeight.w500)),
              ]),
            ),
          ),
      ]);
    });
  }
}

/// PT16 — All set.
class PayAllSetScreen extends StatelessWidget {
  const PayAllSetScreen({super.key, required this.family, required this.itemId});
  final FamilyController family;
  final String itemId;

  @override
  Widget build(BuildContext context) {
    final f = family;
    final item = f.payItem(itemId);
    final scheme = Theme.of(context).colorScheme;
    final today = f.familyToday();
    final next = item == null
        ? null
        : payDues([item], f.payRecords, today.subtract(const Duration(days: 31)), today.add(const Duration(days: 400)))
            .where((d) => !d.isPaid(today))
            .firstOrNull;
    final plan = item != null && item.kind == PayKind.plan ? planProgress(item, f.recordsOf(item.id)) : null;
    final remind = item?.remindDays ?? f.paySettings.remindDays;
    final payerId = item?.payerId;
    final who = payerId == null ? null : f.labelFor(payerId);
    final line = item == null
        ? ''
        : item.autoPay
            ? '${item.title} is tracked. It marks itself paid on each due date.'
            : '${item.title} is tracked. ${who == null ? 'The family gets' : who == 'You' ? 'You get' : '$who gets'} '
                'a reminder ${remindLabel(remind)}${item.kind == PayKind.once ? '' : ' each payment'}.';
    return Scaffold(
      body: SafeArea(
        child: PageBody(children: [
          const SizedBox(height: 50),
          const Center(child: IconBadge(Icons.check_rounded, color: FamliqColors.success, size: 120)),
          const SizedBox(height: 24),
          Text('All set', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          Text(line, textAlign: TextAlign.center, style: TextStyle(fontSize: 16, height: 1.4, color: scheme.onSurfaceVariant)),
          const SizedBox(height: 28),
          if (next != null || plan != null)
            MenuGroup(children: [
              if (next != null)
                MenuRow(
                  icon: Icons.event_outlined,
                  color: FamliqColors.info,
                  title: 'Next: ${shortDay(next.dueOn)}',
                  subtitle: '${money(next.amount)} ${f.currency}',
                ),
              if (plan != null && plan.lastDue != null)
                MenuRow(
                  icon: Icons.check_circle_outline_rounded,
                  color: FamliqColors.success,
                  title: 'Done by ${monthYear(plan.lastDue!)}',
                  subtitle: '${plan.leftCount} payments left',
                ),
            ]),
          const SizedBox(height: 28),
          FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
              fullscreenDialog: true,
              builder: (_) => PayChooserScreen(family: f),
            )),
            child: const Text('Add another'),
          ),
        ]),
      ),
    );
  }
}

Widget _label(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(text, style: TextStyle(fontSize: 15, color: Theme.of(context).colorScheme.onSurfaceVariant)),
    );
