import 'dart:math' as math;
import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';
import 'pay.dart';
import 'kids.dart';
import 'school.dart';

/// Every read and write the pilot makes. Permission checks live in Postgres
/// (row-level security and security-definer functions); this class only calls them.
class FamliqApi {
  FamliqApi(this.client);
  final SupabaseClient client;

  User? get user => client.auth.currentUser;

  // ON3 / ON4 — adult email sign-in.
  Future<void> signIn(String email, String password) =>
      client.auth.signInWithPassword(email: email.trim(), password: password);

  /// Returns true when the account still needs its email confirmed.
  Future<bool> signUp(String email, String password) async {
    final response = await client.auth.signUp(email: email.trim(), password: password);
    return response.session == null;
  }

  Future<void> resetPassword(String email) => client.auth.resetPasswordForEmail(email.trim());

  /// Password reset step 2: the 6-digit code from the email signs the adult in for this one change.
  Future<void> verifyRecoveryCode(String email, String code) async {
    await client.auth.verifyOTP(email: email.trim(), token: code.trim(), type: OtpType.recovery);
  }

  Future<void> updatePassword(String password) async {
    await client.auth.updateUser(UserAttributes(password: password));
  }

  Future<void> signOut() => client.auth.signOut();

  /// ST9 — ends every session of this account, on all devices.
  Future<void> signOutEverywhere() => client.auth.signOut(scope: SignOutScope.global);

  /// ST9 — checks the current password first, then sets the new one.
  Future<void> changePassword({required String current, required String next}) async {
    final email = user?.email;
    if (email == null) throw AuthException('Sign in first');
    await client.auth.signInWithPassword(email: email, password: current);
    await client.auth.updateUser(UserAttributes(password: next));
  }

  // ST7 — the name the family sees.
  /// Returns '' when no name is set yet, or null when the server has no profiles yet.
  Future<String?> myName() async {
    final id = user?.id;
    if (id == null) return null;
    try {
      final rows = await client.from('profiles').select('display_name').eq('user_id', id).limit(1);
      return rows.isEmpty ? '' : ((rows.first['display_name'] as String?) ?? '');
    } on PostgrestException catch (error) {
      if (_missingOnServer(error)) return null;
      rethrow;
    }
  }

  Future<void> setName(String name) async {
    await client.rpc('set_famliq_name', params: {'p_name': name.trim()});
  }

  // ST10 — feedback goes to the Famliq team (read in Studio).
  Future<void> sendFeedback(String message) async {
    await client.rpc('send_famliq_feedback', params: {'p_message': message.trim()});
  }

  // ST13 — deletes owned families, memberships, the profile and the sign-in.
  Future<void> deleteAccount() async {
    await client.rpc('delete_famliq_account');
    try {
      await client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      // The session no longer exists on the server; signing out locally is all that's left.
    }
  }

  // ON5 / ON10 — families.
  Future<List<Family>> families() async {
    final rows = await client.from('circles').select().order('name');
    return rows.map(Family.fromRow).toList();
  }

  Future<String> createFamily(String name, String timezone) async =>
      await client.rpc('create_ayora_circle', params: {'p_name': name.trim(), 'p_timezone': timezone}) as String;

  Future<String> joinWithCode(String code) async =>
      await client.rpc('accept_famliq_invite', params: {'p_code': code.trim()}) as String;

  // ON7 — invitations bound to an email address.
  Future<String> invite(String familyId, String email) async =>
      await client.rpc('create_famliq_invite', params: {'p_circle': familyId, 'p_email': email.trim()}) as String;

  Future<void> revokeInvite(String inviteId) async {
    await client.rpc('revoke_ayora_invite', params: {'p_invite': inviteId});
  }

  // HM1 / CA3 / CA4 / ST5 — briefing, school pickups, members and invitations.
  Future<FamilySnapshot> snapshot(String familyId) async {
    final results = await Future.wait<List<Map<String, dynamic>>>([
      _rows('famliq_pickups', 'ayora_briefing', familyId),
      _members(familyId),
      client.from('circle_invites').select().eq('circle_id', familyId).order('expires_at', ascending: false),
      _optional('famliq_events', familyId),
      _vaultRows(familyId),
      _table('family_children', familyId, order: 'created_at'),
      _table('health_profiles', familyId),
      _table('medicines', familyId, order: 'created_at'),
      _table('vaccinations', familyId, order: 'created_at'),
      _table('pay_items', familyId, order: 'created_at'),
      _table('pay_records', familyId, order: 'paid_on'),
      _table('pay_settings', familyId),
      _table('school_subjects', familyId, order: 'created_at'),
      _table('school_homework', familyId, order: 'due_on'),
      _table('school_exams', familyId, order: 'exam_on'),
      _table('school_timetables', familyId),
      _table('school_notes', familyId, order: 'created_at'),
    ]);
    final kids = await loadKids(familyId);
    final clock = await _clockOffset(familyId);
    final medicineIds = [for (final r in results[7]) r['id'] as String];
    final doses = await _doses(medicineIds);
    return FamilySnapshot(
      pickups: results[0].map(Pickup.fromRow).toList(),
      members: results[1].map(Member.fromRow).toList(),
      invites: results[2].map(Invite.fromRow).toList(),
      events: results[3].map(FamilyEvent.fromRow).toList(),
      vault: results[4].map(VaultDoc.fromRow).toList(),
      children: results[5].map(FamilyChild.fromRow).toList(),
      health: results[6].map(HealthProfile.fromRow).toList(),
      medicines: results[7].map(Medicine.fromRow).toList(),
      doses: doses.map(DoseLog.fromRow).toList(),
      vaccinations: results[8].map(Vaccination.fromRow).toList(),
      payItems: results[9].map(PayItem.fromRow).toList(),
      payRecords: results[10].map(PayRecord.fromRow).toList(),
      paySettings: results[11].isEmpty ? null : PaySettings.fromRow(results[11].first),
      subjects: results[12].map(SchoolSubject.fromRow).toList(),
      homework: results[13].map(Homework.fromRow).toList(),
      exams: results[14].map(Exam.fromRow).toList(),
      timetables: results[15].map(Timetable.fromRow).toList(),
      schoolNotes: results[16].map(SchoolNote.fromRow).toList(),
      kids: kids,
      clockOffset: clock,
    );
  }

  // CA4 — create (eventId null) or edit an event; times are family wall time.
  Future<String> saveEvent({
    required String familyId,
    String? eventId,
    required String title,
    required EventCategory category,
    required String localStart,
    required String localEnd,
    required bool allDay,
    String? location,
    String? notes,
    String? driverId,
    List<String> forIds = const [],
    required bool weekly,
  }) async =>
      await client.rpc('save_famliq_event', params: {
        'p_circle': familyId,
        'p_event': eventId,
        'p_title': title.trim(),
        'p_category': category.name,
        'p_local_start': localStart,
        'p_local_end': localEnd,
        'p_all_day': allDay,
        'p_location': location?.trim(),
        'p_notes': notes?.trim(),
        'p_driver': driverId,
        'p_for': forIds,
        'p_repeat': weekly ? 'weekly' : 'none',
      }) as String;

  Future<void> deleteEvent(String eventId) async {
    await client.rpc('delete_famliq_event', params: {'p_event': eventId});
  }

  /// All rows of a family's table, or none when the server doesn't have the table yet.
  Future<List<Map<String, dynamic>>> _table(String table, String familyId, {String? order}) async {
    try {
      final query = client.from(table).select().eq('circle_id', familyId);
      return order == null ? await query : await query.order(order);
    } on PostgrestException catch (error) {
      if (_missingOnServer(error)) return const [];
      rethrow;
    }
  }

  /// Dose marks for these medicines from the last 9 days.
  Future<List<Map<String, dynamic>>> _doses(List<String> medicineIds) async {
    if (medicineIds.isEmpty) return const [];
    final since = DateTime.now().toUtc().subtract(const Duration(days: 9));
    final from = '${since.year}-${since.month.toString().padLeft(2, '0')}-${since.day.toString().padLeft(2, '0')}';
    try {
      return await client.from('medicine_doses').select().inFilter('medicine_id', medicineIds).gte('dose_on', from);
    } on PostgrestException catch (error) {
      if (_missingOnServer(error)) return const [];
      rethrow;
    }
  }

  // ── Children, phone, health (HE1–HE15) ─────────────────────────────────────

  Future<String> saveChild(String familyId, {String? childId, required String name, String? bornOn}) async =>
      await client.rpc('save_family_child',
          params: {'p_circle': familyId, 'p_child': childId, 'p_name': name.trim(), 'p_born_on': bornOn}) as String;

  Future<void> deleteChild(String childId) async {
    await client.rpc('delete_family_child', params: {'p_child': childId});
  }

  Future<void> setPhone(String? phone) async {
    await client.rpc('set_famliq_phone', params: {'p_phone': phone?.trim()});
  }

  Future<void> saveHealthProfile(String familyId, HealthProfile h) async {
    await client.rpc('save_health_profile', params: {
      'p_circle': familyId,
      'p_person': h.personId,
      'p_blood_type': h.bloodType,
      'p_born_on': h.bornOn == null ? null : dateParam(h.bornOn!),
      'p_height_cm': h.heightCm,
      'p_weight_kg': h.weightKg,
      'p_allergies': h.allergies,
      'p_doctor_name': h.doctorName,
      'p_doctor_phone': h.doctorPhone,
    });
  }

  Future<String> saveMedicine(String familyId, Medicine m, {bool isNew = false}) async =>
      await client.rpc('save_medicine', params: {
        'p_circle': familyId,
        'p_medicine': isNew ? null : m.id,
        'p_person': m.personId,
        'p_name': m.name.trim(),
        'p_dose': m.dose?.trim(),
        'p_times': m.times,
        'p_start_on': dateParam(m.startOn),
        'p_end_on': m.endOn == null ? null : dateParam(m.endOn!),
        'p_giver': m.giverId,
        'p_notes': m.notes?.trim(),
      }) as String;

  Future<void> setMedicineActive(String medicineId, bool active) async {
    await client.rpc('set_medicine_active', params: {'p_medicine': medicineId, 'p_active': active});
  }

  /// [status] 'given', 'skipped', or null to undo.
  Future<void> logDose(String medicineId, DateTime day, String time, String? status) async {
    await client.rpc('log_medicine_dose',
        params: {'p_medicine': medicineId, 'p_on': dateParam(day), 'p_time': time, 'p_status': status});
  }

  Future<String> saveVaccination(String familyId, Vaccination v, {bool isNew = false}) async =>
      await client.rpc('save_vaccination', params: {
        'p_circle': familyId,
        'p_vaccination': isNew ? null : v.id,
        'p_person': v.personId,
        'p_name': v.name.trim(),
        'p_given_on': v.givenOn == null ? null : dateParam(v.givenOn!),
        'p_due_on': v.dueOn == null ? null : dateParam(v.dueOn!),
        'p_notes': v.notes?.trim(),
      }) as String;

  Future<void> deleteVaccination(String id) async {
    await client.rpc('delete_vaccination', params: {'p_vaccination': id});
  }

  // ── Kids (KD, KA, KP, ON16) ────────────────────────────────────────────────

  /// Missions, points, rewards, cheers, challenges and devices: the whole family for an adult,
  /// or just one child on a kid device (the server's row rules decide).
  Future<KidsData> loadKids(String familyId) async {
    final r = await Future.wait([
      _table('kid_missions', familyId, order: 'created_at'),
      _kidRuns(familyId),
      _table('kid_points', familyId, order: 'created_at'),
      _table('kid_rewards', familyId, order: 'cost'),
      _table('kid_reward_requests', familyId, order: 'created_at'),
      _table('kid_cheers', familyId, order: 'created_at'),
      _table('family_challenges', familyId, order: 'starts_on'),
      _table('challenge_checkins', familyId),
      _table('kid_devices', familyId, order: 'created_at'),
    ]);
    return KidsData(
      missions: r[0].map(KidMission.fromRow).toList(),
      runs: r[1].map(MissionRun.fromRow).toList(),
      points: r[2].map(PointEntry.fromRow).toList(),
      rewards: r[3].map(KidReward.fromRow).toList(),
      requests: r[4].map(RewardRequest.fromRow).toList(),
      cheers: r[5].map(KidCheer.fromRow).toList(),
      challenges: r[6].map(FamilyChallenge.fromRow).toList(),
      checkins: r[7].map(Checkin.fromRow).toList(),
      devices: r[8].map(KidDevice.fromRow).toList(),
    );
  }

  /// Mission runs from the last 60 days.
  Future<List<Map<String, dynamic>>> _kidRuns(String familyId) async {
    final since = DateTime.now().toUtc().subtract(const Duration(days: 60));
    try {
      return await client.from('kid_mission_runs').select().eq('circle_id', familyId).gte('on_date', isoDate(since)).order('on_date');
    } on PostgrestException catch (error) {
      if (_missingOnServer(error)) return const [];
      rethrow;
    }
  }

  /// Kids Pro — the child's subjects, homework, exams and timetable (a kid device sees only its own).
  Future<KidSchool> loadKidSchool(String familyId, String childId) async {
    final r = await Future.wait<List<Map<String, dynamic>>>([
      _table('school_subjects', familyId, order: 'created_at'),
      _table('school_homework', familyId, order: 'due_on'),
      _table('school_exams', familyId, order: 'exam_on'),
      _table('school_timetables', familyId),
    ]);
    bool mine(Map<String, dynamic> row) => row['child_id'] == childId;
    return KidSchool(
      subjects: r[0].where(mine).map(SchoolSubject.fromRow).toList(),
      homework: r[1].where(mine).map(Homework.fromRow).toList(),
      exams: r[2].where(mine).map(Exam.fromRow).toList(),
      timetable: r[3].where(mine).map(Timetable.fromRow).firstOrNull,
    );
  }

  /// A kid device: who it belongs to, its family's names and the family clock (null when not linked).
  Future<Map<String, dynamic>?> kidProfile() async {
    final result = await client.rpc('famliq_kid_profile');
    return result is Map ? Map<String, dynamic>.from(result) : null;
  }

  /// ON16 — this device signs in without an email, then links itself to a child with a parent's code.
  Future<void> signInKidDevice() async {
    if (client.auth.currentUser?.isAnonymous != true) await client.auth.signInAnonymously();
  }

  Future<Map<String, dynamic>> claimKidDevice(String code, String label) async {
    final result = await client.rpc('claim_kid_device', params: {'p_code': code.trim(), 'p_label': label});
    return Map<String, dynamic>.from(result as Map);
  }

  Future<String> kidDeviceCode(String childId) async =>
      await client.rpc('create_kid_device_code', params: {'p_child': childId}) as String;

  Future<void> removeKidDevice(String userId) async {
    await client.rpc('remove_kid_device', params: {'p_user': userId});
  }

  Future<void> kidMarkDone(String missionId, DateTime day, {String? photoPath, String? note, required bool byKid}) async {
    await client.rpc('kid_mark_done', params: {
      'p_mission': missionId,
      'p_on': isoDate(day),
      'p_photo': photoPath,
      'p_note': (note ?? '').trim().isEmpty ? null : note!.trim(),
      'p_by_kid': byKid,
    });
  }

  Future<void> reviewKidRun(String runId, {required bool approve, String? note, bool keepPoints = true}) async {
    await client.rpc('review_kid_run', params: {'p_run': runId, 'p_approve': approve, 'p_note': note, 'p_keep_points': keepPoints});
  }

  Future<void> kidRequestReward(String rewardId, String childId) async {
    await client.rpc('kid_request_reward', params: {'p_reward': rewardId, 'p_child': childId});
  }

  Future<void> decideRewardRequest(String requestId, bool approve) async {
    await client.rpc('decide_reward_request', params: {'p_request': requestId, 'p_approve': approve});
  }

  Future<void> sendKidCheer(String childId, {String? badge, int points = 0, String? note}) async {
    await client.rpc('send_kid_cheer', params: {'p_child': childId, 'p_badge': badge, 'p_points': points, 'p_note': note});
  }

  Future<void> markCheersSeen(String childId) async {
    await client.rpc('mark_kid_cheers_seen', params: {'p_child': childId});
  }

  Future<void> challengeCheckin(String challengeId, String personId, DateTime day, bool done) async {
    await client.rpc('challenge_checkin',
        params: {'p_challenge': challengeId, 'p_person': personId, 'p_on': isoDate(day), 'p_done': done});
  }

  Future<void> saveKidSettings(String childId, {required String mode, DateTime? proOn, required Map<String, dynamic> quiet, bool resetPoints = false}) async {
    await client.rpc('save_kid_settings', params: {
      'p_child': childId,
      'p_mode': mode,
      'p_pro_on': proOn == null ? null : isoDate(proOn),
      'p_quiet': quiet,
      'p_reset_points': resetPoints,
    });
  }

  Future<String> uploadKidPhoto(String familyId, String childId, Uint8List bytes, String mime) async {
    final ext = mime.contains('png') ? 'png' : (mime.contains('webp') ? 'webp' : 'jpg');
    final path = '$familyId/$childId/${DateTime.now().microsecondsSinceEpoch}-${math.Random.secure().nextInt(1 << 32)}.$ext';
    await client.storage.from('kids').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime, upsert: false));
    return path;
  }

  Future<Uint8List> downloadKidPhoto(String path) => client.storage.from('kids').download(path);

  // ── School (SC1–SC13): plain table writes, checked by the server's row rules ──

  Future<String> insertRow(String table, Map<String, dynamic> row) async =>
      (await client.from(table).insert(row).select('id').single())['id'] as String;

  Future<void> updateRow(String table, String id, Map<String, dynamic> row) async {
    await client.from(table).update(row).eq('id', id);
  }

  Future<void> deleteRow(String table, String id) async {
    await client.from(table).delete().eq('id', id);
  }

  Future<void> saveTimetable(Map<String, dynamic> row) async {
    await client.from('school_timetables').upsert(row);
  }

  // ── Pay tracker (PT1–PT16) ─────────────────────────────────────────────────

  Future<String> savePayItem(String familyId, PayItem i, {bool isNew = false}) async =>
      await client.rpc('save_pay_item', params: {
        'p_circle': familyId,
        'p_item': isNew ? null : i.id,
        'p_kind': i.kind.name,
        'p_title': i.title.trim(),
        'p_category': i.category.name,
        'p_amount': i.amount,
        'p_total': i.total,
        'p_already_paid': i.alreadyPaid,
        'p_every_months': i.everyMonths,
        'p_start_on': dateParam(i.startOn),
        'p_amount_changes': i.amountChanges,
        'p_auto_pay': i.autoPay,
        'p_remind_days': i.remindDays,
        'p_payer': i.payerId,
        'p_reference': i.reference?.trim(),
        'p_vault_doc': i.vaultDocId,
        'p_notes': i.notes?.trim(),
      }) as String;

  Future<void> deletePayItem(String itemId) async {
    await client.rpc('delete_pay_item', params: {'p_item': itemId});
  }

  Future<String> markPaid({
    required String itemId,
    required DateTime dueOn,
    required DateTime paidOn,
    required double amount,
    String? paidBy,
    String? receiptDocId,
  }) async =>
      await client.rpc('mark_pay_paid', params: {
        'p_item': itemId,
        'p_due_on': dateParam(dueOn),
        'p_paid_on': dateParam(paidOn),
        'p_amount': amount,
        'p_paid_by': paidBy,
        'p_receipt_doc': receiptDocId,
      }) as String;

  Future<void> undoPayRecord(String recordId) async {
    await client.rpc('undo_pay_record', params: {'p_record': recordId});
  }

  Future<void> savePaySettings(String familyId, PaySettings s) async {
    await client.rpc('save_pay_settings', params: {
      'p_circle': familyId,
      'p_currency': s.currency,
      'p_remind_days': s.remindDays,
      'p_remind_time': s.remindTime,
      'p_hidden_from': s.hiddenFrom,
    });
  }

  // ── Vault (VA1–VA13) ──────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> _vaultRows(String familyId) async {
    try {
      return await client.from('vault_documents').select().eq('circle_id', familyId).order('created_at');
    } on PostgrestException catch (error) {
      if (_missingOnServer(error)) return const [];
      rethrow;
    }
  }

  /// Every Vault document this adult can see, in all their families (for account deletion).
  Future<List<VaultDoc>> allVisibleVaultDocs() async {
    try {
      final rows = await client.from('vault_documents').select();
      return rows.map(VaultDoc.fromRow).toList();
    } on PostgrestException catch (error) {
      if (_missingOnServer(error)) return const [];
      rethrow;
    }
  }

  Future<String> saveVaultDocument({
    required String familyId,
    String? docId,
    required String title,
    required VaultFolder folder,
    String? belongsTo,
    String? expiresOn,
    String? docNumber,
    String? notes,
    required bool private,
    required bool remind,
  }) async =>
      await client.rpc('save_vault_document', params: {
        'p_circle': familyId,
        'p_doc': docId,
        'p_title': title.trim(),
        'p_folder': folder.name,
        'p_belongs_to': belongsTo,
        'p_expires_on': expiresOn,
        'p_doc_number': docNumber?.trim(),
        'p_notes': notes?.trim(),
        'p_visibility': private ? 'private' : 'family',
        'p_remind': remind,
      }) as String;

  Future<void> uploadVaultFile(String path, Uint8List bytes, String mime) async {
    await client.storage.from('vault').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime, upsert: false));
  }

  Future<void> attachVaultFile(String docId, String path, String mime, int size, String name) async {
    await client.rpc('attach_vault_file',
        params: {'p_doc': docId, 'p_path': path, 'p_mime': mime, 'p_size': size, 'p_name': name});
  }

  Future<Uint8List> downloadVaultFile(String path) => client.storage.from('vault').download(path);

  /// Removes the stored file; the server refuses to delete a document whose file is still there.
  Future<void> removeVaultFile(String path) async {
    await client.storage.from('vault').remove([path]);
  }

  Future<void> deleteVaultDocument(String docId) async {
    await client.rpc('delete_vault_document', params: {'p_doc': docId});
  }

  /// Rows from a newer server function, or none when the server doesn't have it yet.
  Future<List<Map<String, dynamic>>> _optional(String name, String familyId) async {
    try {
      return ((await client.rpc(name, params: {'p_circle': familyId})) as List).cast<Map<String, dynamic>>();
    } on PostgrestException catch (error) {
      if (_missingOnServer(error)) return const [];
      rethrow;
    }
  }

  /// Family wall time minus device wall time, so "today" follows the family's timezone.
  Future<Duration> _clockOffset(String familyId) async {
    try {
      final text = await client.rpc('famliq_family_now', params: {'p_circle': familyId}) as String?;
      final family = text == null ? null : DateTime.tryParse('${text.replaceFirst(' ', 'T')}Z');
      if (family == null) return Duration.zero;
      final n = DateTime.now();
      final device = DateTime.utc(n.year, n.month, n.day, n.hour, n.minute, n.second);
      final minutes = (family.difference(device).inSeconds / 60).round();
      return Duration(minutes: (minutes / 15).round() * 15); // timezones move in 15-minute steps
    } on PostgrestException catch (error) {
      if (_missingOnServer(error)) return Duration.zero;
      rethrow;
    }
  }

  /// [localDue] is family wall time without an offset, e.g. 2026-11-30T15:30:00.
  Future<void> assignPickup({
    required String familyId,
    required String assigneeId,
    required String title,
    required String localDue,
  }) async {
    await client.rpc('assign_ayora_task', params: {
      'p_circle': familyId,
      'p_assignee': assigneeId,
      'p_title': title.trim(),
      'p_local_due': localDue,
    });
  }

  Future<void> respond(String pickupId, {required bool accept}) async {
    await client.rpc('respond_ayora_task', params: {'p_task': pickupId, 'p_accept': accept});
  }

  /// Calls [name]; on a server without it yet, calls the older [fallback] function.
  Future<List<Map<String, dynamic>>> _rows(String name, String fallback, String familyId) async {
    try {
      return ((await client.rpc(name, params: {'p_circle': familyId})) as List).cast<Map<String, dynamic>>();
    } on PostgrestException catch (error) {
      if (!_missingOnServer(error)) rethrow;
      return ((await client.rpc(fallback, params: {'p_circle': familyId})) as List).cast<Map<String, dynamic>>();
    }
  }

  Future<List<Map<String, dynamic>>> _members(String familyId) async {
    try {
      return ((await client.rpc('famliq_members', params: {'p_circle': familyId})) as List)
          .cast<Map<String, dynamic>>();
    } on PostgrestException catch (error) {
      if (!_missingOnServer(error)) rethrow;
      return client.from('circle_members').select().eq('circle_id', familyId);
    }
  }
}

/// 'YYYY-MM-DD' for date parameters.
String dateParam(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// True when the server doesn't have a function or table yet (older database).
bool _missingOnServer(PostgrestException error) =>
    const {'PGRST202', 'PGRST205', '42P01', '42883'}.contains(error.code);

/// Turns Supabase errors into one short sentence for a snackbar.
String friendlyError(Object error) {
  if (error is AuthException) {
    var text = error.message;
    // Some server errors arrive as a JSON body; show only its message.
    try {
      final decoded = jsonDecode(text);
      if (decoded is Map && decoded['message'] is String) text = decoded['message'] as String;
    } catch (_) {}
    final message = text.toLowerCase();
    if (message.contains('error sending')) return 'We couldn’t send the email right now. Try again in a minute.';
    if (message.contains('rate limit')) return 'Too many attempts. Wait a minute and try again.';
    if (message.contains('token has expired') || message.contains('otp')) return 'That code is wrong or has expired. Send a new code.';
    if (message.contains('invalid login')) return 'Email or password is incorrect.';
    if (message.contains('not confirmed')) return 'Confirm your email first, then sign in.';
    if (message.contains('already registered')) return 'An account with this email already exists. Sign in instead.';
    return text;
  }
  if (error is PostgrestException) {
    final message = error.message;
    if (message.contains('Invitation is unavailable')) {
      return 'This code doesn’t match your account, has expired, or was already used.';
    }
    if (message.contains('timezone')) return 'Choose a valid timezone.';
    if (_missingOnServer(error)) return 'This needs the latest Famliq server update.';
    if (message.contains('Enter a name')) return 'Enter a name between 1 and 40 characters.';
    if (message.contains('Too many messages')) return 'Thanks! You’ve sent a lot today — try again in an hour.';
    if (message.contains('Write between')) return 'Write a message (up to 2,000 characters).';
    if (message.contains('VAULT_FILES_LEFT')) {
      return 'Someone in a family you organize still has private Vault files. Ask them to remove them, then try again.';
    }
    if (message.contains('Remove the file first')) return 'Couldn’t remove the file. Try again.';
    if (message.contains('Use a photo or a PDF') || message.contains('mime type')) return 'Use a photo or a PDF.';
    if (message.contains('Files can be up to') || message.contains('maximum allowed size') || message.contains('too large')) {
      return 'Files can be up to 20 MB.';
    }
    if (message.contains('Set your name first')) return 'Add your name first, then your phone number.';
    if (message.contains('Check the phone number')) return 'Check the phone number (digits, spaces, + and dashes).';
    if (message.contains('Doses can be marked')) return 'Doses can be marked for the last two weeks.';
    if (message.contains('adult in the family')) return 'The person who gives it must be an adult in the family.';
    if (message.contains('own health details')) {
      return 'You can edit your own health details, a child’s, or anyone’s if you organize the family.';
    }
    if (message.contains('Only the organizer or the adult who added this child')) {
      return 'Only the organizer or the adult who added this child can remove them.';
    }
    if (message.contains('Only the person who added this medicine')) {
      return 'Only the person who added this medicine or the organizer can change it.';
    }
    if (message.contains('Only the person who added this document')) {
      return 'Only the person who added this document or the organizer can change it.';
    }
    if (error.code == '23505' && message.contains('school_subjects')) return 'That subject is already there for this child.';
    if (error.code == '42501' || message.contains('row-level security')) {
      return 'That isn’t part of this family any more. Pull down to refresh.';
    }
    if (message.contains('Only the person who added this payment')) {
      return 'Only the person who added this payment or the organizer can change it.';
    }
    if (message.contains('Only the person who recorded this payment')) {
      return 'Only the person who recorded this payment, who paid, or the organizer can undo it.';
    }
    if (message.contains('Payment unavailable')) return 'This payment is no longer available.';
    if (message.contains('Link a family document')) return 'Link a document the whole family can see in the Vault.';
    if (message.contains('Only the person who added this event')) {
      return 'Only the person who added this event or the organizer can change it.';
    }
    return message;
  }
  if (error is StorageException) {
    final message = error.message.toLowerCase();
    if (error.statusCode == '413' || message.contains('size') || message.contains('too large')) {
      return 'Files can be up to 20 MB.';
    }
    if (message.contains('mime')) return 'Use a photo or a PDF.';
    if (error.statusCode == '403' || message.contains('row-level security') || message.contains('unauthorized')) {
      return 'You don’t have access to this file.';
    }
    if (message.contains('not found')) return 'This file is no longer available.';
    return 'Couldn’t transfer the file. Check your connection and try again.';
  }
  return 'Something went wrong. Check your connection and try again.';
}
