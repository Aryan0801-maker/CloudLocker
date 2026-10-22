import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../../shared/models/file_permissions_model.dart';

// ============================================================
// Shared By Me (new system)
// ============================================================
class SharedByMeNotifier extends StateNotifier<AsyncValue<List<SharedByMeModel>>> {
  final ApiClient _api = ApiClient();

  SharedByMeNotifier() : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final response = await _api.get('/files/shared-by-me');
      final rawList = (response.data as List? ?? []);
      final items = rawList
          .map((e) => SharedByMeModel.fromJson(e as Map<String, dynamic>))
          .toList();
      state = AsyncValue.data(items);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Share a file with a user.
  ///
  /// [recipientKey] is required for end-to-end encrypted files: the file
  /// encryption key wrapped to the recipient's public key (JSON string).
  /// Returns the share response on success.
  Future<Map<String, dynamic>?> shareFile({
    required String fileId,
    required String email,
    required String role,
    bool allowDownload = true,
    DateTime? expiresAt,
    String? recipientKey,
  }) async {
    try {
      final response = await _api.post('/files/$fileId/share', data: {
        'user_email': email,
        'role': role,
        'allow_download': allowDownload,
        if (expiresAt != null) 'expires_at': expiresAt.toIso8601String(),
        if (recipientKey != null) 'recipient_key': recipientKey,
      });
      await load();
      return response.data as Map<String, dynamic>?;
    } catch (e) {
      rethrow;
    }
  }

  /// Update a share's role or download permission.
  Future<void> updateShare({
    required String fileId,
    required String shareId,
    String? role,
    bool? allowDownload,
  }) async {
    try {
      await _api.patch('/files/$fileId/shares/$shareId', data: {
        if (role != null) 'role': role,
        if (allowDownload != null) 'allow_download': allowDownload,
      });
      await load();
    } catch (e) {
      rethrow;
    }
  }

  /// Get all shares for a file (owner only).
  Future<Map<String, dynamic>?> getFileShares(String fileId) async {
    try {
      final response = await _api.get('/files/$fileId/shares');
      return response.data as Map<String, dynamic>?;
    } catch (e) {
      rethrow;
    }
  }

  /// Revoke access for a shared user.
  ///
  /// If [shareId] is empty (stale list item), it is resolved from
  /// GET /files/{fileId}/shares via [userId] before the delete is issued,
  /// so revoke works even with an outdated in-memory list.
  Future<void> revoke(String fileId, String shareId, {String? userId}) async {
    shareId = shareId.trim();
    if (shareId.isEmpty) {
      final res = await _api.get('/files/$fileId/shares');
      final data = res.data is Map ? res.data as Map : const {};
      final users = (data['shared_users'] as List?) ?? [];
      String? resolved;
      for (final u in users) {
        if (u is! Map) continue;
        if (userId != null && userId.isNotEmpty && u['user_id'] == userId) {
          resolved = (u['share_id'] ?? u['id'])?.toString();
          break;
        }
      }
      if (resolved == null || resolved.isEmpty) {
        throw Exception('Could not resolve the share id — reopen the Sharing tab and try again');
      }
      shareId = resolved;
    }
    try {
      await _api.delete('/files/$fileId/shares/$shareId');
      await load();
    } catch (e) {
      rethrow;
    }
  }

  /// Share a file with all members of a group.
  ///
  /// [recipientKeys] maps member email -> wrapped file key JSON; required
  /// for end-to-end encrypted files. Members without a key are reported
  /// back as failed (the server refuses to create unreadable shares).
  Future<Map<String, dynamic>?> shareWithGroup({
    required String fileId,
    required String groupId,
    required String role,
    bool allowDownload = true,
    String? expiresAt,
    Map<String, String>? recipientKeys,
  }) async {
    try {
      // Spec endpoint: POST /groups/{group_id}/files
      // (server verifies the caller is a member of the group + owner of the file)
      final response = await _api.post('/groups/$groupId/files', data: {
        'file_id': fileId,
        'role': role,
        'allow_download': allowDownload,
        if (expiresAt != null) 'expires_at': expiresAt,
        if (recipientKeys != null && recipientKeys.isNotEmpty) 'recipient_keys': recipientKeys,
      });
      await load();
      return response.data as Map<String, dynamic>?;
    } catch (e) {
      rethrow;
    }
  }
}

// ============================================================
// Shared With Me (new system)
// ============================================================
class SharedWithMeNotifier extends StateNotifier<AsyncValue<List<SharedWithMeModel>>> {
  final ApiClient _api = ApiClient();

  SharedWithMeNotifier() : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final response = await _api.get('/files/shared-with-me');
      final rawList = (response.data as List? ?? []);
      final items = rawList
          .map((e) => SharedWithMeModel.fromJson(e as Map<String, dynamic>))
          .toList();
      state = AsyncValue.data(items);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Verify file password and get an access token.
  Future<String?> verifyFilePassword(String fileId, String password) async {
    try {
      final response = await _api.post('/files/$fileId/verify-password', data: {
        'password': password,
      });
      return response.data['access_token'] as String?;
    } catch (e) {
      rethrow;
    }
  }

  /// Get a short-lived signed URL for viewing a shared file.
  Future<String?> getViewUrl(String fileId, {String? accessToken}) async {
    try {
      final query = <String, String>{};
      if (accessToken != null) query['access_token'] = accessToken;
      final response = await _api.get('/files/$fileId/view', queryParameters: query.isNotEmpty ? query : null);
      return response.data['signed_url'] as String?;
    } catch (e) {
      rethrow;
    }
  }

  /// Fetch the raw bytes of a shared file (used for end-to-end encrypted
  /// files so the client can decrypt locally). Server-side view/download
  /// permission checks and the password gate are enforced on this endpoint.
  Future<Uint8List> fetchRawBytes(String fileId, {String? accessToken, bool forDownload = false}) {
    final path = forDownload ? '/files/$fileId/raw-download' : '/files/$fileId/raw';
    return _api.getBytes(
      path,
      queryParameters: accessToken != null ? {'access_token': accessToken} : null,
    );
  }

  /// Fetch server-watermarked bytes for a regular (plaintext) shared file.
  Future<Uint8List> fetchWatermarkedBytes(String fileId, {String? accessToken}) {
    return _api.getBytes(
      '/files/$fileId/download-watermarked',
      queryParameters: accessToken != null ? {'access_token': accessToken} : null,
    );
  }

  /// Get a short-lived signed URL for downloading a shared file.
  Future<String?> getDownloadUrl(String fileId, {String? accessToken}) async {
    try {
      final query = <String, String>{};
      if (accessToken != null) query['access_token'] = accessToken;
      final response = await _api.get('/files/$fileId/download', queryParameters: query.isNotEmpty ? query : null);
      return response.data['signed_url'] as String?;
    } catch (e) {
      rethrow;
    }
  }

  /// Get a watermarked download URL (adds invisible watermark with user email).
  Future<String?> getWatermarkedDownloadUrl(String fileId, {String? accessToken}) async {
    try {
      final query = <String, String>{};
      if (accessToken != null) query['access_token'] = accessToken;
      final response = await _api.get('/files/$fileId/download-watermarked', queryParameters: query.isNotEmpty ? query : null);
      // The endpoint returns the file directly, not a URL
      // For watermarked downloads, we return a special marker
      return 'watermarked:${response.data}';
    } catch (e) {
      rethrow;
    }
  }

  /// Get sharing info for a file (who shared it, who it's shared with).
  Future<Map<String, dynamic>?> getSharingInfo(String fileId) async {
    try {
      final response = await _api.get('/files/$fileId/sharing-info');
      return response.data as Map<String, dynamic>?;
    } catch (e) {
      rethrow;
    }
  }

  /// Leave a shared file (remove yourself).
  Future<void> leaveShare(String fileId) async {
    try {
      await _api.post('/files/$fileId/leave');
      await load();
    } catch (e) {
      rethrow;
    }
  }
}

// ============================================================
// File Permissions
// ============================================================
class FilePermissionsNotifier extends StateNotifier<AsyncValue<FilePermissionsModel>> {
  final ApiClient _api = ApiClient();
  final String fileId;

  FilePermissionsNotifier(this.fileId) : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final response = await _api.get('/files/$fileId/permissions');
      state = AsyncValue.data(
        FilePermissionsModel.fromJson(response.data as Map<String, dynamic>),
      );
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }
}

// ============================================================
// User Search
// ============================================================
class UserSearchNotifier extends StateNotifier<AsyncValue<List<UserSearchResult>>> {
  final ApiClient _api = ApiClient();

  UserSearchNotifier() : super(const AsyncValue.data([]));

  Future<void> search(String email) async {
    if (email.length < 2) {
      state = const AsyncValue.data([]);
      return;
    }
    try {
      final response = await _api.get('/files/users/search', queryParameters: {'email': email});
      final rawList = (response.data as List? ?? []);
      final results = rawList
          .map((e) => UserSearchResult.fromJson(e as Map<String, dynamic>))
          .toList();
      state = AsyncValue.data(results);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }
}



// ============================================================
// Providers
// ============================================================
final sharedByMeProvider =
    StateNotifierProvider<SharedByMeNotifier, AsyncValue<List<SharedByMeModel>>>(
        (ref) => SharedByMeNotifier());

final sharedWithMeProvider =
    StateNotifierProvider<SharedWithMeNotifier, AsyncValue<List<SharedWithMeModel>>>(
        (ref) => SharedWithMeNotifier());

final filePermissionsProvider =
    StateNotifierProvider.family<FilePermissionsNotifier, AsyncValue<FilePermissionsModel>, String>(
        (ref, fileId) => FilePermissionsNotifier(fileId));

final userSearchProvider =
    StateNotifierProvider<UserSearchNotifier, AsyncValue<List<UserSearchResult>>>(
        (ref) => UserSearchNotifier());


