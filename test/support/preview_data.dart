import 'dart:convert';
import 'dart:typed_data';

import 'package:famliq/data/famliq_api.dart';
import 'package:famliq/data/models.dart';
import 'package:famliq/state/family_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A fictional family for widget tests and screen previews. Nothing here touches the network.
FamilyController previewFamily(
    {bool owner = true, bool named = true, DateTime? now, bool events = true, bool vault = true}) {
  final t = now ?? DateTime.now();
  final today = DateTime.utc(t.year, t.month, t.day);
  String wall(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)} ${_two(d.hour)}:${_two(d.minute)}';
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
          localDue: wall(today.add(const Duration(days: 1, hours: 15, minutes: 30))),
          createdAt: t.subtract(const Duration(minutes: 12))),
      Pickup(id: 'p2', title: 'Swimming pickup', status: PickupStatus.accepted, assigneeId: owner ? 'u-maya' : 'u-omar',
          localDue: wall(today.add(const Duration(days: 2, hours: 16, minutes: 15))),
          createdAt: t.subtract(const Duration(hours: 5)),
          respondedAt: t.subtract(const Duration(hours: 1))),
      Pickup(id: 'p3', title: 'School pickup', status: PickupStatus.pending, assigneeId: 'u-omar',
          localDue: wall(today.add(const Duration(days: 3, hours: 15, minutes: 30))),
          createdAt: t.subtract(const Duration(days: 1))),
    ],
    events: [
      if (events) ...[
        FamilyEvent(id: 'e1', title: 'Football practice', category: EventCategory.sports,
            start: today.add(const Duration(hours: 16, minutes: 30)), end: today.add(const Duration(hours: 18)),
            location: 'Al Majaz Park', driverId: 'u-maya', forIds: const ['u-omar'], weekly: true, createdBy: ownerId,
            notes: 'Bring the blue kit and a water bottle. Coach wants players there 10 min early.'),
        FamilyEvent(id: 'e2', title: 'Dentist', category: EventCategory.health,
            start: today.add(const Duration(hours: 16, minutes: 30)), end: today.add(const Duration(hours: 17, minutes: 15)),
            location: 'Smile Clinic', driverId: 'u-maya', createdBy: 'u-maya'),
        FamilyEvent(id: 'e3', title: 'School drop-off', category: EventCategory.school,
            start: today.add(const Duration(hours: 7, minutes: 30)), end: today.add(const Duration(hours: 8)),
            driverId: ownerId, weekly: true, createdBy: ownerId),
        FamilyEvent(id: 'e4', title: 'Grandma visits', category: EventCategory.family,
            start: today.add(const Duration(days: 2)), end: today.add(const Duration(days: 2, hours: 23, minutes: 59)),
            allDay: true, createdBy: ownerId),
      ],
    ],
    vault: [
      if (vault) ...[
        VaultDoc(id: 'd1', circleId: 'fam-1', title: 'Emirates ID', folder: VaultFolder.ids, belongsTo: 'u-maya',
            expiresOn: today.add(const Duration(days: 30)), docNumber: '784-1990-1234567-1',
            storagePath: 'fam-1/d1/front.png', mimeType: 'image/png', sizeBytes: 70, createdBy: ownerId,
            createdAt: t.subtract(const Duration(days: 20)), notes: 'Renew at the ICP centre — bring a new photo.'),
        VaultDoc(id: 'd2', circleId: 'fam-1', title: 'Passport', folder: VaultFolder.ids, belongsTo: ownerId,
            expiresOn: today.add(const Duration(days: 1200)), docNumber: 'N1234567', createdBy: ownerId,
            storagePath: 'fam-1/d2/passport.jpg', mimeType: 'image/jpeg'),
        VaultDoc(id: 'd3', circleId: 'fam-1', title: 'Car registration', folder: VaultFolder.home, belongsTo: ownerId,
            expiresOn: today.add(const Duration(days: 45)), createdBy: ownerId,
            storagePath: 'fam-1/d3/mulkiya.jpg', mimeType: 'image/jpeg'),
        VaultDoc(id: 'd4', circleId: 'fam-1', title: 'Blood test results', folder: VaultFolder.medical, belongsTo: 'u-omar',
            createdBy: ownerId, storagePath: 'fam-1/d4/results.pdf', mimeType: 'application/pdf', sizeBytes: 412000,
            originalName: 'results.pdf'),
        VaultDoc(id: 'd5', circleId: 'fam-1', title: 'Tenancy contract', folder: VaultFolder.home,
            expiresOn: today.add(const Duration(days: 95)), createdBy: ownerId,
            storagePath: 'fam-1/d5/tenancy.pdf', mimeType: 'application/pdf'),
        VaultDoc(id: 'd6', circleId: 'fam-1', title: 'School report', folder: VaultFolder.school, belongsTo: 'u-omar',
            createdBy: ownerId, storagePath: 'fam-1/d6/report.pdf', mimeType: 'application/pdf'),
        VaultDoc(id: 'd7', circleId: 'fam-1', title: 'AC warranty', folder: VaultFolder.warranties,
            expiresOn: today.add(const Duration(days: 400)), createdBy: ownerId, private: true,
            storagePath: 'fam-1/d7/warranty.pdf', mimeType: 'application/pdf'),
      ],
    ],
    invites: [
      if (owner)
        Invite(id: 'i1', email: 'grandma@example.test', expiresAt: t.add(const Duration(hours: 40)),
            code: 'A1B2C3D4E5F60718'),
    ],
  );
  final controller = FamilyController(
    api: FamliqApi(client),
    families: [family],
    userId: me,
    email: owner ? 'sam@example.test' : 'maya@example.test',
    reloadFamilies: ({String? select}) async {},
    myName: named ? (owner ? 'Sam' : 'Maya') : '',
    data: data,
  );
  controller.cacheFile('fam-1/d1/front.png', previewCardPng);
  return controller;
}

/// A 1×1 PNG standing in for a scanned card in previews.
final previewCardPng = Uint8List.fromList(base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=='));

String _two(int n) => n.toString().padLeft(2, '0');
