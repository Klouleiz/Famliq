import 'package:famliq/data/format.dart';
import 'package:famliq/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('invite codes', () {
    test('formats 16 characters as four groups', () {
      expect(formatInviteCode('abcd1234ef567890'), 'ABCD-1234-EF56-7890');
    });
    test('accepts pasted codes with dashes or spaces', () {
      expect(looksLikeInviteCode('abcd-1234 ef56-7890'), isTrue);
      expect(looksLikeInviteCode('ABCD-1234'), isFalse);
      expect(looksLikeInviteCode('ZZZZ-1234-EF56-7890'), isFalse);
    });
  });

  group('times', () {
    test('sends wall time without an offset so Postgres applies the family timezone', () {
      expect(localWallTime(DateTime(2026, 11, 30), 15, 5), '2026-11-30T15:05:00');
    });
    test('shows the server family-local time in a friendly form', () {
      expect(friendlyDue('2026-11-26 15:30'), 'Thu 26 Nov · 15:30');
      expect(friendlyDue('not a date'), 'not a date');
    });
  });

  test('email check', () {
    expect(looksLikeEmail('owner@example.test'), isTrue);
    expect(looksLikeEmail('owner@example'), isFalse);
    expect(looksLikeEmail('two words@example.test'), isFalse);
  });

  group('invites', () {
    final now = DateTime.utc(2026, 11, 26, 12);
    Invite invite({String? accepted, String? revoked, String expires = '2026-11-27T12:00:00Z'}) => Invite.fromRow({
          'id': 'i1',
          'email': 'member@example.test',
          'expires_at': expires,
          'accepted_at': accepted,
          'revoked_at': revoked,
        });

    test('pending until it expires', () {
      expect(invite().stateAt(now), InviteState.pending);
      expect(invite(expires: '2026-11-26T11:00:00Z').stateAt(now), InviteState.expired);
    });
    test('accepted and revoked win over expiry', () {
      expect(invite(accepted: '2026-11-26T10:00:00Z', expires: '2026-11-26T11:00:00Z').stateAt(now), InviteState.accepted);
      expect(invite(revoked: '2026-11-26T10:00:00Z').stateAt(now), InviteState.revoked);
    });
  });

  test('member labels use the invite email the member accepted', () {
    final snapshot = FamilySnapshot(
      pickups: const [],
      members: const [Member(userId: 'owner'), Member(userId: 'm2')],
      invites: [
        Invite.fromRow({
          'id': 'i1',
          'email': 'member@example.test',
          'expires_at': '2026-11-27T12:00:00Z',
          'accepted_at': '2026-11-26T10:00:00Z',
          'accepted_by': 'm2',
        }),
      ],
    );
    expect(snapshot.memberLabel('owner', currentUserId: 'owner', ownerId: 'owner'), 'You');
    expect(snapshot.memberLabel('m2', currentUserId: 'owner', ownerId: 'owner'), 'member@example.test');
    expect(snapshot.memberLabel('owner', currentUserId: 'm2', ownerId: 'owner'), 'Family owner');
  });

  test('pickup status parsing', () {
    Pickup p(String status) => Pickup.fromRow({'id': 't', 'title': 'School pickup', 'status': status,
        'assignee_id': 'm2', 'local_due': '2026-11-30 15:30'});
    expect(p('Accepted').status, PickupStatus.accepted);
    expect(p('Declined').status, PickupStatus.declined);
    expect(p('Pending').status, PickupStatus.pending);
  });
}
