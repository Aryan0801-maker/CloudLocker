import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/api/api_client.dart';
import '../../../shared/models/log_model.dart';
import '../../../core/theme/app_colors.dart';

final activityLogsProvider = FutureProvider<List<ActivityLogModel>>((ref) async {
  final api = ApiClient();
  try {
    final response = await api.get('/logs/');
    final rawLogs = (response.data as List? ?? []);
    return rawLogs
        .map((e) => ActivityLogModel.fromJson(e as Map<String, dynamic>))
        .toList();
  } catch (e) {
    return [];
  }
});

class ActivityLogsScreen extends ConsumerWidget {
  const ActivityLogsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logsAsync = ref.watch(activityLogsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Activity Logs'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(activityLogsProvider),
          ),
        ],
      ),
      body: logsAsync.when(
        data: (logs) {
          if (logs.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.history, size: 80, color: AppColors.textSecondary),
                  SizedBox(height: 16),
                  Text('No activity logs yet', style: TextStyle(color: AppColors.textSecondary)),
                ],
              ),
            );
          }
          return ListView.builder(
            itemCount: logs.length,
            itemBuilder: (context, index) {
              final log = logs[index];
              final dateStr = DateFormat('dd MMM yyyy, HH:mm').format(log.timestamp);
              return ListTile(
                leading: _getIconForAction(log.action),
                title: Text(_formatAction(log.action)),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (log.details != null && log.details!.isNotEmpty)
                      Text(log.details!, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    const SizedBox(height: 4),
                    Text(dateStr, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                  ],
                ),
                isThreeLine: log.details != null && log.details!.isNotEmpty,
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 48, color: AppColors.error),
              const SizedBox(height: 16),
              Text('Error loading logs: $e'),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => ref.invalidate(activityLogsProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _getIconForAction(String action) {
    final lower = action.toLowerCase();
    if (lower.contains('upload')) {
      return const Icon(Icons.upload_file, color: AppColors.success);
    } else if (lower.contains('delete')) {
      return const Icon(Icons.delete_outline, color: AppColors.error);
    } else if (lower.contains('share') || lower.contains('role')) {
      return const Icon(Icons.share, color: AppColors.primary);
    } else if (lower.contains('access')) {
      return const Icon(Icons.visibility, color: AppColors.secondary);
    }
    return const Icon(Icons.history, color: AppColors.primary);
  }

  String _formatAction(String action) {
    // Convert action codes like "UPLOAD", "DELETE" into human-readable text
    switch (action.toUpperCase()) {
      case 'UPLOAD':
        return 'Document Uploaded';
      case 'DELETE':
        return 'Document Deleted';
      case 'SHARE':
        return 'Document Shared';
      case 'ACCESS':
        return 'Document Accessed';
      case 'ACCESS_SHARED':
        return 'Shared Document Accessed';
      case 'PUBLIC_ACCESS':
        return 'Public Link Accessed';
      case 'ROLE_ASSIGNED':
        return 'Role Assigned';
      case 'ROLE_REMOVED':
        return 'Role Removed';
      default:
        return action;
    }
  }
}
