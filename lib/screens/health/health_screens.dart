import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/calendar.dart';
import '../../data/health.dart';
import '../../data/models.dart';
import '../../state/family_controller.dart';
import '../../theme.dart';
import '../../widgets/calendar_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/people.dart';
import '../../widgets/vault_widgets.dart';
import '../event_detail_screen.dart';
import '../event_editor_screen.dart';
import '../vault_add.dart';
import '../vault_folder_screen.dart';
import 'medicine_screens.dart';

void _push(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

/// HE6 — New visit: a health event on the family calendar.
Future<void> openNewVisit(BuildContext context, FamilyController f, {String? personId}) async {
  final saved = await Navigator.of(context).push<bool>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => EventEditorScreen(
      family: f,
      category: EventCategory.health,
      forIds: personId == null ? null : {personId},
      titleSuggestions: const ['Check-up', 'Dentist', 'Eye test', 'Vaccine', 'Specialist'],
      screenTitle: 'New visit',
    ),
  ));
  if (saved == true && context.mounted) showMessage(context, 'Visit added — it’s on the family calendar too.');
}

Future<void> _call(BuildContext context, String number) async {
  final ok = await launchUrl(Uri(scheme: 'tel', path: number.replaceAll(' ', '')));
  if (!ok && context.mounted) showMessage(context, 'Couldn’t start a call on this device.');
}

/// HE1 — Health home · HE9 — empty.
class HealthHomeScreen extends StatelessWidget {
  const HealthHomeScreen({super.key, required this.family});
  final FamilyController family;

  Future<void> _add(BuildContext context) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Add to Health', style: Theme.of(sheet).textTheme.titleLarge),
            const SizedBox(height: 14),
            MenuGroup(children: [
              MenuRow(icon: Icons.medication_outlined, color: FamliqColors.danger, title: 'A medicine',
                  subtitle: 'With daily times', onTap: () => Navigator.of(sheet).pop('medicine')),
              MenuRow(icon: Icons.medical_services_outlined, title: 'A visit',
                  subtitle: 'Dentist, check-up, vaccine', onTap: () => Navigator.of(sheet).pop('visit')),
              MenuRow(icon: Icons.vaccines_outlined, color: FamliqColors.success, title: 'A vaccination',
                  subtitle: 'Given or due', onTap: () => Navigator.of(sheet).pop('vaccine')),
              MenuRow(icon: Icons.description_outlined, color: FamliqColors.info, title: 'A report',
                  subtitle: 'Photo or PDF, saved in the Vault', onTap: () => Navigator.of(sheet).pop('report')),
            ]),
          ]),
        ),
      ),
    );
    if (!context.mounted || choice == null) return;
    switch (choice) {
      case 'medicine':
        await openMedicineEditor(context, family);
      case 'visit':
        await openNewVisit(context, family);
      case 'vaccine':
        await openVaccinationEditor(context, family);
      case 'report':
        await startAddDocument(context, family, folder: VaultFolder.medical);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: SubPageBar(
          title: 'Health',
          action: RoundIconButton(icon: Icons.add_rounded, tooltip: 'Add', onPressed: () => _add(context)),
        ),
        body: ListenableBuilder(
          listenable: family,
          builder: (context, _) {
            final f = family;
            final data = f.data;
            if (data == null) return const Center(child: CircularProgressIndicator());
            final scheme = Theme.of(context).colorScheme;
            final today = f.dosesToday();
            final given = today.where((s) => s.state == DoseState.given).length;
            final visits = f.healthVisits();
            final empty = f.medicines.isEmpty && f.vaccinations.isEmpty && visits.isEmpty && data.health.isEmpty;
            return RefreshIndicator(
              onRefresh: f.load,
              child: PageBody(children: [
                if (empty) ...[
                  const SizedBox(height: 30),
                  const Center(child: IconBadge(Icons.monitor_heart_outlined, color: FamliqColors.danger, size: 96)),
                  const SizedBox(height: 24),
                  Text('Keep everyone’s health in one place',
                      textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 10),
                  Text('Medicines with daily times, visits, allergies, vaccinations and reports — for each person in the family.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, height: 1.4, color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    onPressed: () => openMedicineEditor(context, f),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add a medicine'),
                  ),
                  const SizedBox(height: 18),
                ] else ...[
                  SoftCard(
                    padding: const EdgeInsets.all(18),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Today’s medicines', style: TextStyle(color: scheme.onSurfaceVariant)),
                          const SizedBox(height: 4),
                          Text.rich(TextSpan(children: [
                            TextSpan(text: '$given', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700)),
                            TextSpan(text: ' of ${today.length} given', style: TextStyle(color: scheme.onSurfaceVariant)),
                          ])),
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: today.isEmpty ? 0 : given / today.length,
                              minHeight: 8,
                              color: FamliqColors.danger,
                              backgroundColor: scheme.outlineVariant.withValues(alpha: 0.5),
                            ),
                          ),
                        ]),
                      ),
                      const SizedBox(width: 16),
                      const IconBadge(Icons.medication_outlined, color: FamliqColors.danger, size: 52),
                    ]),
                  ),
                  if (today.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SoftCard(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(children: [
                        for (var i = 0; i < today.length; i++) ...[
                          if (i > 0) const Divider(indent: 78, endIndent: 18),
                          DoseRow(family: f, slot: today[i]),
                        ],
                      ]),
                    ),
                  ],
                  GroupHeading('Next visit',
                      trailing: TextButton(onPressed: () => _push(context, VisitsScreen(family: f)), child: const Text('All visits'))),
                  if (visits.isEmpty)
                    SoftCard(
                      onTap: () => openNewVisit(context, f),
                      padding: const EdgeInsets.all(18),
                      child: const Row(children: [
                        IconBadge(Icons.medical_services_outlined, size: 44),
                        SizedBox(width: 14),
                        Expanded(child: Text('No visits planned. Tap to add one.', style: TextStyle(fontSize: 15))),
                      ]),
                    )
                  else
                    _VisitCard(family: f, item: visits.first),
                ],
                GroupHeading('Family',
                    trailing: Text('${f.people.length}', style: TextStyle(color: scheme.onSurfaceVariant))),
                SizedBox(
                  height: 132,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: f.people.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (context, i) {
                      final p = f.people[i];
                      final meds = f.medicinesOf(p.id).where((m) => !m.finishedBy(f.familyToday())).length;
                      final allergies = f.healthOf(p.id)?.allergies ?? const [];
                      return SizedBox(
                        width: 150,
                        child: SoftCard(
                          onTap: () => _push(context, PersonHealthScreen(family: f, personId: p.id)),
                          padding: const EdgeInsets.all(14),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            PersonDot(family: f, id: p.id, size: 44),
                            const Spacer(),
                            Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                            Text(
                              allergies.isNotEmpty && meds == 0
                                  ? 'Allergy: ${allergies.first}'
                                  : '$meds ${meds == 1 ? 'medicine' : 'medicines'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                            ),
                          ]),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 18),
                MenuGroup(children: [
                  MenuRow(
                    icon: Icons.medication_outlined,
                    color: FamliqColors.danger,
                    title: 'Medicines',
                    value: '${f.medicines.where((m) => !m.finishedBy(f.familyToday())).length}',
                    onTap: () => _push(context, MedicinesScreen(family: f)),
                  ),
                  MenuRow(
                    icon: Icons.medical_services_outlined,
                    title: 'Visits',
                    value: '${visits.length}',
                    onTap: () => _push(context, VisitsScreen(family: f)),
                  ),
                  MenuRow(
                    icon: Icons.vaccines_outlined,
                    color: FamliqColors.success,
                    title: 'Vaccinations',
                    value: '${f.vaccinations.length}',
                    onTap: () => _push(context, VaccinationsScreen(family: f)),
                  ),
                  MenuRow(
                    icon: Icons.description_outlined,
                    color: FamliqColors.info,
                    title: 'Reports',
                    subtitle: 'Kept in the Vault’s Medical folder',
                    value: '${f.vault.where((d) => d.folder == VaultFolder.medical).length}',
                    onTap: () => _push(context, VaultFolderScreen(family: f, folder: VaultFolder.medical)),
                  ),
                ]),
              ]),
            );
          },
        ),
      );
}

class _VisitCard extends StatelessWidget {
  const _VisitCard({required this.family, required this.item});
  final FamilyController family;
  final CalItem item;

  @override
  Widget build(BuildContext context) {
    final now = family.familyNow();
    final days = dayOf(item.start).difference(dayOf(now)).inDays;
    final who = item.forIds.isEmpty ? null : item.forIds.map(family.nameFor).join(', ');
    return SoftCard(
      onTap: () => _push(context, EventDetailScreen(family: family, item: item)),
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      child: Row(children: [
        IconBadge(itemIcon(item), color: itemColor(item), size: 48),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text([item.title, if (who != null) who].join(' · '),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            Text(
              [
                '${weekdayShort[item.start.weekday - 1]} ${item.start.day} ${monthNames[item.start.month - 1].substring(0, 3)}',
                if (!item.allDay) clock(item.start),
                if (item.location != null) item.location!,
              ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ]),
        ),
        StatusPill(days <= 0 ? 'Today' : (days == 1 ? 'Tomorrow' : 'in $days days'), color: FamliqColors.info),
      ]),
    );
  }
}

/// HE5 — Visits: upcoming and past health appointments.
class VisitsScreen extends StatefulWidget {
  const VisitsScreen({super.key, required this.family});
  final FamilyController family;

  @override
  State<VisitsScreen> createState() => _VisitsScreenState();
}

class _VisitsScreenState extends State<VisitsScreen> {
  bool _past = false;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: SubPageBar(
          title: 'Visits',
          action: RoundIconButton(icon: Icons.add_rounded, tooltip: 'New visit', onPressed: () => openNewVisit(context, widget.family)),
        ),
        body: ListenableBuilder(
          listenable: widget.family,
          builder: (context, _) {
            final f = widget.family;
            final visits = f.healthVisits(past: _past);
            final months = <String, List<CalItem>>{};
            for (final v in visits) {
              months.putIfAbsent('${monthNames[v.start.month - 1]} ${v.start.year}', () => []).add(v);
            }
            return PageBody(children: [
              Segmented(labels: const ['Upcoming', 'Past'], index: _past ? 1 : 0, onChanged: (i) => setState(() => _past = i == 1)),
              if (visits.isEmpty) ...[
                const SizedBox(height: 16),
                SoftCard(
                  padding: const EdgeInsets.all(18),
                  child: Text(_past ? 'No past visits in the last year.' : 'No visits planned. Tap + to add one.',
                      style: const TextStyle(fontSize: 15)),
                ),
              ],
              for (final entry in months.entries) ...[
                GroupHeading(entry.key),
                for (final v in entry.value) ...[_VisitCard(family: f, item: v), const SizedBox(height: 10)],
              ],
            ]);
          },
        ),
      );
}

/// HE2 — A person's health.
class PersonHealthScreen extends StatelessWidget {
  const PersonHealthScreen({super.key, required this.family, required this.personId});
  final FamilyController family;
  final String personId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: family,
        builder: (context, _) {
          final f = family;
          final scheme = Theme.of(context).colorScheme;
          final h = f.healthOf(personId);
          final age = f.ageOf(personId);
          final meds = f.medicinesOf(personId).where((m) => !m.finishedBy(f.familyToday())).toList();
          final visits = f.healthVisits().where((v) => v.forIds.contains(personId)).toList();
          final vaccines = f.vaccinations.where((v) => v.personId == personId).toList();
          final reports = f.vault.where((d) => d.folder == VaultFolder.medical && d.belongsTo == personId).length;
          String measure(double? v, String unit) => v == null ? '—' : '${v % 1 == 0 ? v.toInt() : v} $unit';
          return Scaffold(
            appBar: SubPageBar(
              title: '',
              action: f.canEditHealth(personId)
                  ? RoundIconButton(
                      icon: Icons.edit_outlined,
                      tooltip: 'Edit health details',
                      onPressed: () => _push(context, HealthProfileEditor(family: f, personId: personId)),
                    )
                  : null,
            ),
            body: PageBody(children: [
              Row(children: [
                PersonDot(family: f, id: personId, size: 64),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(f.labelFor(personId) == 'You' ? f.displayName : f.nameFor(personId),
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: 28)),
                    Text([
                      if (age != null) '$age ${age == 1 ? 'year' : 'years'}',
                      if (f.isChild(personId)) 'Child' else 'Adult',
                      if ((h?.doctorName ?? '').isNotEmpty) h!.doctorName!,
                    ].join(' · '), style: TextStyle(color: scheme.onSurfaceVariant)),
                  ]),
                ),
              ]),
              const SizedBox(height: 18),
              Row(children: [
                for (final (label, value) in [
                  ('Blood', h?.bloodType ?? '—'),
                  ('Height', measure(h?.heightCm, 'cm')),
                  ('Weight', measure(h?.weightKg, 'kg')),
                ]) ...[
                  if (label != 'Blood') const SizedBox(width: 10),
                  Expanded(
                    child: SoftCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(label, style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                        const SizedBox(height: 4),
                        Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ),
                ],
              ]),
              const SizedBox(height: 14),
              SoftCard(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Allergies', style: TextStyle(color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  if ((h?.allergies ?? const []).isEmpty)
                    const Text('None recorded', style: TextStyle(fontSize: 15))
                  else
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final a in h!.allergies) StatusPill(a, color: FamliqColors.danger),
                    ]),
                ]),
              ),
              const SizedBox(height: 14),
              MenuGroup(children: [
                MenuRow(
                  icon: Icons.medication_outlined,
                  color: FamliqColors.danger,
                  title: 'Medicines',
                  subtitle: meds.isEmpty ? 'None right now' : meds.map((m) => m.name).join(', '),
                  value: '${meds.length}',
                  onTap: () => _push(context, MedicinesScreen(family: f, personId: personId)),
                ),
                MenuRow(
                  icon: Icons.medical_services_outlined,
                  title: 'Visits',
                  subtitle: visits.isEmpty
                      ? 'None planned'
                      : 'Next: ${visits.first.title} ${weekdayShort[visits.first.start.weekday - 1]} ${visits.first.start.day} ${monthNames[visits.first.start.month - 1].substring(0, 3)}',
                  value: '${visits.length}',
                  onTap: () => _push(context, VisitsScreen(family: f)),
                ),
                MenuRow(
                  icon: Icons.vaccines_outlined,
                  color: FamliqColors.success,
                  title: 'Vaccinations',
                  subtitle: vaccines.any((v) => vaccineState(v, f.familyToday()) != VaccineState.done) ? 'Something is due' : 'Up to date',
                  value: '${vaccines.length}',
                  onTap: () => _push(context, VaccinationsScreen(family: f, personId: personId)),
                ),
                MenuRow(
                  icon: Icons.description_outlined,
                  color: FamliqColors.info,
                  title: 'Reports',
                  subtitle: 'Medical folder in the Vault',
                  value: '$reports',
                  onTap: () => _push(context, VaultFolderScreen(family: f, folder: VaultFolder.medical)),
                ),
              ]),
              const SizedBox(height: 14),
              MenuGroup(children: [
                MenuRow(
                  icon: Icons.emergency_outlined,
                  color: FamliqColors.danger,
                  title: 'Emergency card',
                  subtitle: 'Allergies, blood type, medicines, who to call',
                  onTap: () => _push(context, EmergencyCardScreen(family: f, personId: personId)),
                ),
              ]),
            ]),
          );
        },
      );
}

/// HE13 — Emergency card.
class EmergencyCardScreen extends StatelessWidget {
  const EmergencyCardScreen({super.key, required this.family, required this.personId});
  final FamilyController family;
  final String personId;

  String _text(FamilyController f) {
    final h = f.healthOf(personId);
    final age = f.ageOf(personId);
    final meds = f.medicinesOf(personId).where((m) => !m.finishedBy(f.familyToday()));
    final contacts = [
      for (final p in f.people.where((p) => !p.isChild))
        if ((f.phoneOf(p.id) ?? '').isNotEmpty) '${f.nameFor(p.id)}: ${f.phoneOf(p.id)}',
      if ((h?.doctorPhone ?? '').isNotEmpty) '${h?.doctorName ?? 'Doctor'}: ${h!.doctorPhone}',
    ];
    return [
      'EMERGENCY CARD — ${f.nameFor(personId)}${age == null ? '' : ' ($age)'}',
      if (h?.bloodType != null) 'Blood type: ${h!.bloodType}',
      'Allergies: ${(h?.allergies ?? const []).isEmpty ? 'none recorded' : h!.allergies.join(', ')}',
      'Medicines: ${meds.isEmpty ? 'none' : meds.map((m) => [m.name, if ((m.dose ?? '').isNotEmpty) m.dose!].join(' ')).join(', ')}',
      if (contacts.isNotEmpty) 'Call: ${contacts.join(' · ')}',
      '— from Famliq',
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: family,
        builder: (context, _) {
          final f = family;
          final scheme = Theme.of(context).colorScheme;
          final h = f.healthOf(personId);
          final age = f.ageOf(personId);
          final meds = f.medicinesOf(personId).where((m) => !m.finishedBy(f.familyToday())).toList();
          final adults = [for (final p in f.people.where((p) => !p.isChild)) if ((f.phoneOf(p.id) ?? '').isNotEmpty) p];
          return Scaffold(
            appBar: SubPageBar(
              title: 'Emergency card',
              action: RoundIconButton(
                icon: Icons.ios_share_rounded,
                tooltip: 'Share as text',
                onPressed: () => SharePlus.instance.share(ShareParams(text: _text(f), subject: 'Emergency card')),
              ),
            ),
            body: PageBody(children: [
              SoftCard(
                color: FamliqColors.danger.withValues(alpha: 0.08),
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    PersonDot(family: f, id: personId, size: 52),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(f.nameFor(personId) == 'Family member' ? f.displayName : f.nameFor(personId),
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                        Text([if (age != null) '$age years', if (h?.bloodType != null) 'Blood ${h!.bloodType}'].join(' · '),
                            style: TextStyle(color: scheme.onSurfaceVariant)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  const Text('ALLERGIES', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: FamliqColors.danger, letterSpacing: 0.6)),
                  Text((h?.allergies ?? const []).isEmpty ? 'None recorded' : h!.allergies.join(' · '),
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  const Text('MEDICINES', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: FamliqColors.danger, letterSpacing: 0.6)),
                  Text(meds.isEmpty ? 'None' : meds.map((m) => [m.name, if ((m.dose ?? '').isNotEmpty) m.dose!].join(' ')).join(' · '),
                      style: const TextStyle(fontSize: 17)),
                ]),
              ),
              const GroupHeading('Call'),
              if (adults.isEmpty && (h?.doctorPhone ?? '').isEmpty)
                SoftCard(
                  padding: const EdgeInsets.all(18),
                  child: Text('No phone numbers yet. Each adult can add theirs in More › Edit profile.',
                      style: TextStyle(color: scheme.onSurfaceVariant)),
                )
              else
                MenuGroup(children: [
                  for (final p in adults)
                    MenuRow(
                      icon: Icons.call_outlined,
                      color: FamliqColors.success,
                      title: f.nameFor(p.id),
                      subtitle: f.phoneOf(p.id),
                      trailing: IconButton(
                        tooltip: 'Call',
                        icon: const Icon(Icons.call_rounded, color: FamliqColors.success),
                        onPressed: () => _call(context, f.phoneOf(p.id)!),
                      ),
                    ),
                  if ((h?.doctorPhone ?? '').isNotEmpty)
                    MenuRow(
                      icon: Icons.medical_services_outlined,
                      title: h?.doctorName ?? 'Doctor',
                      subtitle: h!.doctorPhone,
                      trailing: IconButton(
                        tooltip: 'Call',
                        icon: const Icon(Icons.call_rounded, color: FamliqColors.success),
                        onPressed: () => _call(context, h!.doctorPhone!),
                      ),
                    ),
                ]),
              const SizedBox(height: 16),
              SoftCard(
                color: scheme.secondaryContainer,
                padding: const EdgeInsets.all(16),
                child: const Text('Share sends this card as text, e.g. to a school or a babysitter.',
                    style: TextStyle(fontSize: 15, height: 1.35)),
              ),
            ]),
          );
        },
      );
}

/// HE14 — Edit health details.
class HealthProfileEditor extends StatefulWidget {
  const HealthProfileEditor({super.key, required this.family, required this.personId});
  final FamilyController family;
  final String personId;

  @override
  State<HealthProfileEditor> createState() => _HealthProfileEditorState();
}

class _HealthProfileEditorState extends State<HealthProfileEditor> {
  FamilyController get f => widget.family;
  late final HealthProfile? _h = f.healthOf(widget.personId);
  late String? _blood = _h?.bloodType;
  late DateTime? _born = _h?.bornOn ?? f.data?.child(widget.personId)?.bornOn;
  late final _height = TextEditingController(text: _fmt(_h?.heightCm));
  late final _weight = TextEditingController(text: _fmt(_h?.weightKg));
  late final _doctor = TextEditingController(text: _h?.doctorName ?? '');
  late final _doctorPhone = TextEditingController(text: _h?.doctorPhone ?? '');
  final _allergy = TextEditingController();
  late final List<String> _allergies = [...?_h?.allergies];
  bool _busy = false;

  static String _fmt(double? v) => v == null ? '' : (v % 1 == 0 ? '${v.toInt()}' : '$v');

  @override
  void dispose() {
    for (final c in [_height, _weight, _doctor, _doctorPhone, _allergy]) {
      c.dispose();
    }
    super.dispose();
  }

  void _addAllergy() {
    final a = _allergy.text.trim();
    if (a.isEmpty || _allergies.contains(a) || _allergies.length >= 20) return;
    setState(() {
      _allergies.add(a);
      _allergy.clear();
    });
  }

  Future<void> _save() async {
    final navigator = Navigator.of(context);
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
      await f.saveHealthProfile(HealthProfile(
        personId: widget.personId,
        bloodType: _blood,
        bornOn: _born,
        heightCm: double.tryParse(_height.text.trim().replaceAll(',', '.')),
        weightKg: double.tryParse(_weight.text.trim().replaceAll(',', '.')),
        allergies: _allergies,
        doctorName: _doctor.text,
        doctorPhone: _doctorPhone.text,
      ));
    });
    if (ok) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget label(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(t, style: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant)),
        );
    return Scaffold(
      appBar: SubPageBar(
        title: '${f.nameFor(widget.personId) == 'Family member' ? 'My' : '${f.nameFor(widget.personId)}’s'} health',
        action: _busy
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2))
            : TextButton(onPressed: _save, child: const Text('Save')),
      ),
      body: PageBody(children: [
        label('Blood type'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final b in const ['O+', 'O-', 'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-'])
            ChoiceChip(
              label: Text(b),
              selected: _blood == b,
              showCheckmark: false,
              selectedColor: scheme.secondaryContainer,
              onSelected: _busy ? null : (on) => setState(() => _blood = on ? b : null),
            ),
        ]),
        const SizedBox(height: 16),
        MenuGroup(children: [
          MenuRow(
            icon: Icons.cake_outlined,
            color: FamliqColors.warning,
            title: 'Born',
            value: _born == null ? 'Add' : shortDate(_born!),
            onTap: _busy
                ? null
                : () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _born == null ? DateTime(2015) : DateTime(_born!.year, _born!.month, _born!.day),
                      firstDate: DateTime(1920),
                      lastDate: DateTime.now(),
                    );
                    if (picked != null && mounted) setState(() => _born = DateTime.utc(picked.year, picked.month, picked.day));
                  },
          ),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              label('Height (cm)'),
              TextField(controller: _height, enabled: !_busy, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              label('Weight (kg)'),
              TextField(controller: _weight, enabled: !_busy, keyboardType: const TextInputType.numberWithOptions(decimal: true)),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        label('Allergies'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final a in _allergies)
            InputChip(label: Text(a), onDeleted: _busy ? null : () => setState(() => _allergies.remove(a))),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _allergy,
              enabled: !_busy,
              maxLength: 40,
              decoration: const InputDecoration(hintText: 'e.g. Peanuts', counterText: ''),
              onSubmitted: (_) => _addAllergy(),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(onPressed: _busy ? null : _addAllergy, child: const Text('Add')),
        ]),
        const SizedBox(height: 16),
        label('Doctor'),
        TextField(controller: _doctor, enabled: !_busy, maxLength: 80,
            decoration: const InputDecoration(hintText: 'e.g. Dr. Sara Haddad · Smile Clinic', counterText: '')),
        const SizedBox(height: 10),
        TextField(controller: _doctorPhone, enabled: !_busy, keyboardType: TextInputType.phone,
            decoration: const InputDecoration(hintText: 'Doctor’s phone, e.g. +971 6 555 0100')),
        const SizedBox(height: 22),
        BusyButton(label: 'Save', busy: _busy, onPressed: _save),
      ]),
    );
  }
}

/// HE11 — Vaccinations.
class VaccinationsScreen extends StatefulWidget {
  const VaccinationsScreen({super.key, required this.family, this.personId});
  final FamilyController family;
  final String? personId;

  @override
  State<VaccinationsScreen> createState() => _VaccinationsScreenState();
}

class _VaccinationsScreenState extends State<VaccinationsScreen> {
  late String? _person = widget.personId;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: SubPageBar(
          title: 'Vaccinations',
          action: RoundIconButton(
            icon: Icons.add_rounded,
            tooltip: 'Add a vaccination',
            onPressed: () => openVaccinationEditor(context, widget.family, personId: _person),
          ),
        ),
        body: ListenableBuilder(
          listenable: widget.family,
          builder: (context, _) {
            final f = widget.family;
            final scheme = Theme.of(context).colorScheme;
            final today = f.familyToday();
            final list = f.vaccinations.where((v) => _person == null || v.personId == _person).toList()
              ..sort((a, b) {
                final x = a.dueOn ?? a.givenOn!, y = b.dueOn ?? b.givenOn!;
                return y.compareTo(x);
              });
            final due = list.where((v) {
              final s = vaccineState(v, today);
              return s == VaccineState.due || s == VaccineState.overdue;
            }).toList();
            return PageBody(children: [
              PeopleChips(
                family: f,
                selected: {if (_person != null) _person!},
                onChanged: (s) => setState(() => _person = s.first),
                extra: ChoiceChip(
                  label: const Text('Everyone'),
                  selected: _person == null,
                  showCheckmark: false,
                  selectedColor: scheme.secondaryContainer,
                  onSelected: (_) => setState(() => _person = null),
                ),
              ),
              const SizedBox(height: 16),
              for (final v in due) ...[
                SoftCard(
                  color: FamliqColors.warning.withValues(alpha: 0.08),
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    const IconBadge(Icons.vaccines_outlined, color: FamliqColors.warning, size: 44),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${v.name} ${vaccineState(v, today) == VaccineState.overdue ? 'overdue' : 'due'}',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                        Text('${f.nameFor(v.personId)} · ${shortDate(v.dueOn!)}', style: TextStyle(color: scheme.onSurfaceVariant)),
                      ]),
                    ),
                    TextButton(onPressed: () => openNewVisit(context, f, personId: v.personId), child: const Text('Book')),
                  ]),
                ),
                const SizedBox(height: 10),
              ],
              if (list.isEmpty)
                SoftCard(
                  padding: const EdgeInsets.all(18),
                  child: const Text('No vaccinations recorded. Tap + to add one.', style: TextStyle(fontSize: 15)),
                )
              else
                SoftCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    for (var i = 0; i < list.length; i++) ...[
                      if (i > 0) const Divider(indent: 78, endIndent: 18),
                      _vaccineRow(context, f, list[i], today),
                    ],
                  ]),
                ),
            ]);
          },
        ),
      );

  Widget _vaccineRow(BuildContext context, FamilyController f, Vaccination v, DateTime today) {
    final s = vaccineState(v, today);
    final (label, color) = switch (s) {
      VaccineState.done => ('Done', FamliqColors.success),
      VaccineState.due => ('Due', FamliqColors.warning),
      VaccineState.overdue => ('Overdue', FamliqColors.danger),
      VaccineState.planned => ('Planned', FamliqColors.info),
    };
    final whenText = v.givenOn != null && s == VaccineState.done
        ? shortDate(v.givenOn!)
        : (v.dueOn != null ? 'Due ${shortDate(v.dueOn!)}' : shortDate(v.givenOn!));
    return InkWell(
      onTap: () => openVaccinationEditor(context, f, vaccination: v),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
        child: Row(children: [
          IconBadge(Icons.vaccines_outlined, color: color, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(v.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              Text('${f.nameFor(v.personId)} · $whenText',
                  style: TextStyle(fontSize: 14, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ]),
          ),
          StatusPill(label, color: color),
        ]),
      ),
    );
  }
}

Future<void> openVaccinationEditor(BuildContext context, FamilyController f, {Vaccination? vaccination, String? personId}) =>
    Navigator.of(context).push<void>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => VaccinationEditor(family: f, vaccination: vaccination, personId: personId),
    ));

/// HE15 — Add / edit vaccination.
class VaccinationEditor extends StatefulWidget {
  const VaccinationEditor({super.key, required this.family, this.vaccination, this.personId});
  final FamilyController family;
  final Vaccination? vaccination;
  final String? personId;

  @override
  State<VaccinationEditor> createState() => _VaccinationEditorState();
}

class _VaccinationEditorState extends State<VaccinationEditor> {
  FamilyController get f => widget.family;
  late final _name = TextEditingController(text: widget.vaccination?.name ?? '');
  late String _person = widget.vaccination?.personId ?? widget.personId ?? f.userId;
  late DateTime? _given = widget.vaccination == null ? f.familyToday() : widget.vaccination!.givenOn;
  late DateTime? _due = widget.vaccination?.dueOn;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime? initial) async {
    final i = initial ?? f.familyToday();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(i.year, i.month, i.day),
      firstDate: DateTime(1990),
      lastDate: DateTime(2100),
    );
    return picked == null ? null : DateTime.utc(picked.year, picked.month, picked.day);
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Name the vaccine');
      return;
    }
    if (_given == null && _due == null) {
      setState(() => _error = 'Add when it was given or when it’s due');
      return;
    }
    setState(() => _error = null);
    final navigator = Navigator.of(context);
    final v = Vaccination(id: widget.vaccination?.id ?? '', personId: _person, name: _name.text, givenOn: _given, dueOn: _due);
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b),
        () => f.saveVaccination(v, isNew: widget.vaccination == null));
    if (ok) navigator.pop();
  }

  Future<void> _delete() async {
    final navigator = Navigator.of(context);
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () => f.deleteVaccination(widget.vaccination!));
    if (ok) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: SubPageBar(
        title: widget.vaccination == null ? 'Add vaccination' : 'Vaccination',
        close: true,
        action: _busy
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2))
            : TextButton(onPressed: _save, child: const Text('Save')),
      ),
      body: PageBody(children: [
        PeopleChips(family: f, selected: {_person}, enabled: !_busy, onChanged: (s) => setState(() => _person = s.first)),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          enabled: !_busy,
          autofocus: widget.vaccination == null,
          maxLength: 80,
          decoration: InputDecoration(labelText: 'Vaccine', errorText: _error, counterText: ''),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final n in const ['Flu', 'MMR', 'Tetanus', 'Hepatitis B', 'Polio', 'COVID-19'])
            ActionChip(label: Text(n), onPressed: _busy ? null : () => setState(() => _name.text = n)),
        ]),
        const SizedBox(height: 18),
        MenuGroup(children: [
          MenuRow(
            icon: Icons.event_available_outlined,
            color: FamliqColors.success,
            title: 'Given on',
            value: _given == null ? 'Not yet' : shortDate(_given!),
            onTap: _busy ? null : () async {
              final d = await _pick(_given);
              if (d != null && mounted) setState(() => _given = d);
            },
          ),
          if (_given != null)
            MenuRow(icon: Icons.event_busy_outlined, color: FamliqColors.muted, title: 'Not given yet',
                onTap: _busy ? null : () => setState(() => _given = null)),
          MenuRow(
            icon: Icons.repeat_rounded,
            color: FamliqColors.teal,
            title: 'Next dose due',
            value: _due == null ? 'None' : shortDate(_due!),
            onTap: _busy ? null : () async {
              final d = await _pick(_due ?? (_given ?? f.familyToday()).add(const Duration(days: 365)));
              if (d != null && mounted) setState(() => _due = d);
            },
          ),
          if (_due != null)
            MenuRow(icon: Icons.event_busy_outlined, color: FamliqColors.muted, title: 'No next dose',
                onTap: _busy ? null : () => setState(() => _due = null)),
        ]),
        const SizedBox(height: 10),
        Text('Tip: keep a photo of the vaccination card in the Vault’s Medical folder.',
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
        const SizedBox(height: 22),
        BusyButton(label: 'Save', busy: _busy, onPressed: _save),
        if (widget.vaccination != null) ...[
          const SizedBox(height: 10),
          TextButton(
            onPressed: _busy ? null : _delete,
            child: const Text('Delete', style: TextStyle(color: FamliqColors.danger)),
          ),
        ],
      ]),
    );
  }
}
