enum SharePermission {
  view,
  download,
  editor,
  admin,
}

class ShareModel {
  final String shareId;
  final String documentId;
  final String ownerId;
  final String recipientEmail;
  final SharePermission permission;
  final DateTime? expiresAt;
  final DateTime createdAt;
  final bool isActive;
  final String? documentName;
  final bool isPasswordProtected;

  ShareModel({
    required this.shareId,
    required this.documentId,
    required this.ownerId,
    required this.recipientEmail,
    required this.permission,
    this.expiresAt,
    required this.createdAt,
    this.isActive = true,
    this.documentName,
    this.isPasswordProtected = false,
  });

  factory ShareModel.fromJson(Map<String, dynamic> json) {
    return ShareModel(
      shareId: (json['share_id'] ?? json['shareId'] ?? '').toString(),
      documentId: (json['document_id'] ?? json['documentId'] ?? '').toString(),
      ownerId: (json['owner_id'] ?? json['ownerId'] ?? '').toString(),
      recipientEmail: (json['shared_with_email'] ?? json['recipientEmail'] ?? '').toString(),
      permission: _parsePermission(json['permission']),
      expiresAt: json['expiry_date'] != null
          ? DateTime.tryParse(json['expiry_date'].toString())
          : json['expiresAt'] != null
              ? DateTime.tryParse(json['expiresAt'].toString())
              : null,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'].toString())
          : json['createdAt'] != null
              ? DateTime.parse(json['createdAt'].toString())
              : DateTime.now(),
      isActive: json['is_active'] ?? json['isActive'] ?? true,
      documentName: (json['file_name'] ?? json['documentName'])?.toString(),
      isPasswordProtected: json['is_password_protected'] ?? json['isPasswordProtected'] ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'share_id': shareId,
      'document_id': documentId,
      'owner_id': ownerId,
      'shared_with_email': recipientEmail,
      'permission': permission.name,
      'expiry_date': expiresAt?.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      'is_active': isActive,
    };
  }

  static SharePermission _parsePermission(String? perm) {
    switch (perm) {
      case 'download':
        return SharePermission.download;
      case 'editor':
        return SharePermission.editor;
      case 'admin':
        return SharePermission.admin;
      default:
        return SharePermission.view;
    }
  }

  /// Human-readable label for the permission
  static String permissionLabel(SharePermission p) {
    switch (p) {
      case SharePermission.view:
        return 'Viewer';
      case SharePermission.download:
        return 'Downloader';
      case SharePermission.editor:
        return 'Editor';
      case SharePermission.admin:
        return 'Admin';
    }
  }

  /// Description of what the permission allows
  static String permissionDescription(SharePermission p) {
    switch (p) {
      case SharePermission.view:
        return 'Can view the document';
      case SharePermission.download:
        return 'Can view and download';
      case SharePermission.editor:
        return 'Can view, download, and edit';
      case SharePermission.admin:
        return 'Full access including sharing';
    }
  }
}
