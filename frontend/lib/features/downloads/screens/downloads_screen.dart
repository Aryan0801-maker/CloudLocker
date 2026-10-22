import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/platform_file_display.dart';
import '../../sharing/providers/sharing_provider.dart';
import '../providers/downloads_provider.dart';

/// In-app Downloads library. Files downloaded from shared items are kept
/// here and open with the built-in viewer — never an external browser.
class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloads = ref.watch(downloadsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Downloads'),
        actions: [
          if (downloads.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              tooltip: 'Clear all downloads',
              onPressed: () => _confirmClear(context, ref),
            ),
        ],
      ),
      body: downloads.isEmpty
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.download_outlined, size: 80, color: AppColors.textSecondary),
                  SizedBox(height: 16),
                  Text(
                    'No downloads yet.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Downloaded files stay here, inside the app.',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            )
          : Column(
              children: [
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: downloads.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, color: AppColors.surfaceDark),
                    itemBuilder: (context, index) {
                      final d = downloads[index];
                      return ListTile(
                        leading: Icon(_iconFor(d.fileName),
                            color: AppColors.primary),
                        title: Text(
                          d.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14),
                        ),
                        subtitle: Text(
                          '${_formatSize(d.sizeBytes)} • '
                          '${DateFormat('dd MMM, HH:mm').format(d.downloadedAt)}',
                          style: const TextStyle(
                              fontSize: 11, color: AppColors.textSecondary),
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline,
                              color: AppColors.error, size: 20),
                          tooltip: 'Remove from Downloads',
                          onPressed: () => ref
                              .read(downloadsProvider.notifier)
                              .remove(d.id),
                        ),
                        onTap: () => _open(context, ref, d),
                      );
                    },
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'Downloads live inside the application — open them here any time.',
                    style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
    );
  }

  /// Open a downloaded file. Plaintext files reopen in the browser with a
  /// fresh signed URL — the same way other files in the app open — while
  /// end-to-end encrypted files (or any failed link lookup) fall back to
  /// the in-app preview of the bytes held locally.
  Future<void> _open(BuildContext context, WidgetRef ref, InAppDownload d) async {
    if (d.openableExternally) {
      try {
        String? url;
        if (d.sharedFileId != null) {
          url = await ref
              .read(sharedWithMeProvider.notifier)
              .getViewUrl(d.sharedFileId!);
        } else if (d.ownerDocumentId != null) {
          final response =
              await ApiClient().get('/documents/${d.ownerDocumentId}/url');
          url = response.data['signed_url'] as String?;
        }
        if (url != null && url.isNotEmpty && context.mounted) {
          await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
          return;
        }
      } catch (_) {
        // Link unavailable (expired session, revoked access, password
        // gate) — fall through to the guaranteed in-app preview.
      }
    }
    if (context.mounted) {
      await viewBytes(context, d.bytes, d.fileName);
    }
  }

  void _confirmClear(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.delete_sweep, color: AppColors.error, size: 22),
            SizedBox(width: 8),
            Text('Clear All Downloads?'),
          ],
        ),
        content: const Text(
          'This removes every file from your in-app Downloads.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              ref.read(downloadsProvider.notifier).clear();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
  }

  static IconData _iconFor(String fileName) {
    final i = fileName.lastIndexOf('.');
    final ext = i == -1 ? '' : fileName.substring(i + 1).toLowerCase();
    if (ext == 'pdf') return Icons.picture_as_pdf_outlined;
    if (const {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'}.contains(ext)) {
      return Icons.image_outlined;
    }
    if (const {'txt', 'log', 'csv', 'json', 'md', 'xml'}.contains(ext)) {
      return Icons.text_snippet_outlined;
    }
    return Icons.insert_drive_file_outlined;
  }

  static String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).ceil()} KB';
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(mb >= 10 ? 0 : 1)} MB';
  }
}
