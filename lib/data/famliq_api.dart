import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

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
    ]);
    final clock = await _clockOffset(familyId);
    return FamilySnapshot(
      pickups: results[0].map(Pickup.fromRow).toList(),
      members: results[1].map(Member.fromRow).toList(),
      invites: results[2].map(Invite.fromRow).toList(),
      events: results[3].map(FamilyEvent.fromRow).toList(),
      vault: results[4].map(VaultDoc.fromRow).toList(),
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
    if (message.contains('Only the person who added this document')) {
      return 'Only the person who added this document or the organizer can change it.';
    }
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
