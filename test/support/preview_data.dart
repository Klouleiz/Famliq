import 'package:famliq/data/famliq_api.dart';
import 'package:famliq/data/models.dart';
import 'package:famliq/state/family_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A fictional family for widget tests and screen previews. Nothing here touches the network.
FamilyController previewFamily({bool owner = true, bool named = true, DateTime? now}) {
  final t = now ?? DateTime.now();
  final client = SupabaseClient(
    'http://localhost:54321',
    'preview-anon-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  const ownerId = 'u-sam';
  final me = owner ? ownerId : 'u-maya';
  final family = const Family(id: 'fam-1', name: 'The Klouleiz', timezone: 'Asia/Dubai', ownerId: ownerId);
  final data = FamilySnapshot(
    members: [
      Member(userId: ownerId, displayName: 'Sam', email: owner ? 'sam@example.test' : null, isOwner: true,
          joinedAt: t.subtract(const Duration(days: 6))),
      Member(userId: 'u-maya', displayName: 'Maya', email: 'maya@example.test',
          joinedAt: t.subtract(const Duration(hours: 3))),
      Member(userId: 'u-omar', displayName: 'Omar', email: owner ? 'omar@example.test' : null,
          joinedAt: t.subtract(const Duration(days: 2))),
    ],
    pickups: [
      Pickup(id: 'p1', title: 'School pickup', status: PickupStatus.pending, assigneeId: me,
          localDue: '2026-11-29 15:30', createdAt: t.subtract(const Duration(minutes: 12))),
      Pickup(id: 'p2', title: 'Swimming pickup', status: PickupStatus.accepted, assigneeId: owner ? 'u-maya' : 'u-omar',
          localDue: '2026-11-30 16:15', createdAt: t.subtract(const Duration(hours: 5)),
          respondedAt: t.subtract(const Duration(hours: 1))),
      Pickup(id: 'p3', title: 'School pickup', status: PickupStatus.pending, assigneeId: 'u-omar',
          localDue: '2026-12-01 15:30', createdAt: t.subtract(const Duration(days: 1))),
    ],
    invites: [
      if (owner)
        Invite(id: 'i1', email: 'grandma@example.test', expiresAt: t.add(const Duration(hours: 40)),
            code: 'A1B2C3D4E5F60718'),
    ],
  );
  return FamilyController(
    api: FamliqApi(client),
    families: [family],
    userId: me,
    email: owner ? 'sam@example.test' : 'maya@example.test',
    reloadFamilies: ({String? select}) async {},
    myName: named ? (owner ? 'Sam' : 'Maya') : '',
    data: data,
  );
}
