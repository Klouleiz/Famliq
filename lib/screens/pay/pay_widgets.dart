import 'package:flutter/material.dart';

import '../../data/pay.dart';
import '../../state/app_settings.dart';
import '../../state/family_controller.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/people.dart';
import '../vault_add.dart';
import 'pay_detail.dart';

IconData payIcon(PayCategory c) => switch (c) {
      PayCategory.rent => Icons.home_outlined,
      PayCategory.power => Icons.bolt_rounded,
      PayCategory.water => Icons.water_drop_outlined,
      PayCategory.internet => Icons.language_rounded,
      PayCategory.mobile => Icons.phone_iphone_rounded,
      PayCategory.school => Icons.school_outlined,
      PayCategory.car => Icons.directions_car_outlined,
      PayCategory.phone => Icons.phone_outlined,
      PayCategory.furniture => Icons.chair_outlined,
      PayCategory.loan => Icons.account_balance_outlined,
      PayCategory.insurance => Icons.verified_user_outlined,
      PayCategory.visa => Icons.badge_outlined,
      PayCategory.other => Icons.auto_awesome_outlined,
    };

Color payColor(PayCategory c) => switch (c) {
      PayCategory.rent || PayCategory.furniture => FamliqColors.success,
      PayCategory.power => FamliqColors.danger,
      PayCategory.water || PayCategory.internet => FamliqColors.info,
      PayCategory.mobile || PayCategory.phone => FamliqColors.info,
      PayCategory.school => FamliqColors.teal,
      PayCategory.car => FamliqColors.accent,
      PayCategory.loan => FamliqColors.warning,
      PayCategory.insurance || PayCategory.visa => FamliqColors.info,
      PayCategory.other => FamliqColors.muted,
    };

/// "24,650 AED" with the currency small, as in the handoff.
class MoneyText extends StatelessWidget {
  const MoneyText(this.value, {super.key, required this.currency, this.size = 16, this.color, this.approx = false, this.weight});
  final double value;
  final String currency;
  final double size;
  final Color? color;
  final bool approx;
  final FontWeight? weight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Text.rich(
      TextSpan(children: [
        TextSpan(
          text: '${approx ? '≈ ' : ''}${money(value)}',
          style: TextStyle(
            fontSize: size,
            fontWeight: weight ?? (size >= 30 ? FontWeight.w700 : FontWeight.w600),
            letterSpacing: size >= 30 ? -1.2 : 0,
            color: color ?? scheme.onSurface,
          ),
        ),
        TextSpan(
          text: ' $currency',
          style: TextStyle(fontSize: size >= 30 ? 16 : size * 0.72, color: scheme.onSurfaceVariant, fontWeight: FontWeight.w500),
        ),
      ]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// Who pays, in short: "Maya pays", "You pay", "auto".
String payerText(FamilyController f, PayItem i) {
  if (i.autoPay) return 'auto';
  if (i.payerId == null) return '';
  final who = f.labelFor(i.payerId!);
  return who == 'You' ? 'You pay' : '$who pays';
}

/// One payment due (PT1, PT8): icon, name, date and details, amount.
class PayDueRow extends StatelessWidget {
  const PayDueRow({super.key, required this.family, required this.due, this.showDay = true});
  final FamilyController family;
  final PayDue due;
  final bool showDay;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final today = family.familyToday();
    final i = due.item;
    final state = due.state(today);
    final details = <String>[
      if (showDay) shortDay(due.dueOn),
      if (due.index != null) '${due.index} of ${due.count}',
      if (i.kind == PayKind.bill && (i.reference ?? '').isNotEmpty && !showDay) i.reference!,
      if (payerText(family, i).isNotEmpty) payerText(family, i),
    ];
    return InkWell(
      onTap: () => openPayDue(context, family, due),
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(children: [
          IconBadge(payIcon(i.category), color: payColor(i.category), size: 46),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(i.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text(details.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: state == PayState.late ? FamliqColors.danger : scheme.onSurfaceVariant)),
            ]),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            MoneyText(due.paidAmount, currency: family.currency, approx: i.amountChanges && due.record == null),
            if (state == PayState.paid)
              Text(due.paidAutomatically(today) ? 'Auto' : 'Paid',
                  style: const TextStyle(fontSize: 13, color: FamliqColors.success, fontWeight: FontWeight.w600))
            else if (state == PayState.today)
              const Text('Today', style: TextStyle(fontSize: 13, color: FamliqColors.warning, fontWeight: FontWeight.w600)),
          ]),
        ]),
      ),
    );
  }
}

/// PT1 — red "DEWA is 2 days late" banner.
class LateBanner extends StatelessWidget {
  const LateBanner({super.key, required this.family, required this.due});
  final FamilyController family;
  final PayDue due;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final today = family.familyToday();
    final who = payerText(family, due.item);
    return SoftCard(
      color: FamliqColors.danger.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? 0.16 : 0.07),
      onTap: () => openPayDue(context, family, due),
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: Row(children: [
        const Icon(Icons.bolt_rounded, color: FamliqColors.danger, size: 26),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${due.item.title} is ${dueLabel(due, today)}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            Text(['Due ${dayMonth(due.dueOn)}', if (who.isNotEmpty) who].join(' · '),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
          ]),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(color: FamliqColors.danger, borderRadius: BorderRadius.circular(20)),
          child: Text('${money(due.amount)} ${family.currency}',
              style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }
}

/// PT9 — a plan with its progress bar.
class PlanCard extends StatelessWidget {
  const PlanCard({super.key, required this.family, required this.item});
  final FamilyController family;
  final PayItem item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = planProgress(item, family.recordsOf(item.id));
    final color = payColor(item.category);
    return SoftCard(
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => PlanDetailScreen(family: family, itemId: item.id),
      )),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      child: Column(children: [
        Row(children: [
          IconBadge(payIcon(item.category), color: color, size: 48),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text(
                p.done
                    ? 'Paid off'
                    : '${p.leftCount} left${p.lastDue == null ? '' : ' · done ${monthYear(p.lastDue!)}'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant),
              ),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            MoneyText(item.amount, currency: family.currency),
            Text('a month', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
          ]),
        ]),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: p.fraction,
            minHeight: 7,
            color: p.done ? FamliqColors.success : color,
            backgroundColor: color.withValues(alpha: 0.12),
          ),
        ),
      ]),
    );
  }
}

/// PT13 / PT15 — one payment made.
class PaidRow extends StatelessWidget {
  const PaidRow({super.key, required this.family, required this.entry, this.check = false, this.onTap});
  final FamilyController family;
  final PaidEntry entry;
  final VoidCallback? onTap;

  /// History style: a green tick instead of the category icon, "Paid by …" below the date.
  final bool check;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final r = entry.record;
    final paidBy = r?.paidBy;
    final by = entry.automatic
        ? 'auto'
        : (paidBy == null ? '' : (family.labelFor(paidBy) == 'You' ? 'you' : family.labelFor(paidBy)));
    final title = check ? dayMonthYear(entry.paidOn) : entry.item.title;
    final sub = check
        ? (entry.automatic ? 'Paid automatically' : (by.isEmpty ? 'Paid' : 'Paid by $by'))
        : [dayMonth(entry.paidOn), if (by.isNotEmpty) by].join(' · ');
    return InkWell(
      onTap: onTap ??
          () => openPayDue(context, family, payDueOn(entry.item, family.payRecords, entry.dueOn) ??
              PayDue(item: entry.item, dueOn: entry.dueOn, amount: entry.amount, record: r)),
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(children: [
          if (check)
            const IconBadge(Icons.check_rounded, color: FamliqColors.success, size: 42)
          else
            IconBadge(payIcon(entry.item.category), color: payColor(entry.item.category), size: 46),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: scheme.onSurfaceVariant)),
            ]),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            MoneyText(entry.amount, currency: family.currency),
            if (!check)
              Row(mainAxisSize: MainAxisSize.min, children: [
                if (r?.receiptDocId != null) ...[
                  Icon(Icons.attach_file_rounded, size: 14, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 2),
                ],
                Text('Paid', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
              ]),
          ]),
        ]),
      ),
    );
  }
}

/// Plans open the plan page (PT4); bills and one-time payments open the payment page (PT6).
void openPayDue(BuildContext context, FamilyController f, PayDue due) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => due.item.kind == PayKind.plan
        ? PlanDetailScreen(family: f, itemId: due.item.id)
        : PaymentDetailScreen(family: f, itemId: due.item.id, dueOn: due.dueOn),
  ));
}

/// PT7 — Mark as paid: amount, who paid, when, and an optional receipt (saved to the Vault).
Future<bool> showMarkPaidSheet(BuildContext context, FamilyController f, PayDue due) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => _MarkPaidSheet(family: f, due: due),
  );
  if (saved == true && context.mounted) {
    showMessage(context, '${due.item.title} marked paid.');
    return true;
  }
  return false;
}

class _MarkPaidSheet extends StatefulWidget {
  const _MarkPaidSheet({required this.family, required this.due});
  final FamilyController family;
  final PayDue due;

  @override
  State<_MarkPaidSheet> createState() => _MarkPaidSheetState();
}

class _MarkPaidSheetState extends State<_MarkPaidSheet> {
  FamilyController get f => widget.family;
  late final _amount = TextEditingController(text: money(widget.due.paidAmount));
  late String? _by = widget.due.record?.paidBy ??
      (f.payPeople.any((p) => p.id == widget.due.item.payerId) ? widget.due.item.payerId : f.userId);
  late DateTime _on = widget.due.record?.paidOn ?? f.familyToday();
  PickedFile? _receipt;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final amount = parseMoney(_amount.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Enter the amount paid');
      return;
    }
    setState(() => _error = null);
    final navigator = Navigator.of(context);
    final r = _receipt;
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.markPaid(
          widget.due,
          paidOn: _on,
          amount: amount,
          paidBy: _by,
          receiptBytes: r?.bytes,
          receiptName: r?.name,
          receiptMime: r?.mime,
        ));
    if (ok) navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final today = f.familyToday();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Mark ${widget.due.item.title} as paid', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            _label(context, 'Amount paid'),
            TextField(
              controller: _amount,
              enabled: !_busy,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(suffixText: f.currency, errorText: _error),
            ),
            const SizedBox(height: 14),
            _label(context, 'Paid by'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final p in f.payPeople)
                ChoiceChip(
                  avatar: Icon(Icons.person_rounded, size: 18, color: personColor(f, p.id)),
                  label: Text(p.name),
                  selected: _by == p.id,
                  showCheckmark: false,
                  selectedColor: scheme.secondaryContainer,
                  side: BorderSide(color: _by == p.id ? scheme.primary : scheme.outlineVariant),
                  onSelected: _busy ? null : (_) => setState(() => _by = p.id),
                ),
            ]),
            const SizedBox(height: 16),
            MenuGroup(children: [
              MenuRow(
                icon: Icons.calendar_today_outlined,
                color: FamliqColors.info,
                title: 'Paid on',
                value: _on == today ? 'Today' : dayMonthYear(_on),
                onTap: _busy
                    ? null
                    : () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: DateTime(_on.year, _on.month, _on.day),
                          firstDate: DateTime(2000),
                          lastDate: DateTime(today.year, today.month, today.day),
                        );
                        if (picked != null && mounted) {
                          setState(() => _on = DateTime.utc(picked.year, picked.month, picked.day));
                        }
                      },
              ),
              MenuRow(
                icon: _receipt == null ? Icons.photo_camera_outlined : Icons.check_circle_outline_rounded,
                color: _receipt == null ? FamliqColors.muted : FamliqColors.success,
                title: 'Receipt',
                subtitle: _receipt == null
                    ? (widget.due.record?.receiptDocId != null ? 'Saved in the Vault · tap to replace' : 'Optional · photo or PDF')
                    : 'Goes to Vault › Bills',
                onTap: _busy
                    ? null
                    : () async {
                        final picked = await pickPhotoOrPdf(context);
                        if (picked != null && mounted) setState(() => _receipt = picked);
                      },
              ),
            ]),
            const SizedBox(height: 22),
            BusyButton(label: 'Confirm', busy: _busy, onPressed: _confirm),
          ]),
        ),
      ),
    );
  }
}

Widget _label(BuildContext context, String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(text, style: TextStyle(fontSize: 15, color: Theme.of(context).colorScheme.onSurfaceVariant)),
    );

/// Home — Pay tracker at a glance: late payments first, else the next one due.
class PayHomeCard extends StatelessWidget {
  const PayHomeCard({super.key, required this.family, required this.onTap});
  final FamilyController family;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = family.paySummaryNow();
    final next = s.upcoming.isEmpty ? null : s.upcoming.first;
    final late = s.late.length;
    final subtitle = late > 0
        ? '$late ${late == 1 ? 'payment' : 'payments'} late'
        : next == null
            ? 'Nothing due in the next two months'
            : 'Next: ${next.item.title} · ${shortDay(next.dueOn)}';
    return ValueListenableBuilder<bool>(
      valueListenable: PayPrefs.hideAmounts,
      builder: (context, hide, _) => SoftCard(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(children: [
          IconBadge(late > 0 ? Icons.bolt_rounded : Icons.account_balance_wallet_outlined,
              color: late > 0 ? FamliqColors.danger : FamliqColors.success, size: 48),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Pay tracker', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, color: late > 0 ? FamliqColors.danger : scheme.onSurfaceVariant)),
            ]),
          ),
          if (!hide && (late > 0 || next != null)) ...[
            const SizedBox(width: 8),
            MoneyText(late > 0 ? s.late.fold<double>(0, (t, d) => t + d.amount) : next!.amount, currency: family.currency),
          ] else
            Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
        ]),
      ),
    );
  }
}
