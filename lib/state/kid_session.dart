import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/famliq_api.dart';
import '../data/kids.dart';
import '../data/models.dart';
import '../data/school.dart';
import 'family_controller.dart';

/// Someone in the child's family, as the kid app shows them.
class KidPerson {
  const KidPerson({required this.id, required this.name, this.isChild = false});
  final String id;
  final String name;
  final bool isChild;
}

/// Who is using the kid app: the child, their family's names and the family clock.
class KidProfile {
  const KidProfile({
    required this.child,
    required this.familyId,
    required this.familyName,
    this.adults = const [],
    this.kids = const [],
    this.clockOffset = Duration.zero,
  });

  /// From famliq_kid_profile() on a kid device.
  factory KidProfile.fromJson(Map<String, dynamic> j, {DateTime? deviceNow}) {
    final c = Map<String, dynamic>.from(j['child'] as Map);
    final f = Map<String, dynamic>.from(j['family'] as Map);
    final child = FamilyChild.fromRow({...c, 'quiet': c['quiet']});
    var offset = Duration.zero;
    final now = DateTime.tryParse('${(f['now'] as String?)?.replaceFirst(' ', 'T')}:00Z');
    if (now != null) {
      final n = deviceNow ?? DateTime.now();
      final device = DateTime.utc(n.year, n.month, n.day, n.hour, n.minute);
      final minutes = (now.difference(device).inSeconds / 60).round();
      offset = Duration(minutes: (minutes / 15).round() * 15);
    }
    return KidProfile(
      child: child,
      familyId: (f['id'] as String?) ?? (c['circle_id'] as String? ?? ''),
      familyName: (f['name'] as String?) ?? 'Family',
      adults: [
        for (final a in (j['adults'] as List?) ?? const [])
          KidPerson(id: (a as Map)['id'] as String, name: (a['name'] as String?) ?? 'Parent'),
      ],
      kids: [
        for (final k in (j['kids'] as List?) ?? const [])
          KidPerson(id: (k as Map)['id'] as String, name: (k['name'] as String?) ?? '', isChild: true),
      ],
      clockOffset: offset,
    );
  }

  final FamilyChild child;
  final String familyId;
  final String familyName;
  final List<KidPerson> adults;
  final List<KidPerson> kids;
  final Duration clockOffset;

  String nameOf(String id) {
    for (final p in [...adults, ...kids]) {
      if (p.id == id) return p.id == child.id ? 'Me' : p.name;
    }
    return 'Family';
  }
}

/// The kid app's state: on the child's own device, or in Kids mode on a parent's phone.
class KidSession extends ChangeNotifier {
  KidSession._({required this.api, required KidProfile profile, required this.onParentPhone, this.family, KidsData? data, KidSchool? school, this.fixedNow})
      : _profile = profile,
        _data = data ?? const KidsData(),
        _school = school ?? const KidSchool();

  /// The child's own device, signed in without an email.
  factory KidSession.device(FamliqApi api, KidProfile profile) => KidSession._(api: api, profile: profile, onParentPhone: false);

  /// Kids mode on a parent's phone: the parent's sign-in, the child's view.
  factory KidSession.parent(FamilyController f, String childId) {
    final s = KidSession._(api: f.api, profile: _profileFrom(f, childId), onParentPhone: true, family: f);
    s._fromFamily();
    return s;
  }

  /// For previews and tests: everything given, nothing loaded.
  @visibleForTesting
  factory KidSession.preview(
          {required FamliqApi api, required KidProfile profile, required KidsData data, KidSchool? school, bool onParentPhone = false, DateTime? fixedNow}) =>
      KidSession._(api: api, profile: profile, onParentPhone: onParentPhone, data: data, school: school, fixedNow: fixedNow);

  final FamliqApi api;
  final bool onParentPhone;
  final FamilyController? family;

  /// Previews and tests: a fixed family wall time.
  final DateTime? fixedNow;

  KidProfile _profile;
  KidsData _data;
  KidSchool _school;
  bool _loading = false;
  Object? _error;
  bool _unlinked = false;
  Timer? _timer;

  KidProfile get profile => _profile;
  KidsData get data => _data;
  KidSchool get school => _school;
  bool get loading => _loading;
  Object? get error => _error;

  /// The device was removed by a parent (or the child was deleted).
  bool get unlinked => _unlinked;

  FamilyChild get child => _profile.child;
  String get name => child.name;
  DateTime now() {
    if (fixedNow != null) return fixedNow!;
    final n = DateTime.now();
    return DateTime.utc(n.year, n.month, n.day, n.hour, n.minute, n.second).add(_profile.clockOffset);
  }

  DateTime today() {
    final n = now();
    return DateTime.utc(n.year, n.month, n.day);
  }

  bool get isPro => child.isProOn(today());
  QuietTime get quiet => QuietTime.fromJson(child.quiet);
  bool get asleep => quiet.asleepAt(now());

  /// Points the child can spend: balance less what's waiting on a parent.
  int get points => _data.balance(child.id) - _data.held(child.id);
  int get streak => _data.streak(child.id, today());
  int get level => _data.level(child.id);

  List<({KidMission mission, MissionRun? run})> todayMissions() => _data.today(child.id, today());
  List<KidReward> rewards() => _data.rewards.where((r) => r.isFor(child.id)).toList()..sort((a, b) => a.cost.compareTo(b.cost));
  bool asked(KidReward r) => _data.requests.any((q) => q.rewardId == r.id && q.childId == child.id && q.status == 'pending');

  /// Names for parents in kid copy: "Mum", "Dad" when the family uses them, otherwise first names.
  String parentWord() {
    final names = _profile.adults.map((a) => a.name).toList();
    if (names.length >= 2) return '${names[0]} or ${names[1]}';
    return names.isEmpty ? 'a grown-up' : names.first;
  }

  void startPolling() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => unawaited(refresh(quietly: true)));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> refresh({bool quietly = false}) async {
    if (_loading) return;
    _loading = true;
    if (!quietly) notifyListeners();
    try {
      if (onParentPhone) {
        await family!.load();
        _profile = _profileFrom(family!, child.id);
        _fromFamily();
      } else {
        final p = await api.kidProfile();
        if (p == null) {
          _unlinked = true;
        } else {
          _profile = KidProfile.fromJson(p);
          final results = await Future.wait<Object>([api.loadKids(_profile.familyId), api.loadKidSchool(_profile.familyId, child.id)]);
          _data = results[0] as KidsData;
          _school = results[1] as KidSchool;
        }
      }
      _error = null;
    } catch (error) {
      _error = error;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  void _fromFamily() {
    final f = family!;
    _data = f.kidsData;
    final d = f.data;
    _school = KidSchool(
      subjects: [for (final s in d?.subjects ?? const <SchoolSubject>[]) if (s.childId == child.id) s],
      homework: [for (final h in d?.homework ?? const <Homework>[]) if (h.childId == child.id) h],
      exams: [for (final e in d?.exams ?? const <Exam>[]) if (e.childId == child.id) e],
      timetable: (d?.timetables ?? const <Timetable>[]).where((t) => t.childId == child.id).firstOrNull,
    );
  }

  static KidProfile _profileFrom(FamilyController f, String childId) {
    final d = f.data;
    final child = f.kid(childId) ?? FamilyChild(id: childId, name: 'Kid');
    return KidProfile(
      child: child,
      familyId: f.family.id,
      familyName: f.family.name,
      adults: [for (final m in d?.members ?? const <Member>[]) KidPerson(id: m.userId, name: f.nameFor(m.userId))],
      kids: [for (final k in f.kids) KidPerson(id: k.id, name: k.name, isChild: true)],
      clockOffset: d?.clockOffset ?? Duration.zero,
    );
  }

  /// KA2–KA4 — the child marks a mission done (with a photo when it needs one).
  /// Returns true when points landed straight away, false when a parent will check.
  Future<bool> markDone(KidMission m, {Uint8List? photo, String mime = 'image/jpeg', String? note}) async {
    String? path;
    if (photo != null) path = await api.uploadKidPhoto(_profile.familyId, child.id, photo, mime);
    await api.kidMarkDone(m.id, today(), photoPath: path, note: note, byKid: true);
    await refresh(quietly: true);
    return !m.needsPhoto;
  }

  /// KA8 — ask for a reward. Returns true when it needs a parent's OK.
  Future<bool> requestReward(KidReward r) async {
    await api.kidRequestReward(r.id, child.id);
    await refresh(quietly: true);
    return r.needsOk;
  }

  Future<void> checkin(FamilyChallenge c, bool done) async {
    await api.challengeCheckin(c.id, child.id, today(), done);
    await refresh(quietly: true);
  }

  Future<void> seenCheers() async {
    if (_data.unseenCheers(child.id).isEmpty) return;
    await api.markCheersSeen(child.id);
    await refresh(quietly: true);
  }

  final Map<String, Uint8List> _photos = {};
  Future<Uint8List> photo(String path) async => _photos[path] ??= await api.downloadKidPhoto(path);

  // ── Daily balance (KD23): minutes in the kids app today, on this phone ──

  Future<int> usedToday() async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getInt(_key('used.${isoDate(today())}')) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Future<int> addMinute() async {
    try {
      final p = await SharedPreferences.getInstance();
      final k = _key('used.${isoDate(today())}');
      final n = (p.getInt(k) ?? 0) + 1;
      await p.setInt(k, n);
      return n;
    } catch (_) {
      return 0;
    }
  }

  // ── What this phone has already celebrated (KA5, KA12, KA14, KA0) ────────

  String _key(String what) => 'famliq.kid.${child.id}.$what';

  Future<Set<String>> _seen(String what) async {
    try {
      final p = await SharedPreferences.getInstance();
      return (p.getStringList(_key(what)) ?? const []).toSet();
    } catch (_) {
      return {};
    }
  }

  Future<void> _remember(String what, Iterable<String> ids) async {
    try {
      final p = await SharedPreferences.getInstance();
      final all = {...(p.getStringList(_key(what)) ?? const []), ...ids}.toList();
      await p.setStringList(_key(what), all.length > 400 ? all.sublist(all.length - 400) : all);
    } catch (_) {}
  }

  /// Photo missions a parent approved since this phone last looked (each celebrated once).
  Future<List<MissionRun>> newlyApproved() async {
    final seen = await _seen('approved');
    final recent = today().subtract(const Duration(days: 3));
    return [
      for (final r in _data.runs)
        if (r.childId == child.id && r.status == RunStatus.approved && r.photoPath != null && !seen.contains(r.id) && !r.onDate.isBefore(recent)) r,
    ];
  }

  Future<void> celebrated(Iterable<MissionRun> runs) => _remember('approved', runs.map((r) => r.id));

  Future<bool> seenOnce(String what) async => (await _seen('once')).contains(what);
  Future<void> markOnce(String what) => _remember('once', [what]);
}

// ── Kids mode on a parent's phone: a PIN keeps the child in the kid app ──

class KidsModeStore {
  static String _k(String userId, String what) => 'famliq.kidsMode.$userId.$what';

  static Future<String?> activeChild(String userId, String familyId) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getString(_k(userId, 'family')) != familyId) return null;
      return p.getString(_k(userId, 'child'));
    } catch (_) {
      return null;
    }
  }

  static Future<void> enter(String userId, String familyId, String childId) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_k(userId, 'family'), familyId);
    await p.setString(_k(userId, 'child'), childId);
  }

  static Future<void> exit(String userId) async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_k(userId, 'family'));
    await p.remove(_k(userId, 'child'));
  }

  static Future<bool> hasPin(String userId) async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getString(_k(userId, 'pin')) != null;
    } catch (_) {
      return false;
    }
  }

  static String _hash(String salt, String pin) => sha256.convert(utf8.encode('$salt:$pin')).toString();

  static Future<void> setPin(String userId, String pin) async {
    final p = await SharedPreferences.getInstance();
    final r = math.Random.secure();
    final salt = base64Url.encode(List<int>.generate(16, (_) => r.nextInt(256)));
    await p.setString(_k(userId, 'salt'), salt);
    await p.setString(_k(userId, 'pin'), _hash(salt, pin));
    await p.remove(_k(userId, 'fails'));
  }

  /// Checks the PIN; after 5 wrong tries it waits 30 seconds between tries.
  static Future<({bool ok, int waitSeconds})> checkPin(String userId, String pin) async {
    final p = await SharedPreferences.getInstance();
    final fails = p.getInt(_k(userId, 'fails')) ?? 0;
    final last = p.getInt(_k(userId, 'failedAt')) ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (fails >= 5 && now - last < 30000) return (ok: false, waitSeconds: ((30000 - (now - last)) / 1000).ceil());
    final salt = p.getString(_k(userId, 'salt')) ?? '';
    final ok = p.getString(_k(userId, 'pin')) == _hash(salt, pin);
    if (ok) {
      await p.remove(_k(userId, 'fails'));
    } else {
      await p.setInt(_k(userId, 'fails'), fails + 1);
      await p.setInt(_k(userId, 'failedAt'), now);
    }
    return (ok: ok, waitSeconds: 0);
  }
}
