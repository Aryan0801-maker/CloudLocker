import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../../shared/models/document_model.dart';

class DashboardStats {
  final int documentCount;
  final int folderCount;
  final int storageUsed; // in bytes
  final List<DocumentModel> allDocuments;

  DashboardStats({
    required this.documentCount,
    required this.folderCount,
    required this.storageUsed,
    required this.allDocuments,
  });
}

final dashboardStatsProvider = FutureProvider<DashboardStats>((ref) async {
  final api = ApiClient();

  try {
    final docRes = await api.get('/documents/');
    final docData = docRes.data;
    final rawDocs = (docData['documents'] as List? ?? []);
    final docs = rawDocs.map((e) => DocumentModel.fromJson(e as Map<String, dynamic>)).toList();

    int totalStorage = 0;
    for (var d in docs) {
      totalStorage += d.fileSize;
    }

    int folderCount = 0;
    try {
      final folderRes = await api.get('/folders/');
      final folderList = (folderRes.data as List? ?? []);
      folderCount = folderList.length;
    } catch (_) {}

    return DashboardStats(
      documentCount: docs.length,
      folderCount: folderCount,
      storageUsed: totalStorage,
      allDocuments: docs,
    );
  } catch (e, st) {
    print('Dashboard provider error: $e');
    print(st);
    rethrow;
  }
});
