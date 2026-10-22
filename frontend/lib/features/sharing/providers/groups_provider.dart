import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../../shared/models/group_model.dart';

// ============================================================
// Groups List
// ============================================================
class GroupsNotifier extends StateNotifier<AsyncValue<List<ShareGroup>>> {
  final ApiClient _api = ApiClient();

  GroupsNotifier() : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final response = await _api.get('/groups');
      final rawList = (response.data as List? ?? []);
      final items = rawList
          .map((e) => ShareGroup.fromJson(e as Map<String, dynamic>))
          .toList();
      state = AsyncValue.data(items);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<ShareGroup?> createGroup({
    required String name,
    String? description,
    String icon = 'group',
    String color = '#6366f1',
  }) async {
    try {
      final response = await _api.post('/groups', data: {
        'name': name,
        if (description != null) 'description': description,
        'icon': icon,
        'color': color,
      });
      await load();
      return ShareGroup.fromJson(response.data as Map<String, dynamic>);
    } catch (e) {
      rethrow;
    }
  }

  Future<void> deleteGroup(String groupId) async {
    try {
      await _api.delete('/groups/$groupId');
      await load();
    } catch (e) {
      rethrow;
    }
  }
}

// ============================================================
// Group Detail (with members)
// ============================================================
class GroupDetailNotifier extends StateNotifier<AsyncValue<ShareGroupDetail>> {
  final ApiClient _api = ApiClient();
  final String groupId;

  GroupDetailNotifier(this.groupId) : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final response = await _api.get('/groups/$groupId');
      state = AsyncValue.data(
        ShareGroupDetail.fromJson(response.data as Map<String, dynamic>),
      );
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> inviteMember(String email) async {
    try {
      // Backend creates a PENDING invitation; the user joins only after Accept.
      await _api.post('/groups/$groupId/invite', data: {'email': email});
      await load();
    } catch (e) {
      rethrow;
    }
  }

  Future<void> removeMember(String memberUserId) async {
    try {
      await _api.delete('/groups/$groupId/members/$memberUserId');
      await load();
    } catch (e) {
      rethrow;
    }
  }
}

// ============================================================
// Group Files (files shared with a group)
// ============================================================
class GroupFilesNotifier extends StateNotifier<AsyncValue<List<GroupFile>>> {
  final ApiClient _api = ApiClient();
  final String groupId;

  GroupFilesNotifier(this.groupId) : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final response = await _api.get('/groups/$groupId/files');
      final items = (response.data as List? ?? [])
          .map((e) => GroupFile.fromJson(e as Map<String, dynamic>))
          .toList();
      state = AsyncValue.data(items);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Share one of my files with this group (server verifies membership).
  Future<Map<String, dynamic>> shareFile({
    required String fileId,
    String role = 'viewer',
    bool allowDownload = true,
    Map<String, String>? recipientKeys,
  }) async {
    final response = await _api.post('/groups/$groupId/files', data: {
      'file_id': fileId,
      'role': role,
      'allow_download': allowDownload,
      if (recipientKeys != null && recipientKeys.isNotEmpty)
        'recipient_keys': recipientKeys,
    });
    await load();
    return response.data as Map<String, dynamic>;
  }
}

// ============================================================
// Group Invitations (I am the receiver)
// ============================================================
class GroupInvitationsNotifier
    extends StateNotifier<AsyncValue<List<GroupInvitation>>> {
  final ApiClient _api = ApiClient();

  /// Called after an accept so the My Groups list refreshes immediately.
  final void Function()? onGroupJoined;

  GroupInvitationsNotifier({this.onGroupJoined})
      : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final response = await _api.get('/group-invitations');
      final items = (response.data as List? ?? [])
          .map((e) => GroupInvitation.fromJson(e as Map<String, dynamic>))
          .toList();
      state = AsyncValue.data(items);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  int get pendingCount => state.valueOrNull
          ?.where((i) => i.isPending)
          .length ??
      0;

  /// Accept -> I become a MEMBER of the group.
  Future<void> accept(String invitationId) async {
    await _api.post('/group-invitations/$invitationId/accept');
    await load();
    // The new group must show up in My Groups immediately
    onGroupJoined?.call();
  }

  /// Reject -> I stay outside the group.
  Future<void> reject(String invitationId) async {
    await _api.post('/group-invitations/$invitationId/reject');
    await load();
  }
}

// ============================================================
// Providers
// ============================================================
final groupsProvider =
    StateNotifierProvider<GroupsNotifier, AsyncValue<List<ShareGroup>>>(
        (ref) => GroupsNotifier());

final groupDetailProvider = StateNotifierProvider.family<
    GroupDetailNotifier, AsyncValue<ShareGroupDetail>, String>(
    (ref, groupId) => GroupDetailNotifier(groupId));

final groupFilesProvider = StateNotifierProvider.family<
    GroupFilesNotifier, AsyncValue<List<GroupFile>>, String>(
    (ref, groupId) => GroupFilesNotifier(groupId));

final groupInvitationsProvider = StateNotifierProvider<
    GroupInvitationsNotifier, AsyncValue<List<GroupInvitation>>>(
    (ref) => GroupInvitationsNotifier(
  onGroupJoined: () => ref.read(groupsProvider.notifier).load(),
));
