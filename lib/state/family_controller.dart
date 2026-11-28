import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../data/calendar.dart';
import '../data/famliq_api.dart';
import '../data/health.dart';
import '../data/models.dart';
import '../data/pay.dart';

/// One place for the selected family and its data, shared by every tab and sub-page.
class FamilyController extends ChangeNotifier {
  FamilyController({
    required this.api,
    required List<Family> families,
    required this.userId,
    required this.email,
    required this.reloadFamilies,
    String? myName,
    FamilySnapshot? data,
  })  : _families = families,
        _familyId = families.first.id,
        _myName = myName,
        _data = data;

  final FamliqApi api;
  final String userId;
  final String email;

  /// Re-reads the family list (after creating, joining or deleting a family).
  final Future<void> Function({String? select}) reloadFamilies;

  List<Family> _families;
  String _familyId;
  FamilySnapshot? _data;
  Object? _error;
  bool _loading = false;
  String? _myName;
  int _request = 0;

  List<Family> get families => _families;
  Family get family => _families.firstWhere((f) => f.id == _familyId, orElse: () => _families.first);
  FamilySnapshot? get data => _data;
  Object? get error => _error;
  bool get loading => _loading;
  bool get isOwner => family.ownerId == userId;

  /// '' when not set; null when the server has no names yet.
  String? get myName => _myName;
  bool get namesSupported => _myName != null;
  String get displayName => (_myName ?? '').trim().isEmpty ? 'Add your name' : _myName!.trim();
  String get roleLabel => isOwner ? 'Organizer' : 'Member';

  List<Pickup> get needsMe => (_data?.pickups ?? const <Pickup>[])
      .where((p) => p.assigneeId == userId && p.status == PickupStatus.pending)
      .toList();

  /// Pickups to answer plus payments that need this adult (late or due soon).
  int get needsMeCount => needsMe.length + paymentsForMe().length;

  String nameFor(String id) => _data?.nameFor(id, ownerId: family.ownerId) ?? 'Family member';
  String labelFor(String id) =>
      _data?.memberLabel(id, currentUserId: userId, ownerId: family.ownerId) ?? (id == userId ? 'You' : 'Family member');

  void updateFamilies(List<Family> families, {String? select}) {
    if (families.isEmpty) return;
    _families = families;
    if (select != null && families.any((f) => f.id == select)) {
      _familyId = select;
    } else if (!families.any((f) => f.id == _familyId)) {
      _familyId = families.first.id;
    }
    load();
  }

  void select(String familyId) {
    if (familyId == _familyId) return;
    _familyId = familyId;
    _data = null;
    load();
  }

  Future<void> load() async {
    final request = ++_request;
    _loading = true;
    notifyListeners();
    try {
      final results = await Future.wait<Object?>([api.snapshot(family.id), api.myName()]);
      if (request != _request) return; // a newer load (or family switch) started meanwhile
      _data = results[0] as FamilySnapshot;
      _myName = results[1] as String?;
      _error = null;
    } catch (error) {
      if (request != _request) return;
      _error = error;
    } finally {
      if (request == _request) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> setName(String name) async {
    await api.setName(name);
    _myName = name.trim();
    notifyListeners();
    await load();
  }

  Future<void> respond(Pickup pickup, {required bool accept}) async {
    await api.respond(pickup.id, accept: accept);
    await load();
  }

  /// Returns the 16-character code to share.
  Future<String> invite(String email) async {
    final code = await api.invite(family.id, email);
    await load();
    return code;
  }

  Future<void> revoke(Invite invite) async {
    await api.revokeInvite(invite.id);
    await load();
  }

  // ── Calendar ──────────────────────────────────────────────────────────────

  /// The family's current wall time (UTC-naive).
  DateTime familyNow() {
    final d = _data;
    if (d != null) return d.familyNow();
    final n = DateTime.now();
    return DateTime.utc(n.year, n.month, n.day, n.hour, n.minute);
  }

  List<String> get memberIds => [for (final m in _data?.members ?? const <Member>[]) m.userId];

  List<CalItem> itemsBetween(DateTime from, DateTime to) => calendarItems(
        events: _data?.events ?? const [],
        pickups: _data?.pickups ?? const [],
        documents: _data?.vault ?? const [],
        from: from,
        to: to,
      );

  List<CalItem> itemsOn(DateTime day) {
    final d = dayOf(day);
    return itemsBetween(d, d.add(const Duration(days: 1)));
  }

  /// Next things on the calendar from now (for Home's "Coming up").
  List<CalItem> upcoming({int count = 3, int days = 14}) {
    final now = familyNow();
    return itemsBetween(dayOf(now), dayOf(now).add(Duration(days: days)))
        .where((i) => i.allDay ? !i.end.isBefore(dayOf(now)) : i.end.isAfter(now))
        .take(count)
        .toList();
  }

  bool canEdit(FamilyEvent e) => isOwner || e.createdBy == userId;

  Future<String> saveEvent({
    String? eventId,
    required String title,
    required EventCategory category,
    required DateTime start,
    required DateTime end,
    required bool allDay,
    String? location,
    String? notes,
    String? driverId,
    List<String> forIds = const [],
    required bool weekly,
  }) async {
    final id = await api.saveEvent(
      familyId: family.id,
      eventId: eventId,
      title: title,
      category: category,
      localStart: wallParam(start),
      localEnd: wallParam(end),
      allDay: allDay,
      location: location,
      notes: notes,
      driverId: driverId,
      forIds: forIds,
      weekly: weekly,
    );
    await load();
    return id;
  }

  Future<void> deleteEvent(FamilyEvent e) async {
    await api.deleteEvent(e.id);
    await load();
  }

  /// Changes only the driver of an event (CA5 fix).
  Future<void> setDriver(FamilyEvent e, String? driverId) => saveEvent(
        eventId: e.id,
        title: e.title,
        category: e.category,
        start: e.start,
        end: e.end,
        allDay: e.allDay,
        location: e.location,
        notes: e.notes,
        driverId: driverId,
        forIds: e.forIds,
        weekly: e.weekly,
      );

  // ── People: adults and children ─────────────────────────────────────────

  /// Everyone in the family: adults (members) first, then children.
  List<Person> get people => [
        for (final m in _data?.members ?? const <Member>[])
          Person(id: m.userId, name: m.userId == userId ? 'Me' : nameFor(m.userId), isChild: false),
        for (final c in _data?.children ?? const <FamilyChild>[]) Person(id: c.id, name: c.name, isChild: true),
      ];

  bool isChild(String id) => _data?.child(id) != null;
  int? ageOf(String id) {
    final kid = _data?.child(id);
    final born = kid?.bornOn ?? _data?.healthOf(id)?.bornOn;
    if (born == null) return null;
    return FamilyChild(id: id, name: '', bornOn: born).ageOn(familyToday());
  }

  Future<String> saveChild({String? childId, required String name, DateTime? bornOn}) async {
    final id = await api.saveChild(family.id, childId: childId, name: name, bornOn: bornOn == null ? null : dateParam(bornOn));
    await load();
    return id;
  }

  Future<void> deleteChild(String childId) async {
    await api.deleteChild(childId);
    await load();
  }

  bool canRemoveChild(FamilyChild c) => isOwner || c.createdBy == userId;

  String? phoneOf(String id) => _data?.member(id)?.phone;

  Future<void> setPhone(String? phone) async {
    await api.setPhone(phone);
    await load();
  }

  // ── Health ───────────────────────────────────────────────────────────────

  bool canEditHealth(String personId) => personId == userId || isChild(personId) || isOwner;
  HealthProfile? healthOf(String personId) => _data?.healthOf(personId);
  List<Medicine> get medicines => _data?.medicines ?? const [];
  List<DoseLog> get doses => _data?.doses ?? const [];
  List<Vaccination> get vaccinations => _data?.vaccinations ?? const [];
  List<Medicine> medicinesOf(String personId) => [for (final m in medicines) if (m.personId == personId) m];
  List<DoseSlot> dosesToday() => dosesOn(familyToday(), medicines, doses, familyNow());
  bool canEditMedicine(Medicine m) => m.createdBy == userId || isOwner || m.personId == userId;

  /// Upcoming health visits (health-category calendar events), soonest first.
  List<CalItem> healthVisits({bool past = false}) {
    final now = familyNow();
    final from = past ? dayOf(now).subtract(const Duration(days: 365)) : dayOf(now);
    final to = past ? dayOf(now).add(const Duration(days: 1)) : dayOf(now).add(const Duration(days: 365));
    final items = calendarItems(events: _data?.events ?? const [], pickups: const [], from: from, to: to)
        .where((i) => i.category == EventCategory.health && (past ? i.end.isBefore(now) : !i.end.isBefore(now)))
        .toList();
    return past ? items.reversed.toList() : items;
  }

  Future<void> saveHealthProfile(HealthProfile h) async {
    await api.saveHealthProfile(family.id, h);
    await load();
  }

  Future<void> saveMedicine(Medicine m, {bool isNew = false}) async {
    await api.saveMedicine(family.id, m, isNew: isNew);
    await load();
  }

  Future<void> setMedicineActive(Medicine m, bool active) async {
    await api.setMedicineActive(m.id, active);
    await load();
  }

  Future<void> logDose(DoseSlot slot, DoseStatus? status) async {
    await api.logDose(slot.medicine.id, slot.day, slot.time, status?.name);
    await load();
  }

  Future<void> saveVaccination(Vaccination v, {bool isNew = false}) async {
    await api.saveVaccination(family.id, v, isNew: isNew);
    await load();
  }

  Future<void> deleteVaccination(Vaccination v) async {
    await api.deleteVaccination(v.id);
    await load();
  }

  // ── Pay tracker ──────────────────────────────────────────────────────────

  PaySettings get paySettings => _data?.paySettings ?? const PaySettings();
  String get currency => paySettings.currency;
  List<PayItem> get payItems => _data?.payItems ?? const [];
  List<PayRecord> get payRecords => _data?.payRecords ?? const [];

  /// The organizer always sees it; other adults unless the organizer hid it from them.
  bool get canSeePay => isOwner || !paySettings.hiddenFrom.contains(userId);
  bool canEditPay(PayItem i) => isOwner || i.createdBy == userId;
  bool canUndoPay(PayRecord r, PayItem i) =>
      isOwner || r.createdBy == userId || r.paidBy == userId || i.createdBy == userId;

  PayItem? payItem(String id) {
    for (final i in payItems) {
      if (i.id == id) return i;
    }
    return null;
  }

  List<PayRecord> recordsOf(String itemId) =>
      [for (final r in payRecords) if (r.itemId == itemId) r]..sort((a, b) => b.dueOn.compareTo(a.dueOn));

  /// Adults who can see the Pay tracker (they can be the one who pays).
  List<Person> get payPeople => [
        for (final m in _data?.members ?? const <Member>[])
          if (m.userId == family.ownerId || !paySettings.hiddenFrom.contains(m.userId))
            Person(id: m.userId, name: m.userId == userId ? 'Me' : nameFor(m.userId), isChild: false),
      ];

  PaySummary paySummaryNow() => paySummary(payItems, payRecords, familyToday());

  /// Payments that need this adult: late or within the reminder window, paid by them or by no one in particular.
  List<PayDue> paymentsForMe() {
    if (!canSeePay) return const [];
    final today = familyToday();
    final s = paySummaryNow();
    return [
      ...s.late,
      ...s.upcoming.where((d) => d.dueOn.difference(today).inDays <= (d.item.remindDays ?? paySettings.remindDays)),
    ].where((d) => !d.item.autoPay && (d.item.payerId == null || d.item.payerId == userId)).toList();
  }

  Future<String> savePayItem(PayItem i, {bool isNew = false}) async {
    final id = await api.savePayItem(family.id, i, isNew: isNew);
    await load();
    return id;
  }

  Future<void> deletePayItem(PayItem i) async {
    await api.deletePayItem(i.id);
    await load();
  }

  /// PT7 — records a payment; a receipt goes to the Vault's Bills folder first and is linked to it.
  Future<void> markPaid(
    PayDue due, {
    required DateTime paidOn,
    required double amount,
    String? paidBy,
    Uint8List? receiptBytes,
    String? receiptName,
    String? receiptMime,
  }) async {
    String? receipt;
    if (receiptBytes != null && receiptName != null && receiptMime != null) {
      receipt = await addDocument(
        title: '${due.item.title} receipt · ${monthYear(due.dueOn)}',
        folder: VaultFolder.bills,
        private: false,
        remind: false,
        bytes: receiptBytes,
        fileName: receiptName,
        mime: receiptMime,
      );
    }
    try {
      await api.markPaid(
        itemId: due.item.id,
        dueOn: due.dueOn,
        paidOn: paidOn,
        amount: amount,
        paidBy: paidBy,
        receiptDocId: receipt ?? due.record?.receiptDocId,
      );
    } catch (_) {
      final doc = receipt == null ? null : document(receipt);
      if (doc != null) {
        try {
          await deleteDocument(doc);
        } catch (_) {}
      }
      rethrow;
    }
    await load();
  }

  Future<void> undoPayment(PayRecord r) async {
    await api.undoPayRecord(r.id);
    await load();
  }

  Future<void> savePaySettings(PaySettings s) async {
    await api.savePaySettings(family.id, s);
    await load();
  }

  // ── Vault ────────────────────────────────────────────────────────────────

  final Map<String, Uint8List> _files = {};

  /// Previews and tests: put a file in the cache so no download happens.
  @visibleForTesting
  void cacheFile(String path, Uint8List bytes) => _files[path] = bytes;

  List<VaultDoc> get vault => _data?.vault ?? const [];
  VaultDoc? document(String id) {
    for (final d in vault) {
      if (d.id == id) return d;
    }
    return null;
  }

  bool canEditDoc(VaultDoc d) => d.createdBy == userId || (isOwner && !d.private);

  /// Today's date in the family's timezone.
  DateTime familyToday() => dayOf(familyNow());

  /// Documents expiring within [days] days (or already expired), soonest first.
  List<VaultDoc> expiringWithin(int days) {
    final today = familyToday();
    final list = vault.where((d) {
      final left = d.daysLeft(today);
      return left != null && left <= days;
    }).toList()
      ..sort((a, b) => a.expiresOn!.compareTo(b.expiresOn!));
    return list;
  }

  /// VA4/VA5 — creates the document, uploads its file, then records the file on it.
  /// If any step fails, the half-made document is removed again.
  Future<String> addDocument({
    required String title,
    required VaultFolder folder,
    String? belongsTo,
    DateTime? expiresOn,
    String? docNumber,
    String? notes,
    required bool private,
    required bool remind,
    required Uint8List bytes,
    required String fileName,
    required String mime,
  }) async {
    final id = await api.saveVaultDocument(
      familyId: family.id,
      title: title,
      folder: folder,
      belongsTo: belongsTo,
      expiresOn: expiresOn == null ? null : _date(expiresOn),
      docNumber: docNumber,
      notes: notes,
      private: private,
      remind: remind,
    );
    final path = '${family.id}/$id/${safeFileName(fileName, mime)}';
    try {
      await api.uploadVaultFile(path, bytes, mime);
      await api.attachVaultFile(id, path, mime, bytes.length, fileName);
    } catch (_) {
      try {
        await api.removeVaultFile(path);
      } catch (_) {}
      try {
        await api.deleteVaultDocument(id);
      } catch (_) {}
      rethrow;
    }
    _files[path] = bytes;
    await load();
    return id;
  }

  Future<void> updateDocument(
    VaultDoc d, {
    required String title,
    required VaultFolder folder,
    String? belongsTo,
    DateTime? expiresOn,
    String? docNumber,
    String? notes,
    required bool private,
    required bool remind,
  }) async {
    await api.saveVaultDocument(
      familyId: family.id,
      docId: d.id,
      title: title,
      folder: folder,
      belongsTo: belongsTo,
      expiresOn: expiresOn == null ? null : _date(expiresOn),
      docNumber: docNumber,
      notes: notes,
      private: private,
      remind: remind,
    );
    await load();
  }

  Future<Uint8List> fileBytes(VaultDoc d) async {
    final path = d.storagePath;
    if (path == null) throw StateError('This document has no file');
    final cached = _files[path];
    if (cached != null) return cached;
    final bytes = await api.downloadVaultFile(path);
    if (_files.length > 12) _files.remove(_files.keys.first);
    _files[path] = bytes;
    return bytes;
  }

  Future<void> deleteDocument(VaultDoc d) async {
    final path = d.storagePath;
    if (path != null) {
      await api.removeVaultFile(path);
      _files.remove(path);
    }
    await api.deleteVaultDocument(d.id);
    await load();
  }

  /// ST13 — removes this adult's Vault files everywhere (and family files in families they organize),
  /// then deletes the account. The server refuses if any file would be left behind.
  Future<void> deleteAccount() async {
    final owned = {for (final f in _families) if (f.ownerId == userId) f.id};
    for (final d in await api.allVisibleVaultDocs()) {
      if (d.createdBy != userId && !(owned.contains(d.circleId) && !d.private)) continue;
      final path = d.storagePath;
      if (path != null) await api.removeVaultFile(path);
      await api.deleteVaultDocument(d.id);
    }
    await api.deleteAccount();
  }

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// A storage-safe file name with the right extension (letters, digits, dot, dash, underscore).
String safeFileName(String name, String mime) {
  final ext = switch (mime) {
    'application/pdf' => 'pdf',
    'image/png' => 'png',
    'image/webp' => 'webp',
    'image/heic' => 'heic',
    'image/heif' => 'heif',
    _ => 'jpg',
  };
  final last = name.split(RegExp(r'[\\/]')).last;
  var base = last.contains('.') ? last.substring(0, last.lastIndexOf('.')) : last;
  base = base.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '-').replaceAll(RegExp(r'-+'), '-');
  base = base.replaceAll(RegExp(r'^-|-$'), '');
  if (base.isEmpty) base = 'document';
  if (base.length > 60) base = base.substring(0, 60);
  return '$base.$ext';
}

/// MIME type from a file name, for the types the Vault accepts (null if not accepted).
String? vaultMime(String name) {
  final ext = name.contains('.') ? name.substring(name.lastIndexOf('.') + 1).toLowerCase() : '';
  return switch (ext) {
    'pdf' => 'application/pdf',
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'webp' => 'image/webp',
    'heic' => 'image/heic',
    'heif' => 'image/heif',
    _ => null,
  };
}

/// An adult or a child, for "For", "Belongs to" and Health person pickers.
class Person {
  const Person({required this.id, required this.name, required this.isChild});
  final String id;
  final String name;
  final bool isChild;
}
