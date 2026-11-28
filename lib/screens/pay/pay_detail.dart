import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/calendar.dart';
import '../../data/pay.dart';
import '../../state/family_controller.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../vault_document_screen.dart';
import 'pay_forms.dart';
import 'pay_widgets.dart';

/// Edit / History / Export / Remove for one payment item.
Future<void> _itemMenu(BuildContext context, FamilyController f, PayItem item) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(sheet).textTheme.titleLarge),
          const SizedBox(height: 14),
          MenuGroup(children: [
            if (f.canEditPay(item))
              MenuRow(icon: Icons.edit_outlined, title: 'Edit', onTap: () => Navigator.of(sheet).pop('edit')),
            MenuRow(
              icon: Icons.history_rounded,
              color: FamliqColors.info,
              title: 'Payment history',
              onTap: () => Navigator.of(sheet).pop('history'),
            ),
            MenuRow(
              icon: Icons.download_outlined,
              color: FamliqColors.success,
              title: 'Export history',
              subtitle: 'A spreadsheet (CSV) to share or save',
              onTap: () => Navigator.of(sheet).pop('export'),
            ),
            if (f.canEditPay(item))
              MenuRow(
                icon: Icons.delete_outline_rounded,
                color: FamliqColors.danger,
                title: 'Remove',
                titleColor: FamliqColors.danger,
                onTap: () => Navigator.of(sheet).pop('delete'),
              ),
          ]),
        ]),
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  switch (choice) {
    case 'edit':
      await openPayEditor(context, f, kind: item.kind, item: item);
    case 'history':
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PayHistoryScreen(family: f, itemId: item.id)));
    case 'export':
      await exportItemHistory(context, f, item);
    case 'delete':
      final yes = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text('Remove “${item.title}”?'),
          content: const Text('It and its payment history are removed for everyone. Receipts stay in the Vault. '
              'This can’t be undone.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: FamliqColors.danger, foregroundColor: Colors.white),
              onPressed: () => Navigator.of(dialog).pop(true),
              child: const Text('Remove'),
            ),
          ],
        ),
      );
      if (yes != true || !context.mounted) return;
      final navigator = Navigator.of(context);
      final ok = await guarded(context, setBusy: (_) {}, () => f.deletePayItem(item));
      if (ok && context.mounted) {
        showMessage(context, 'Removed.');
        navigator.pop();
      }
  }
}

Future<void> exportItemHistory(BuildContext context, FamilyController f, PayItem item) async {
  final today = f.familyToday();
  final paid = paidBetween([item], f.payRecords, DateTime.utc(2000), today);
  final next = payDues([item], f.payRecords, today, today.add(const Duration(days: 366)))
      .where((d) => !d.isPaid(today))
      .toList();
  final csv = payCsv(paid, next, (id) => id == null ? '' : f.nameFor(id), f.currency);
  final name = '${item.title.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '')}-payments.csv';
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(utf8.encode(csv), mimeType: 'text/csv', name: name)],
    fileNameOverrides: [name],
    subject: '${item.title} — payments',
  ));
}

class _Ring extends StatelessWidget {
  const _Ring({required this.fraction, required this.color});
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 118,
      height: 118,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox.expand(
          child: CircularProgressIndicator(
            value: fraction,
            strokeWidth: 10,
            strokeCap: StrokeCap.round,
            color: color,
            backgroundColor: color.withValues(alpha: 0.12),
          ),
        ),
        Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${(fraction * 100).floor()}%', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.6)),
          Text('paid', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
        ]),
      ]),
    );
  }
}

/// PT4 — Plan detail: progress, next payment, recent history.
class PlanDetailScreen extends StatelessWidget {
  const PlanDetailScreen({super.key, required this.family, required this.itemId});
  final FamilyController family;
  final String itemId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: family,
        builder: (context, _) {
          final f = family;
          final item = f.payItem(itemId);
          if (item == null) {
            return const Scaffold(appBar: SubPageBar(title: 'Paying off'), body: Center(child: Text('This plan was removed.')));
          }
          final scheme = Theme.of(context).colorScheme;
          final records = f.recordsOf(item.id);
          final p = planProgress(item, records);
          final today = f.familyToday();
          final color = payColor(item.category);
          final recent = paidBetween([item], records, DateTime.utc(2000), today).take(3).toList();
          return Scaffold(
            appBar: SubPageBar(
              title: '',
              action: Row(mainAxisSize: MainAxisSize.min, children: [
                if (f.canEditPay(item)) ...[
                  RoundIconButton(
                    icon: Icons.edit_outlined,
                    tooltip: 'Edit',
                    onPressed: () => openPayEditor(context, f, kind: item.kind, item: item),
                  ),
                  const SizedBox(width: 10),
                ],
                RoundIconButton(icon: Icons.more_horiz_rounded, tooltip: 'More', onPressed: () => _itemMenu(context, f, item)),
              ]),
            ),
            body: PageBody(children: [
              Row(children: [
                IconBadge(payIcon(item.category), color: color, size: 56),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Paying off', style: TextStyle(color: scheme.onSurfaceVariant)),
                    Text(item.title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: 25)),
                  ]),
                ),
              ]),
              const SizedBox(height: 18),
              SoftCard(
                padding: const EdgeInsets.all(18),
                child: Row(children: [
                  _Ring(fraction: p.fraction, color: p.done ? FamliqColors.success : FamliqColors.accent),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Left to pay', style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                      MoneyText(p.left, currency: f.currency, size: 22, weight: FontWeight.w700),
                      const SizedBox(height: 10),
                      Text(p.done ? 'Paid off' : 'Done by', style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                      Text(p.lastDue == null ? '—' : monthYear(p.lastDue!),
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.4)),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              if (p.next != null)
                SoftCard(
                  onTap: () => showMarkPaidSheet(context, f, p.next!),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Row(children: [
                    IconBadge(Icons.event_outlined,
                        color: p.next!.state(today) == PayState.late ? FamliqColors.danger : FamliqColors.warning, size: 46),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Next: ${shortDay(p.next!.dueOn)}',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                        Text(
                          p.next!.state(today) == PayState.late
                              ? '${dueLabel(p.next!, today)} · payment ${p.next!.index} of ${p.next!.count}'
                              : 'Payment ${p.next!.index} of ${p.next!.count}',
                          style: TextStyle(
                              fontSize: 14,
                              color: p.next!.state(today) == PayState.late ? FamliqColors.danger : scheme.onSurfaceVariant),
                        ),
                      ]),
                    ),
                    MoneyText(p.next!.amount, currency: f.currency),
                  ]),
                )
              else
                SoftCard(
                  color: FamliqColors.success.withValues(alpha: 0.08),
                  padding: const EdgeInsets.all(16),
                  child: const Row(children: [
                    IconBadge(Icons.celebration_outlined, color: FamliqColors.success, size: 46),
                    SizedBox(width: 14),
                    Expanded(child: Text('All paid off. Nice work!', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                  ]),
                ),
              const SizedBox(height: 12),
              _detailsGroup(context, f, item),
              GroupHeading('History',
                  trailing: TextButton(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => PayHistoryScreen(family: f, itemId: item.id),
                    )),
                    child: const Text('See all'),
                  )),
              if (recent.isEmpty)
                SoftCard(
                  padding: const EdgeInsets.all(18),
                  child: Text(
                    item.alreadyPaid > 0
                        ? '${money(item.alreadyPaid)} ${f.currency} was paid before you added it. Payments you mark show here.'
                        : 'Payments you mark as paid show here.',
                    style: const TextStyle(fontSize: 15),
                  ),
                )
              else
                SoftCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    for (var i = 0; i < recent.length; i++) ...[
                      if (i > 0) const Divider(indent: 72, endIndent: 18),
                      _HistoryRow(family: f, entry: recent[i]),
                    ],
                  ]),
                ),
              if (p.next != null) ...[
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: () => showMarkPaidSheet(context, f, p.next!),
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Mark next as paid'),
                ),
              ],
            ]),
          );
        },
      );
}

/// Who pays, reminder, reference, linked document, notes.
Widget _detailsGroup(BuildContext context, FamilyController f, PayItem item, {bool repeats = false}) {
  final doc = item.vaultDocId == null ? null : f.document(item.vaultDocId!);
  final remind = item.remindDays ?? f.paySettings.remindDays;
  return MenuGroup(children: [
    MenuRow(
      icon: Icons.group_outlined,
      color: FamliqColors.success,
      title: 'Who pays',
      subtitle: item.autoPay
          ? 'Paid automatically'
          : (item.payerId == null ? 'Not set' : (f.labelFor(item.payerId!) == 'You' ? 'You' : f.labelFor(item.payerId!))),
    ),
    if (repeats)
      MenuRow(icon: Icons.repeat_rounded, color: FamliqColors.teal, title: 'Repeats', subtitle: repeatText(item)),
    MenuRow(
      icon: Icons.notifications_none_rounded,
      color: FamliqColors.accent,
      title: 'Remind',
      subtitle: item.autoPay ? 'Not needed — it’s automatic' : '${remindLabel(remind)} · on Home and Notifications',
    ),
    if ((item.reference ?? '').isNotEmpty)
      MenuRow(icon: Icons.receipt_long_outlined, color: FamliqColors.muted, title: 'Account', subtitle: item.reference),
    if (doc != null)
      MenuRow(
        icon: Icons.folder_open_outlined,
        color: FamliqColors.info,
        title: 'Document',
        subtitle: doc.title,
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => VaultDocumentScreen(family: f, docId: doc.id),
        )),
      ),
    if ((item.notes ?? '').isNotEmpty)
      MenuRow(icon: Icons.notes_rounded, color: FamliqColors.muted, title: 'Notes', subtitle: item.notes),
  ]);
}

/// A payment in a history list; tap to see it (receipt, undo).
class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.family, required this.entry});
  final FamilyController family;
  final PaidEntry entry;

  @override
  Widget build(BuildContext context) =>
      PaidRow(family: family, entry: entry, check: true, onTap: () => showRecordSheet(context, family, entry));
}

/// A payment made: when, by whom, receipt; undo or change it.
Future<void> showRecordSheet(BuildContext context, FamilyController f, PaidEntry entry) async {
  final r = entry.record;
  final item = entry.item;
  final receiptId = r?.receiptDocId;
  final receipt = receiptId == null ? null : f.document(receiptId);
  final paidBy = r?.paidBy;
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(sheet).textTheme.titleLarge),
          const SizedBox(height: 4),
          MoneyText(entry.amount, currency: f.currency, size: 30),
          const SizedBox(height: 14),
          MenuGroup(children: [
            MenuRow(
              icon: Icons.event_available_outlined,
              color: FamliqColors.success,
              title: entry.automatic ? 'Paid automatically' : 'Paid on ${dayMonthYear(entry.paidOn)}',
              subtitle: [
                'For ${dayMonthYear(entry.dueOn)}',
                if (paidBy != null) 'by ${f.labelFor(paidBy) == 'You' ? 'you' : f.labelFor(paidBy)}',
              ].join(' · '),
            ),
            if (receipt != null)
              MenuRow(
                icon: Icons.receipt_long_outlined,
                color: FamliqColors.info,
                title: 'Receipt',
                subtitle: receipt.title,
                onTap: () => Navigator.of(sheet).pop('receipt'),
              ),
          ]),
          if (r != null && f.canUndoPay(r, item)) ...[
            const SizedBox(height: 16),
            OutlinedButton(onPressed: () => Navigator.of(sheet).pop('undo'), child: const Text('Undo this payment')),
          ],
        ]),
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice == 'receipt' && receipt != null) {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => VaultDocumentScreen(family: f, docId: receipt.id)));
  } else if (choice == 'undo' && r != null) {
    final ok = await guarded(context, setBusy: (_) {}, () => f.undoPayment(r));
    if (ok && context.mounted) showMessage(context, 'Payment undone.');
  }
}

/// PT15 — all payments of one plan or bill.
class PayHistoryScreen extends StatelessWidget {
  const PayHistoryScreen({super.key, required this.family, required this.itemId});
  final FamilyController family;
  final String itemId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: family,
        builder: (context, _) {
          final f = family;
          final item = f.payItem(itemId);
          if (item == null) {
            return const Scaffold(appBar: SubPageBar(title: 'History'), body: Center(child: Text('This payment was removed.')));
          }
          final scheme = Theme.of(context).colorScheme;
          final today = f.familyToday();
          final records = f.recordsOf(item.id);
          final paid = paidBetween([item], records, DateTime.utc(2000), today);
          final total = paid.fold<double>(0, (s, e) => s + e.amount) + item.alreadyPaid;
          final p = item.kind == PayKind.plan ? planProgress(item, records) : null;
          final short = item.title.split(RegExp(r' [—-] ')).first;
          return Scaffold(
            appBar: SubPageBar(
              title: '$short — history',
              action: RoundIconButton(
                icon: Icons.download_outlined,
                tooltip: 'Export',
                onPressed: () => exportItemHistory(context, f, item),
              ),
            ),
            body: PageBody(children: [
              SoftCard(
                padding: const EdgeInsets.all(18),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Paid so far', style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                      MoneyText(total, currency: f.currency, size: 34),
                    ]),
                  ),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('Payments', style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
                    Text(p == null ? '${paid.length}' : '${p.paidCount} of ${p.count}',
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                  ]),
                ]),
              ),
              const SizedBox(height: 14),
              if (paid.isEmpty && item.alreadyPaid <= 0)
                const SoftCard(
                  padding: EdgeInsets.all(18),
                  child: Text('No payments yet. Mark one as paid and it shows here.', style: TextStyle(fontSize: 15)),
                )
              else
                SoftCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    for (var i = 0; i < paid.length; i++) ...[
                      if (i > 0) const Divider(indent: 72, endIndent: 18),
                      _HistoryRow(family: f, entry: paid[i]),
                    ],
                    if (item.alreadyPaid > 0) ...[
                      if (paid.isNotEmpty) const Divider(indent: 72, endIndent: 18),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: Row(children: [
                          IconBadge(Icons.history_rounded, color: scheme.onSurfaceVariant, size: 42),
                          const SizedBox(width: 14),
                          const Expanded(
                            child: Text('Paid before Famliq', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                          ),
                          MoneyText(item.alreadyPaid, currency: f.currency),
                        ]),
                      ),
                    ],
                  ]),
                ),
            ]),
          );
        },
      );
}

/// PT6 — one bill or one-time payment due on a date.
class PaymentDetailScreen extends StatelessWidget {
  const PaymentDetailScreen({super.key, required this.family, required this.itemId, required this.dueOn});
  final FamilyController family;
  final String itemId;
  final DateTime dueOn;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: family,
        builder: (context, _) {
          final f = family;
          final item = f.payItem(itemId);
          if (item == null) {
            return const Scaffold(appBar: SubPageBar(title: 'Payment'), body: Center(child: Text('This payment was removed.')));
          }
          final scheme = Theme.of(context).colorScheme;
          final today = f.familyToday();
          final records = f.recordsOf(item.id);
          final due = payDueOn(item, records, dueOn) ??
              PayDue(item: item, dueOn: dueOn, amount: item.amount,
                  record: records.where((r) => sameDate(r.dueOn, dueOn)).firstOrNull);
          final state = due.state(today);
          final color = payColor(item.category);
          final pillColor = switch (state) {
            PayState.paid => FamliqColors.success,
            PayState.late => FamliqColors.danger,
            PayState.today => FamliqColors.warning,
            PayState.upcoming => FamliqColors.info,
          };
          final payer = item.payerId;
          final remindWho = payer != null && payer != f.userId ? f.nameFor(payer) : null;
          final insight = _insight(item, records, due, f.currency);
          final r = due.record;
          final receiptId = r?.receiptDocId;
          final receipt = receiptId == null ? null : f.document(receiptId);
          return Scaffold(
            appBar: SubPageBar(
              title: '',
              action: RoundIconButton(icon: Icons.more_horiz_rounded, tooltip: 'More', onPressed: () => _itemMenu(context, f, item)),
            ),
            body: PageBody(children: [
              Center(child: IconBadge(payIcon(item.category), color: color, size: 76)),
              const SizedBox(height: 12),
              Text(
                [item.title, if (item.category.label.toLowerCase() != item.title.toLowerCase()) item.category.label.toLowerCase()]
                    .join(' · '),
                textAlign: TextAlign.center,
                maxLines: 2,
                style: TextStyle(fontSize: 16, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 4),
              Center(child: MoneyText(due.paidAmount, currency: f.currency, size: 46, approx: item.amountChanges && r == null)),
              const SizedBox(height: 8),
              Center(child: StatusPill(dueLabel(due, today), color: pillColor)),
              const SizedBox(height: 18),
              MenuGroup(children: [
                MenuRow(
                  icon: Icons.calendar_today_outlined,
                  color: FamliqColors.info,
                  title: r != null
                      ? 'Paid on'
                      : state == PayState.late
                          ? 'Was due'
                          : 'Due',
                  subtitle: r != null
                      ? '${longDay(r.paidOn)} ${r.paidOn.year}${r.paidBy == null ? '' : ' · by ${f.labelFor(r.paidBy!) == 'You' ? 'you' : f.labelFor(r.paidBy!)}'}'
                      : '${longDay(due.dueOn)} ${due.dueOn.year}',
                ),
                if (receipt != null)
                  MenuRow(
                    icon: Icons.receipt_long_outlined,
                    color: FamliqColors.success,
                    title: 'Receipt',
                    subtitle: receipt.title,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => VaultDocumentScreen(family: f, docId: receipt.id),
                    )),
                  ),
              ]),
              const SizedBox(height: 12),
              _detailsGroup(context, f, item, repeats: item.kind == PayKind.bill),
              if (insight != null) ...[
                const SizedBox(height: 12),
                SoftCard(
                  color: FamliqColors.accentSoft.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.12 : 1),
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    const FamliqMark(size: 34),
                    const SizedBox(width: 12),
                    Expanded(child: Text(insight, style: const TextStyle(fontSize: 15, height: 1.35))),
                  ]),
                ),
              ],
              const SizedBox(height: 22),
              if (r == null && !due.paidAutomatically(today)) ...[
                FilledButton.icon(
                  onPressed: () => showMarkPaidSheet(context, f, due),
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Mark as paid'),
                ),
                if (remindWho != null) ...[
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () => SharePlus.instance.share(ShareParams(
                      text: _reminderText(f, due, today),
                      subject: 'Payment reminder',
                    )),
                    child: Text('Remind $remindWho'),
                  ),
                ],
              ] else if (r != null) ...[
                OutlinedButton(onPressed: () => showMarkPaidSheet(context, f, due), child: const Text('Change payment or add receipt')),
                if (f.canUndoPay(r, item)) ...[
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () async {
                      final ok = await guarded(context, setBusy: (_) {}, () => f.undoPayment(r));
                      if (ok && context.mounted) showMessage(context, 'Payment undone.');
                    },
                    child: const Text('Undo this payment'),
                  ),
                ],
              ],
            ]),
          );
        },
      );

  static String _reminderText(FamilyController f, PayDue due, DateTime today) {
    final when = due.state(today) == PayState.late ? 'was due ${shortDay(due.dueOn)}' : 'is due ${shortDay(due.dueOn)}';
    final amount = '${due.item.amountChanges ? '≈ ' : ''}${money(due.amount)} ${f.currency}';
    return 'Reminder: ${due.item.title} ($amount) $when. — sent from Famliq';
  }

  /// "Last 3 bills averaged 590 AED — this one is 8% higher." for bills whose amount changes.
  static String? _insight(PayItem item, List<PayRecord> records, PayDue due, String currency) {
    if (!item.amountChanges) return null;
    final earlier = records.where((r) => r.dueOn.isBefore(due.dueOn)).toList()..sort((a, b) => b.dueOn.compareTo(a.dueOn));
    if (earlier.length < 3) return null;
    final avg = earlier.take(3).fold<double>(0, (s, r) => s + r.amount) / 3;
    if (avg <= 0) return null;
    final diff = ((due.paidAmount - avg) / avg * 100).round();
    final base = 'Last 3 bills averaged ${money(avg.roundToDouble())} $currency';
    if (diff.abs() < 3) return '$base — this one is about the same.';
    return '$base — this one is ${diff.abs()}% ${diff > 0 ? 'higher' : 'lower'}.';
  }
}
