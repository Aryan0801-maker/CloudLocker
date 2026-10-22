import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/api/api_client.dart';
import '../../../core/api/api_error.dart';
import '../../../core/utils/secure_file_actions.dart';
import '../../../shared/models/document_model.dart';

final documentDetailProvider = FutureProvider.family<DocumentModel, String>((ref, docId) async {
  final api = ApiClient();
  final response = await api.get('/documents/$docId');
  return DocumentModel.fromJson(response.data as Map<String, dynamic>);
});

/// Short-lived signed URL for plaintext documents (previous open method).
final signedUrlProvider = FutureProvider.family<String, String>((ref, docId) async {
  final api = ApiClient();
  final response = await api.get('/documents/$docId/url');
  return response.data['signed_url'] as String;
});

final sharingInfoProvider = FutureProvider.family<Map<String, dynamic>?, String>((ref, docId) async {
  try {
    final api = ApiClient();
    final response = await api.get('/files/$docId/sharing-info');
    return response.data as Map<String, dynamic>;
  } catch (e) {
    return null;
  }
});

class DocumentViewerScreen extends ConsumerWidget {
  final String documentId;

  const DocumentViewerScreen({super.key, required this.documentId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docDetailAsync = ref.watch(documentDetailProvider(documentId));
    final signedUrlAsync = ref.watch(signedUrlProvider(documentId));

    return Scaffold(
      appBar: AppBar(
        title: docDetailAsync.when(
          data: (doc) => Text(doc.fileName, style: const TextStyle(fontSize: 16)),
          loading: () => const Text('Loading...'),
          error: (_, __) => const Text('Document Viewer'),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.download),
            onPressed: () {
              // Encrypted files must be decrypted in the client first;
              // legacy files keep the existing signed-URL behavior.
              // All files download into the in-app library; encrypted
              // files are decrypted in-memory first.
              docDetailAsync.whenData((doc) {
                SecureFileActions.downloadOwner(context, doc);
              });
            },
          ),
        ],
      ),
      body: docDetailAsync.when(
        data: (doc) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Card(
                elevation: 8,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                color: AppColors.cardDark,
                margin: const EdgeInsets.all(24),
                child: Padding(
                  padding: const EdgeInsets.all(32.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: doc.iconColor.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(doc.iconData, size: 64, color: doc.iconColor),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        doc.fileName,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.backgroundDark,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              doc.formattedSize,
                              style: const TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w500),
                            ),
                          ),
                          if (doc.isEncrypted) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: AppColors.success.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.lock, size: 12, color: AppColors.success),
                                  SizedBox(width: 4),
                                  Text(
                                    'End-to-end encrypted',
                                    style: TextStyle(
                                      color: AppColors.success,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 24),
                      // Sharing Info
                      _buildSharingInfo(ref, documentId),
                      const SizedBox(height: 24),
                      if (doc.isEncrypted)
                        // End-to-end encrypted: bytes are fetched and decrypted
                        // in this device's memory — never a raw signed URL.
                        Column(
                          children: [
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: () => SecureFileActions.openEncryptedOwner(context, doc),
                                icon: const Icon(Icons.lock_open),
                                label: const Text('Open Document'),
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 16),
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () => SecureFileActions.downloadOwnerWatermarked(context, doc),
                                icon: const Icon(Icons.branding_watermark, size: 18),
                                label: const Text('Download (Decrypted)'),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 16),
                                  foregroundColor: AppColors.primary,
                                  side: const BorderSide(color: AppColors.primary),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ),
                          ],
                        )
                      else
                        // Plaintext documents open via a short-lived signed
                        // URL (previous method); downloads go to the library.
                        signedUrlAsync.when(
                          data: (signedUrl) => Column(
                            children: [
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  onPressed: () {
                                    if (signedUrl.isNotEmpty) {
                                      launchUrl(Uri.parse(signedUrl), mode: LaunchMode.externalApplication);
                                    }
                                  },
                                  icon: const Icon(Icons.open_in_new),
                                  label: const Text('Open Document'),
                                  style: ElevatedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(vertical: 16),
                                    backgroundColor: AppColors.primary,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: () => SecureFileActions.downloadOwnerWatermarked(context, doc),
                                  icon: const Icon(Icons.branding_watermark, size: 18),
                                  label: const Text('Download with Watermark (Traceable)'),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(vertical: 16),
                                    foregroundColor: AppColors.primary,
                                    side: const BorderSide(color: AppColors.primary),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          loading: () => const CircularProgressIndicator(),
                          error: (e, _) => Text(
                            'Could not prepare the document URL: ${apiErrorMessage(e)}',
                            style: const TextStyle(color: AppColors.error),
                            textAlign: TextAlign.center,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Error loading document details: ${apiErrorMessage(e)}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.error),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSharingInfo(WidgetRef ref, String docId) {
    final sharingAsync = ref.watch(sharingInfoProvider(docId));
    return sharingAsync.when(
      data: (info) {
        if (info == null) return const SizedBox.shrink();
        final sharedBy = info['shared_by'] as String? ?? '';
        final sharedWith = info['shared_with'] as List<dynamic>? ?? [];
        if (sharedBy.isEmpty && sharedWith.isEmpty) return const SizedBox.shrink();
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surfaceDark,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.textSecondary.withValues(alpha: 0.2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (sharedBy.isNotEmpty) ...[
                Row(
                  children: [
                    const Icon(Icons.person, size: 14, color: AppColors.primary),
                    const SizedBox(width: 6),
                    Text(
                      'Shared by: $sharedBy',
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
                if (sharedWith.isNotEmpty) const SizedBox(height: 8),
              ],
              if (sharedWith.isNotEmpty) ...[
                Row(
                  children: [
                    const Icon(Icons.people, size: 14, color: AppColors.secondary),
                    const SizedBox(width: 6),
                    Text(
                      'Shared with: ${sharedWith.length} ${sharedWith.length == 1 ? 'person' : 'people'}',
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: sharedWith.map<Widget>((user) {
                    final name = user['name'] as String? ?? user['email'] as String? ?? 'Unknown';
                    final role = user['role'] as String? ?? 'viewer';
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$name (${role == 'editor' ? 'Editor' : 'Viewer'})',
                        style: const TextStyle(fontSize: 11, color: AppColors.primary),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
    );
  }
}
