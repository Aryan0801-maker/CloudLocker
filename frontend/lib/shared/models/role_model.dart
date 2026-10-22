/// Available role levels in the system
enum DocumentRole {
  viewer,
  editor,
  admin,
}

class DocumentRoleModel {
  final String id;
  final String userId;
  final String userName;
  final String userEmail;
  final DocumentRole role;
  final String? roleDescription;
  final String? grantedBy;
  final String? grantedAt;

  DocumentRoleModel({
    required this.id,
    required this.userId,
    required this.userName,
    required this.userEmail,
    required this.role,
    this.roleDescription,
    this.grantedBy,
    this.grantedAt,
  });

  factory DocumentRoleModel.fromJson(Map<String, dynamic> json) {
    return DocumentRoleModel(
      id: (json['id'] ?? '').toString(),
      userId: (json['user_id'] ?? '').toString(),
      userName: (json['user_name'] ?? '').toString(),
      userEmail: (json['user_email'] ?? '').toString(),
      role: _parseRole(json['role_name']),
      roleDescription: json['role_description']?.toString(),
      grantedBy: json['granted_by']?.toString(),
      grantedAt: json['granted_at']?.toString(),
    );
  }

  static DocumentRole _parseRole(String? role) {
    switch (role) {
      case 'editor':
        return DocumentRole.editor;
      case 'admin':
        return DocumentRole.admin;
      default:
        return DocumentRole.viewer;
    }
  }

  /// Human-readable label for the role
  static String roleLabel(DocumentRole r) {
    switch (r) {
      case DocumentRole.viewer:
        return 'Viewer';
      case DocumentRole.editor:
        return 'Editor';
      case DocumentRole.admin:
        return 'Admin';
    }
  }

  /// Description of what the role allows
  static String getDescription(DocumentRole r) {
    switch (r) {
      case DocumentRole.viewer:
        return 'Can view the document';
      case DocumentRole.editor:
        return 'Can view and edit the document';
      case DocumentRole.admin:
        return 'Full access including sharing with others';
    }
  }
}

/// System-wide role definition
class RoleDefinition {
  final String roleId;
  final String roleName;
  final String? description;

  RoleDefinition({
    required this.roleId,
    required this.roleName,
    this.description,
  });

  factory RoleDefinition.fromJson(Map<String, dynamic> json) {
    return RoleDefinition(
      roleId: (json['role_id'] ?? '').toString(),
      roleName: (json['role_name'] ?? '').toString(),
      description: json['description']?.toString(),
    );
  }
}
