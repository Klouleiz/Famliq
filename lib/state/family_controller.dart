import 'package:flutter/foundation.dart';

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
}
