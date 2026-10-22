import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../../shared/models/folder_model.dart';
import '../../../shared/models/document_model.dart';
import '../../dashboard/providers/dashboard_provider.dart';

class FoldersNotifier extends StateNotifier<AsyncValue<List<FolderModel>>> {
  final ApiClient _api = ApiClient();

  FoldersNotifier() : super(const AsyncValue.loading()) {
    loadFolders();
  }

  Future<void> loadFolders() async {
    state = const AsyncValue.loading();
    try {
      final response = await _api.get('/folders/');
      final rawFolders = (response.data as List? ?? []);
      final folders = rawFolders.map((e) => FolderModel.fromJson(e as Map<String, dynamic>)).toList();
      state = AsyncValue.data(folders);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> createFolder(String name, WidgetRef ref) async {
    try {
      await _api.post('/folders/', data: {
        'folder_name': name,
      });
      await loadFolders();
      ref.invalidate(dashboardStatsProvider);
    } catch (e) {
      rethrow;
    }
  }

  Future<void> renameFolder(String id, String newName, WidgetRef ref) async {
    try {
      await _api.put('/folders/$id', data: {
        'folder_name': newName,
      });
      await loadFolders();
      ref.invalidate(dashboardStatsProvider);
    } catch (e) {
      rethrow;
    }
  }

  Future<void> deleteFolder(String id, WidgetRef ref) async {
    try {
      await _api.delete('/folders/$id');
      await loadFolders();
      ref.invalidate(dashboardStatsProvider);
    } catch (e) {
      rethrow;
    }
  }
}

final foldersProvider = StateNotifierProvider<FoldersNotifier, AsyncValue<List<FolderModel>>>((ref) {
  return FoldersNotifier();
});

final folderDetailDocumentsProvider = FutureProvider.family<List<DocumentModel>, String>((ref, folderId) async {
  final api = ApiClient();
  final response = await api.get('/folders/$folderId/documents');
  final rawDocs = (response.data as List? ?? []);
  return rawDocs.map((e) => DocumentModel.fromJson(e as Map<String, dynamic>)).toList();
});
