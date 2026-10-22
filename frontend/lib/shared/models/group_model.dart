/// A user-created group for batch file sharing.
class ShareGroup {
  final String id;
  final String name;
  final String description;
  final String icon;
  final String color;
  final int memberCount;
  final int fileCount;

  /// The current user's role in this group: 'OWNER' or 'MEMBER'.
  final String role;

  const ShareGroup({
    required this.id,
    required this.name,
    this.description = '',
    this.icon = 'group',
    this.color = '#6366f1',
    this.memberCount = 0,
    this.fileCount = 0,
    this.role = 'MEMBER',
  });

  bool get isOwner => role == 'OWNER';

  factory ShareGroup.fromJson(Map<String, dynamic> json) {
    return ShareGroup(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      icon: (json['icon'] ?? 'group').toString(),
      color: (json['color'] ?? '#6366f1').toString(),
      memberCount: json['member_count'] ?? 0,
      fileCount: json['file_count'] ?? 0,
      role: (json['role'] ?? 'MEMBER').toString(),
    );
  }
}

/// A member within a group.
class GroupMember {
  final String userId;
  final String name;
  final String email;
  final String? addedAt;

  /// 'OWNER' or 'MEMBER'.
  final String role;

  /// Member's X25519 public key (used to wrap file keys when sharing
  /// end-to-end encrypted files with this group). Null when the member
  /// has not set up encryption keys yet.
  final String? encryptionPublicKey;

  const GroupMember({
    required this.userId,
    required this.name,
    required this.email,
    this.addedAt,
    this.role = 'MEMBER',
    this.encryptionPublicKey,
  });

  bool get isOwner => role == 'OWNER';

  bool get hasEncryptionKey =>
      encryptionPublicKey != null && encryptionPublicKey!.isNotEmpty;

  factory GroupMember.fromJson(Map<String, dynamic> json) {
    return GroupMember(
      userId: (json['user_id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      addedAt: json['joined_at']?.toString() ?? json['added_at']?.toString(),
      role: (json['role'] ?? 'MEMBER').toString(),
      encryptionPublicKey: json['encryption_public_key']?.toString(),
    );
  }
}

/// Full group detail with members.
class ShareGroupDetail {
  final String id;
  final String name;
  final String description;
  final String icon;
  final String color;
  final String ownerId;
  final String ownerName;

  /// The current user's role: 'OWNER' or 'MEMBER'.
  final String myRole;
  final List<GroupMember> members;

  const ShareGroupDetail({
    required this.id,
    required this.name,
    this.description = '',
    this.icon = 'group',
    this.color = '#6366f1',
    this.ownerId = '',
    this.ownerName = '',
    this.myRole = 'MEMBER',
    this.members = const [],
  });

  bool get iAmOwner => myRole == 'OWNER';

  factory ShareGroupDetail.fromJson(Map<String, dynamic> json) {
    final membersList = (json['members'] as List?)
            ?.map((e) => GroupMember.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
    return ShareGroupDetail(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      icon: (json['icon'] ?? 'group').toString(),
      color: (json['color'] ?? '#6366f1').toString(),
      ownerId: (json['owner_id'] ?? '').toString(),
      ownerName: (json['owner_name'] ?? '').toString(),
      myRole: (json['my_role'] ?? 'MEMBER').toString(),
      members: membersList,
    );
  }
}

// ============================================================
// GROUP INVITATION (PENDING / ACCEPTED / REJECTED)
// ============================================================

/// An invitation to join a group. Only the RECEIVER can respond,
/// and only while the status is still PENDING.
class GroupInvitation {
  final String invitationId;
  final String groupId;
  final String groupName;
  final String groupDescription;
  final String senderId;
  final String senderName;
  final String senderEmail;
  final String receiverId;
  final String status; // PENDING | ACCEPTED | REJECTED
  final String? createdAt;
  final String? respondedAt;

  const GroupInvitation({
    required this.invitationId,
    required this.groupId,
    required this.groupName,
    this.groupDescription = '',
    required this.senderId,
    this.senderName = '',
    this.senderEmail = '',
    this.receiverId = '',
    this.status = 'PENDING',
    this.createdAt,
    this.respondedAt,
  });

  bool get isPending => status == 'PENDING';
  bool get isAccepted => status == 'ACCEPTED';
  bool get isRejected => status == 'REJECTED';

  factory GroupInvitation.fromJson(Map<String, dynamic> json) {
    return GroupInvitation(
      invitationId: (json['invitation_id'] ?? '').toString(),
      groupId: (json['group_id'] ?? '').toString(),
      groupName: (json['group_name'] ?? '').toString(),
      groupDescription: (json['group_description'] ?? '').toString(),
      senderId: (json['sender_id'] ?? '').toString(),
      senderName: (json['sender_name'] ?? '').toString(),
      senderEmail: (json['sender_email'] ?? '').toString(),
      receiverId: (json['receiver_id'] ?? '').toString(),
      status: (json['status'] ?? 'PENDING').toString(),
      createdAt: json['created_at']?.toString(),
      respondedAt: json['responded_at']?.toString(),
    );
  }
}

// ============================================================
// GROUP FILE (file shared with a group)
// ============================================================

/// A file associated with a group via group_files.
/// Access is only granted when the reader is an accepted member.
class GroupFile {
  final String groupFileId;
  final String fileId;
  final String fileName;
  final String? fileType;
  final int? fileSize;
  final bool isEncrypted;
  final String role; // viewer | editor
  final bool allowDownload;
  final String sharedByUserId;
  final String sharedByName;
  final String? sharedAt;

  const GroupFile({
    required this.groupFileId,
    required this.fileId,
    required this.fileName,
    this.fileType,
    this.fileSize,
    this.isEncrypted = false,
    this.role = 'viewer',
    this.allowDownload = true,
    this.sharedByUserId = '',
    this.sharedByName = '',
    this.sharedAt,
  });

  factory GroupFile.fromJson(Map<String, dynamic> json) {
    final sharedBy = json['shared_by'];
    return GroupFile(
      groupFileId: (json['group_file_id'] ?? '').toString(),
      fileId: (json['file_id'] ?? '').toString(),
      fileName: (json['file_name'] ?? 'Unknown file').toString(),
      fileType: json['file_type']?.toString(),
      fileSize: json['file_size'] is int ? json['file_size'] as int : null,
      isEncrypted: json['is_encrypted'] ?? false,
      role: (json['role'] ?? 'viewer').toString(),
      allowDownload: json['allow_download'] ?? true,
      sharedByUserId: (sharedBy is Map ? sharedBy['user_id'] : '')?.toString() ?? '',
      sharedByName: (sharedBy is Map ? sharedBy['name'] : '')?.toString() ?? '',
      sharedAt: json['shared_at']?.toString(),
    );
  }
}
