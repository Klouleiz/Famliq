import 'dart:convert';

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

  // HM1 / CA3 / CA4 — briefing and school pickups.
  Future<FamilySnapshot> snapshot(String familyId) async {
    final results = await Future.wait<List<Map<String, dynamic>>>([
      client.rpc('ayora_briefing', params: {'p_circle': familyId})
          .then((rows) => (rows as List).cast<Map<String, dynamic>>()),
      client.from('circle_members').select().eq('circle_id', familyId),
      client.from('circle_invites').select().eq('circle_id', familyId).order('expires_at', ascending: false),
    ]);
    return FamilySnapshot(
      pickups: results[0].map(Pickup.fromRow).toList(),
      members: results[1].map(Member.fromRow).toList(),
      invites: results[2].map(Invite.fromRow).toList(),
    );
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
}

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
    return message;
  }
  return 'Something went wrong. Check your connection and try again.';
}
