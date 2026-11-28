import 'package:flutter/foundation.dart';

import '../data/calendar.dart';
import '../data/famliq_api.dart';
import '../data/models.dart';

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
}
