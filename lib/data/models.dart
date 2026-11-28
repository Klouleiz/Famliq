/// Plain data classes for the rows the pilot reads. Parsing is defensive so a
/// missing column shows as empty text instead of crashing a screen.
library;

class Family {
  const Family({required this.id, required this.name, required this.timezone, required this.ownerId});
  final String id;
  final String name;
  final String timezone;
  final String ownerId;

  factory Family.fromRow(Map<String, dynamic> row) => Family(
        id: row['id'] as String,
        name: (row['name'] as String?) ?? '',
        timezone: (row['timezone'] as String?) ?? '',
        ownerId: (row['owner_id'] as String?) ?? '',
      );
}

enum InviteState { pending, accepted, revoked, expired }

class Invite {
  const Invite({
    required this.id,
    required this.email,
    required this.expiresAt,
    this.acceptedAt,
    this.acceptedBy,
    this.revokedAt,
  });
  final String id;
  final String email;
  final DateTime? expiresAt;
  final DateTime? acceptedAt;
  final String? acceptedBy;
  final DateTime? revokedAt;

  factory Invite.fromRow(Map<String, dynamic> row) => Invite(
        id: row['id'] as String,
        email: (row['email'] as String?) ?? '',
        expiresAt: _date(row['expires_at']),
        acceptedAt: _date(row['accepted_at']),
        acceptedBy: row['accepted_by'] as String?,
        revokedAt: _date(row['revoked_at']),
      );

  InviteState stateAt(DateTime now) {
    if (acceptedAt != null) return InviteState.accepted;
    if (revokedAt != null) return InviteState.revoked;
    final expires = expiresAt;
    if (expires == null || !expires.isAfter(now)) return InviteState.expired;
    return InviteState.pending;
  }
}

class Member {
  const Member({required this.userId});
  final String userId;

  factory Member.fromRow(Map<String, dynamic> row) => Member(userId: row['user_id'] as String);
}

enum PickupStatus { pending, accepted, declined }

class Pickup {
  const Pickup({
    required this.id,
    required this.title,
    required this.status,
    required this.assigneeId,
    required this.localDue,
  });
  final String id;
  final String title;
  final PickupStatus status;
  final String assigneeId;

  /// Family-local wall time from the server, formatted 'YYYY-MM-DD HH24:MI'.
  final String localDue;

  factory Pickup.fromRow(Map<String, dynamic> row) => Pickup(
        id: row['id'] as String,
        title: (row['title'] as String?) ?? '',
        status: switch (row['status']) {
          'Accepted' => PickupStatus.accepted,
          'Declined' => PickupStatus.declined,
          _ => PickupStatus.pending,
        },
        assigneeId: (row['assignee_id'] as String?) ?? '',
        localDue: (row['local_due'] as String?) ?? '',
      );
}

class FamilySnapshot {
  const FamilySnapshot({required this.pickups, required this.members, required this.invites});
  final List<Pickup> pickups;
  final List<Member> members;
  final List<Invite> invites;

  /// Owners can see invite emails, which double as member names in the pilot.
  String memberLabel(String userId, {required String currentUserId, required String ownerId}) {
    if (userId == currentUserId) return 'You';
    for (final invite in invites) {
      if (invite.acceptedBy == userId) return invite.email;
    }
    if (userId == ownerId) return 'Family owner';
    return 'Family member';
  }
}

DateTime? _date(Object? value) => value is String ? DateTime.tryParse(value) : null;
