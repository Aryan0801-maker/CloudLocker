/// Represents the current user's permissions on a specific file.
/// Received from the backend's /files/{file_id}/permissions endpoint.
class FilePermissionsModel {
  final bool canView;
  final bool canDownload;
  final bool canEdit;
  final bool canShare;
  final bool canDelete;
  final bool canManagePermissions;

  const FilePermissionsModel({
    required this.canView,
    required this.canDownload,
    required this.canEdit,
    required this.canShare,
    required this.canDelete,
    required this.canManagePermissions,
  });

  factory FilePermissionsModel.fromJson(Map<String, dynamic> json) {
    return FilePermissionsModel(
      canView: json['can_view'] ?? false,
      canDownload: json['can_download'] ?? false,
      canEdit: json['can_edit'] ?? false,
      canShare: json['can_share'] ?? false,
      canDelete: json['can_delete'] ?? false,
      canManagePermissions: json['can_manage_permissions'] ?? false,
    );
  }

  /// No permissions at all
  factory FilePermissionsModel.none() => const FilePermissionsModel(
    canView: false,
    canDownload: false,
    canEdit: false,
    canShare: false,
    canDelete: false,
    canManagePermissions: false,
  );

  /// Full owner permissions
  factory FilePermissionsModel.owner() => const FilePermissionsModel(
    canView: true,
    canDownload: true,
    canEdit: true,
    canShare: true,
    canDelete: true,
    canManagePermissions: true,
  );
}

/// Represents a single share record for a file.
class FileShareModel {
  final String shareId;
  final String fileId;
  final String userId;
  final String userName;
  final String userEmail;
  final String role; // 'viewer' or 'editor'
  final bool allowDownload;
  final String? sharedAt;

  const FileShareModel({
    required this.shareId,
    required this.fileId,
    required this.userId,
    required this.userName,
    required this.userEmail,
    required this.role,
    this.allowDownload = true,
    this.sharedAt,
  });

  factory FileShareModel.fromJson(Map<String, dynamic> json) {
    return FileShareModel(
      shareId: (json['share_id'] ?? json['id'] ?? '').toString(),
      fileId: (json['file_id'] ?? '').toString(),
      userId: (json['user_id'] ?? '').toString(),
      userName: (json['name'] ?? json['user_name'] ?? '').toString(),
      userEmail: (json['email'] ?? json['user_email'] ?? '').toString(),
      role: (json['role'] ?? 'viewer').toString(),
      allowDownload: json['allow_download'] ?? true,
      sharedAt: json['shared_at'] ?? json['created_at']?.toString(),
    );
  }

  bool get isViewer => role == 'viewer';
  bool get isEditor => role == 'editor';
}

/// Represents a file shared with the current user.
class SharedWithMeModel {
  final String fileId;
  final String fileName;
  final String? fileType;
  final int? fileSize;
  final bool isPasswordProtected;
  final String ownerId;
  final String ownerName;
  final String ownerEmail;
  final String sharedByName;
  final String sharedByEmail;
  final String role;
  final bool allowDownload;
  final String shareId;
  final String? sharedAt;
  final String? expiresAt;

  /// End-to-end encryption: file bytes are AES-256-GCM ciphertext.
  final bool isEncrypted;

  /// The file key wrapped to THIS user (file_shares.recipient_key JSON).
  final String? recipientKey;

  const SharedWithMeModel({
    required this.fileId,
    required this.fileName,
    this.fileType,
    this.fileSize,
    this.isPasswordProtected = false,
    required this.ownerId,
    required this.ownerName,
    required this.ownerEmail,
    this.sharedByName = '',
    this.sharedByEmail = '',
    required this.role,
    this.allowDownload = true,
    required this.shareId,
    this.sharedAt,
    this.expiresAt,
    this.isEncrypted = false,
    this.recipientKey,
  });

  bool get isExpired {
    if (expiresAt == null) return false;
    try {
      return DateTime.now().toUtc().isAfter(DateTime.parse(expiresAt!));
    } catch (_) {
      return false;
    }
  }

  String? get expiryLabel {
    if (expiresAt == null) return null;
    try {
      final exp = DateTime.parse(expiresAt!);
      final now = DateTime.now().toUtc();
      final diff = exp.difference(now);
      if (diff.isNegative) return 'Expired';
      if (diff.inHours < 1) return '${diff.inMinutes}m left';
      if (diff.inDays < 1) return '${diff.inHours}h left';
      if (diff.inDays < 30) return '${diff.inDays}d left';
      return '${(diff.inDays / 30).floor()}mo left';
    } catch (_) {
      return null;
    }
  }

  factory SharedWithMeModel.fromJson(Map<String, dynamic> json) {
    return SharedWithMeModel(
      fileId: (json['file_id'] ?? '').toString(),
      fileName: (json['file_name'] ?? 'Unknown').toString(),
      fileType: json['file_type']?.toString(),
      fileSize: json['file_size'],
      isPasswordProtected: json['is_password_protected'] ?? false,
      ownerId: (json['owner_id'] ?? '').toString(),
      ownerName: (json['owner_name'] ?? '').toString(),
      ownerEmail: (json['owner_email'] ?? '').toString(),
      sharedByName: (json['shared_by_name'] ?? '').toString(),
      sharedByEmail: (json['shared_by_email'] ?? '').toString(),
      role: (json['role'] ?? 'viewer').toString(),
      allowDownload: json['allow_download'] ?? true,
      shareId: (json['share_id'] ?? '').toString(),
      sharedAt: json['shared_at']?.toString(),
      expiresAt: json['expires_at']?.toString(),
      isEncrypted: json['is_encrypted'] ?? false,
      recipientKey: json['recipient_key']?.toString(),
    );
  }
}

/// Represents a file shared by the current user.
class SharedByMeModel {
  final String fileId;
  final String fileName;
  final String? fileType;
  final int? fileSize;
  final int totalShared;
  final int viewerCount;
  final int editorCount;
  final String? lastSharedAt;
  final List<FileShareModel> sharedUsers;

  const SharedByMeModel({
    required this.fileId,
    required this.fileName,
    this.fileType,
    this.fileSize,
    required this.totalShared,
    required this.viewerCount,
    required this.editorCount,
    this.lastSharedAt,
    this.sharedUsers = const [],
  });

  factory SharedByMeModel.fromJson(Map<String, dynamic> json) {
    final usersList = (json['shared_users'] as List?)
            ?.map((e) => FileShareModel.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];

    return SharedByMeModel(
      fileId: (json['file_id'] ?? '').toString(),
      fileName: (json['file_name'] ?? 'Unknown').toString(),
      fileType: json['file_type']?.toString(),
      fileSize: json['file_size'],
      totalShared: json['total_shared'] ?? 0,
      viewerCount: json['viewer_count'] ?? 0,
      editorCount: json['editor_count'] ?? 0,
      lastSharedAt: json['last_shared_at']?.toString(),
      sharedUsers: usersList,
    );
  }
}

/// Search result for a user.
class UserSearchResult {
  final String userId;
  final String name;
  final String email;

  const UserSearchResult({
    required this.userId,
    required this.name,
    required this.email,
  });

  factory UserSearchResult.fromJson(Map<String, dynamic> json) {
    return UserSearchResult(
      userId: (json['user_id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
    );
  }
}
