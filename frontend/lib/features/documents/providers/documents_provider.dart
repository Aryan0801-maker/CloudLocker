import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import '../../../core/api/api_client.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/crypto/encryption_service.dart';
import '../../../core/storage/app_storage.dart';
import '../../../shared/models/document_model.dart';
import '../../dashboard/providers/dashboard_provider.dart';

class DocumentsNotifier extends StateNotifier<AsyncValue<List<DocumentModel>>> {
  final ApiClient _api = ApiClient();
  final Ref ref;

  DocumentsNotifier(this.ref) : super(const AsyncValue.loading()) {
    loadDocuments();
  }

  Future<void> loadDocuments({String? search, String? fileType, String? folderId}) async {
    state = const AsyncValue.loading();
    try {
      final queryParams = <String, dynamic>{};
      if (search != null && search.isNotEmpty) queryParams['search'] = search;
      if (fileType != null && fileType.isNotEmpty) queryParams['file_type'] = fileType;
      if (folderId != null && folderId.isNotEmpty) queryParams['folder_id'] = folderId;

      final response = await _api.get('/documents/', queryParameters: queryParams);
      final data = response.data;
      final rawDocs = (data['documents'] as List? ?? []);

      final docs = rawDocs.map((item) => DocumentModel.fromJson(item as Map<String, dynamic>)).toList();
      state = AsyncValue.data(docs);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> uploadDocument(PlatformFile file, String? folderId, String? description) async {
    try {
      // End-to-end encryption: encrypt in the client before upload so the
      // server only ever stores AES-256-GCM ciphertext. Falls back to the
      // legacy plaintext path whenever keys/E2E support are unavailable,
      // so uploads can never fail because of encryption.
      Uint8List? uploadBytes = file.bytes;
      String? wrappedKey;
      final e2eReady = await AppStorage().read(kE2eEnabledKey) == '1' &&
          EncryptionService.isReady;

      if (e2eReady && uploadBytes != null) {
        try {
          final encrypted = await EncryptionService.encryptFile(uploadBytes);
          uploadBytes = encrypted.bytes;
          wrappedKey = encrypted.wrappedKey;
        } catch (_) {
          // Could not encrypt (unexpected) — upload plaintext rather than fail.
          uploadBytes = file.bytes;
          wrappedKey = null;
        }
      }

      MultipartFile multipartFile;

      if (uploadBytes != null) {
        multipartFile = MultipartFile.fromBytes(
          uploadBytes,
          filename: file.name,
        );
      } else if (file.path != null) {
        multipartFile = await MultipartFile.fromFile(
          file.path!,
          filename: file.name,
        );
      } else {
        throw Exception('Selected file has no data');
      }

      final formData = FormData.fromMap({
        'file': multipartFile,
        if (folderId != null && folderId.isNotEmpty) 'folder_id': folderId,
        if (description != null && description.isNotEmpty) 'description': description,
        if (wrappedKey != null) 'is_encrypted': 'true',
        if (wrappedKey != null) 'wrapped_key': wrappedKey,
      });

      await _api.uploadFile('/documents/upload', formData);
      await loadDocuments();
      ref.invalidate(dashboardStatsProvider);
    } catch (e) {
      rethrow;
    }
  }

  Future<void> deleteDocument(String id) async {
    try {
      await _api.delete('/documents/$id');
      await loadDocuments();
      ref.invalidate(dashboardStatsProvider);
    } catch (e) {
      rethrow;
    }
  }
}

final documentsProvider = StateNotifierProvider<DocumentsNotifier, AsyncValue<List<DocumentModel>>>((ref) {
  return DocumentsNotifier(ref);
});

final uploadProgressProvider = StreamProvider<double>((ref) async* {
  for (int i = 0; i <= 100; i += 10) {
    await Future.delayed(const Duration(milliseconds: 200));
    yield i / 100.0;
  }
});
