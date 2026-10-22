import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

class DocumentModel {
  final String documentId;
  final String userId;
  final String fileName;
  final String fileType;
  final int fileSize;
  final String? fileUrl;
  final String? folderId;
  final DateTime uploadDate;
  final String? description;
  final bool? isPasswordProtected;

  /// End-to-end encryption (AES-256-GCM, client-side only).
  final bool isEncrypted;

  /// File key wrapped with the owner's master key (owner-only field).
  final String? wrappedKey;

  DocumentModel({
    required this.documentId,
    required this.userId,
    required this.fileName,
    required this.fileType,
    required this.fileSize,
    this.fileUrl,
    this.folderId,
    required this.uploadDate,
    this.description,
    this.isPasswordProtected,
    this.isEncrypted = false,
    this.wrappedKey,
  });

  factory DocumentModel.fromJson(Map<String, dynamic> json) {
    return DocumentModel(
      documentId: (json['document_id'] ?? json['documentId'] ?? json['id'] ?? '').toString(),
      userId: (json['user_id'] ?? json['userId'] ?? '').toString(),
      fileName: (json['file_name'] ?? json['fileName'] ?? 'Unknown').toString(),
      fileType: (json['file_type'] ?? json['fileType'] ?? '').toString(),
      fileSize: (json['file_size'] ?? json['fileSize'] ?? 0) is int
          ? (json['file_size'] ?? json['fileSize'] ?? 0)
          : int.tryParse((json['file_size'] ?? json['fileSize'] ?? '0').toString()) ?? 0,
      fileUrl: (json['file_url'] ?? json['fileUrl'])?.toString(),
      folderId: (json['folder_id'] ?? json['folderId'])?.toString(),
      uploadDate: json['upload_date'] != null
          ? DateTime.parse(json['upload_date'].toString())
          : json['uploadDate'] != null
              ? DateTime.parse(json['uploadDate'].toString())
              : DateTime.now(),
      description: json['description']?.toString(),
      isPasswordProtected: json['is_password_protected'] ?? json['isPasswordProtected'] ?? false,
      isEncrypted: json['is_encrypted'] ?? json['isEncrypted'] ?? false,
      wrappedKey: (json['wrapped_key'] ?? json['wrappedKey'])?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'document_id': documentId,
      'user_id': userId,
      'file_name': fileName,
      'file_type': fileType,
      'file_size': fileSize,
      'file_url': fileUrl,
      'folder_id': folderId,
      'upload_date': uploadDate.toIso8601String(),
      'description': description,
    };
  }

  String get formattedSize {
    if (fileSize < 1024) return '$fileSize B';
    if (fileSize < 1024 * 1024) return '${(fileSize / 1024).toStringAsFixed(1)} KB';
    if (fileSize < 1024 * 1024 * 1024) return '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} MB';
    return '${(fileSize / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  IconData get iconData {
    final ext = p.extension(fileName).toLowerCase();
    if (ext == '.pdf') return Icons.picture_as_pdf;
    if (['.jpg', '.jpeg', '.png', '.gif', '.svg', '.webp'].contains(ext)) return Icons.image;
    if (['.doc', '.docx', '.txt', '.rtf'].contains(ext)) return Icons.description;
    if (['.mp4', '.avi', '.mov'].contains(ext)) return Icons.video_file;
    if (['.mp3', '.wav', '.ogg'].contains(ext)) return Icons.audio_file;
    if (['.zip', '.rar', '.7z'].contains(ext)) return Icons.folder_zip;
    return Icons.insert_drive_file;
  }

  Color get iconColor {
    final ext = p.extension(fileName).toLowerCase();
    if (ext == '.pdf') return Colors.red;
    if (['.jpg', '.jpeg', '.png', '.gif', '.svg', '.webp'].contains(ext)) return Colors.green;
    if (['.doc', '.docx', '.txt', '.rtf'].contains(ext)) return Colors.blue;
    if (['.mp4', '.avi', '.mov'].contains(ext)) return Colors.orange;
    if (['.mp3', '.wav', '.ogg'].contains(ext)) return Colors.purple;
    if (['.zip', '.rar', '.7z'].contains(ext)) return Colors.amber;
    return Colors.grey;
  }
}
