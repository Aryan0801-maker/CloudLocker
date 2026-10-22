class FolderModel {
  final String folderId;
  final String name;
  final String userId;
  final int documentCount;
  final DateTime createdAt;

  FolderModel({
    required this.folderId,
    required this.name,
    required this.userId,
    this.documentCount = 0,
    required this.createdAt,
  });

  factory FolderModel.fromJson(Map<String, dynamic> json) {
    return FolderModel(
      folderId: (json['folder_id'] ?? json['folderId'] ?? json['id'] ?? '').toString(),
      name: (json['folder_name'] ?? json['name'] ?? 'Unnamed Folder').toString(),
      userId: (json['user_id'] ?? json['userId'] ?? '').toString(),
      documentCount: (json['document_count'] ?? json['documentCount'] ?? 0) is int
          ? (json['document_count'] ?? json['documentCount'] ?? 0)
          : int.tryParse((json['document_count'] ?? json['documentCount'] ?? '0').toString()) ?? 0,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'].toString())
          : json['createdAt'] != null
              ? DateTime.parse(json['createdAt'].toString())
              : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'folder_id': folderId,
      'folder_name': name,
      'user_id': userId,
      'document_count': documentCount,
      'created_at': createdAt.toIso8601String(),
    };
  }
}
