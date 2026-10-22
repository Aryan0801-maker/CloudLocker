import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:digital_locker/shared/models/group_model.dart';
import 'package:digital_locker/features/sharing/widgets/invitation_card.dart';

void main() {
  group('GroupInvitation.fromJson', () {
    test('parses a pending invitation from the backend payload', () {
      final inv = GroupInvitation.fromJson({
        'invitation_id': 'inv-1',
        'group_id': 'grp-1',
        'group_name': 'College Project',
        'group_description': 'Cloud Locker Project',
        'sender_id': 'u-1',
        'sender_name': 'Aryan',
        'sender_email': 'aryan@example.com',
        'receiver_id': 'u-2',
        'status': 'PENDING',
        'created_at': '2026-09-27T10:00:00Z',
        'responded_at': null,
      });

      expect(inv.invitationId, 'inv-1');
      expect(inv.groupName, 'College Project');
      expect(inv.senderName, 'Aryan');
      expect(inv.isPending, isTrue);
      expect(inv.isAccepted, isFalse);
      expect(inv.isRejected, isFalse);
    });

    test('ACCEPTED / REJECTED statuses are recognised', () {
      final accepted = GroupInvitation.fromJson(
          {'invitation_id': 'a', 'group_id': 'g', 'group_name': 'G', 'status': 'ACCEPTED'});
      final rejected = GroupInvitation.fromJson(
          {'invitation_id': 'r', 'group_id': 'g', 'group_name': 'G', 'status': 'REJECTED'});

      expect(accepted.isAccepted, isTrue);
      expect(accepted.isPending, isFalse);
      expect(rejected.isRejected, isTrue);
    });

    test('missing fields fall back to safe defaults', () {
      final inv = GroupInvitation.fromJson(const {});
      expect(inv.status, 'PENDING');
      expect(inv.groupName, '');
      expect(inv.isPending, isTrue);
    });
  });

  group('GroupFile.fromJson', () {
    test('parses a group file with nested shared_by', () {
      final file = GroupFile.fromJson({
        'group_file_id': 'gf-1',
        'file_id': 'doc-1',
        'file_name': 'project.pdf',
        'file_type': 'application/pdf',
        'file_size': 1234,
        'is_encrypted': false,
        'role': 'viewer',
        'allow_download': true,
        'shared_by': {'user_id': 'u-1', 'name': 'Aryan'},
        'shared_at': '2026-09-27T10:00:00Z',
      });

      expect(file.fileName, 'project.pdf');
      expect(file.sharedByUserId, 'u-1');
      expect(file.sharedByName, 'Aryan');
      expect(file.role, 'viewer');
      expect(file.isEncrypted, isFalse);
    });
  });

  group('ShareGroup roles', () {
    test('parses OWNER role from GET /groups', () {
      final group = ShareGroup.fromJson({
        'id': 'g1',
        'name': 'Family',
        'member_count': 4,
        'file_count': 2,
        'role': 'OWNER',
      });
      expect(group.isOwner, isTrue);
      expect(group.memberCount, 4);
      expect(group.fileCount, 2);
    });

    test('defaults to MEMBER when role is absent', () {
      final group = ShareGroup.fromJson({'id': 'g1', 'name': 'Friends'});
      expect(group.isOwner, isFalse);
      expect(group.role, 'MEMBER');
    });
  });

  group('InvitationCard widget', () {
    testWidgets('pending invitation shows Accept and Reject buttons',
        (tester) async {
      var accepted = false;
      var rejected = false;

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: InvitationCard(
            invitation: const GroupInvitation(
              invitationId: 'inv-1',
              groupId: 'g1',
              groupName: 'College Project',
              senderId: 'u1',
              senderName: 'Aryan',
              status: 'PENDING',
            ),
            onAccept: () => accepted = true,
            onReject: () => rejected = true,
          ),
        ),
      ));

      expect(find.text('College Project'), findsOneWidget);
      expect(find.text('Invited by: Aryan'), findsOneWidget);
      expect(find.text('Accept'), findsOneWidget);
      expect(find.text('Reject'), findsOneWidget);

      await tester.tap(find.text('Accept'));
      expect(accepted, isTrue);
      expect(rejected, isFalse);

      await tester.tap(find.text('Reject'));
      expect(rejected, isTrue);
    });

    testWidgets('responded invitation hides the action buttons',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
          body: InvitationCard(
            invitation: GroupInvitation(
              invitationId: 'inv-2',
              groupId: 'g1',
              groupName: 'Family',
              senderId: 'u2',
              senderName: 'Rahul',
              status: 'REJECTED',
            ),
            onAccept: null,
            onReject: null,
          ),
        ),
      ));

      expect(find.text('Family'), findsOneWidget);
      expect(find.text('Accept'), findsNothing);
      expect(find.text('Reject'), findsNothing);
      expect(find.text('rejected'), findsOneWidget);
    });
  });
}
