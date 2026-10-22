import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../../shared/models/role_model.dart';

class DocumentRolesNotifier extends StateNotifier<AsyncValue<List<DocumentRoleModel>>> {
  final ApiClient _api = ApiClient();
  final String documentId;

  DocumentRolesNotifier(this.documentId) : super(const AsyncValue.loading()) {
    load();
  }

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final response = await _api.get('/roles/document/$documentId');
      final data = response.data as Map<String, dynamic>;
      final rolesList = (data['roles'] as List? ?? []);
      final roles = rolesList
          .map((e) => DocumentRoleModel.fromJson(e as Map<String, dynamic>))
          .toList();
      state = AsyncValue.data(roles);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> assignRole(String email, DocumentRole role) async {
    try {
      await _api.post('/roles/assign', data: {
        'document_id': documentId,
        'user_email': email,
        'role_name': role.name,
      });
      await load();
    } catch (e) {
      rethrow;
    }
  }

  Future<void> removeRole(String userId) async {
    try {
      await _api.delete('/roles/document/$documentId/user/$userId');
      await load();
    } catch (e) {
      rethrow;
    }
  }
}

/// Provider factory: creates a roles notifier for a specific document
final documentRolesProvider = StateNotifierProvider.family<
    DocumentRolesNotifier, AsyncValue<List<DocumentRoleModel>>, String>((ref, documentId) {
  return DocumentRolesNotifier(documentId);
});
