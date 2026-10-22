import 'package:flutter/material.dart';
import '../../../core/api/api_error.dart';
import '../../../shared/widgets/error_snackbar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/document_opener.dart';
import '../../../core/utils/secure_file_actions.dart';
import '../../../shared/models/document_model.dart';
import '../../sharing/screens/share_document_sheet.dart';
import '../providers/documents_provider.dart';
import '../../dashboard/providers/dashboard_provider.dart';

class DocumentOptionsSheet extends ConsumerStatefulWidget {
  final DocumentModel document;

  const DocumentOptionsSheet({super.key, required this.document});

  static void show(BuildContext context, DocumentModel document) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => DocumentOptionsSheet(document: document),
    );
  }

  @override
  ConsumerState<DocumentOptionsSheet> createState() => _DocumentOptionsSheetState();
}

class _DocumentOptionsSheetState extends ConsumerState<DocumentOptionsSheet> {
  bool _isShared = false;
  int _sharedCount = 0;

  @override
  void initState() {
    super.initState();
    _checkIfShared();
  }

  Future<void> _checkIfShared() async {
    try {
      final api = ApiClient();
      final res = await api.get('/files/${widget.document.documentId}/shares');
      final shares = (res.data['shared_users'] as List?) ?? [];
      if (mounted) {
        setState(() {
          _isShared = shares.isNotEmpty;
          _sharedCount = shares.length;
        });
      }
    } catch (_) {
      // If error, assume not shared
    }
  }

  @override
  Widget build(BuildContext context) {
    final isProtected = widget.document.isPasswordProtected ?? false;

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            margin: const EdgeInsets.symmetric(vertical: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // File name header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Icon(widget.document.iconData, color: widget.document.iconColor, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.document.fileName,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 15),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const Divider(color: AppColors.surfaceDark, height: 16),
          ListTile(
            leading: const Icon(Icons.open_in_new, color: AppColors.primary),
            title: const Text('Open', style: TextStyle(color: Colors.white)),
            onTap: () {
              Navigator.pop(context);
              DocumentOpener.open(context, widget.document);
            },
          ),
          ListTile(
            leading: const Icon(Icons.download, color: AppColors.primary),
            title: const Text('Download', style: TextStyle(color: Colors.white)),
            subtitle: Text(
              widget.document.isEncrypted ? 'Decrypted on your device (end-to-end encrypted)' : 'Save a copy to this device',
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            onTap: () {
              Navigator.pop(context);
              SecureFileActions.downloadOwner(context, widget.document);
            },
          ),
          ListTile(
            leading: const Icon(Icons.share, color: AppColors.primary),
            title: const Text('Share', style: TextStyle(color: Colors.white)),
            subtitle: _isShared
                ? Text(
                    'Currently shared with $_sharedCount ${_sharedCount == 1 ? 'user' : 'users'}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  )
                : null,
            onTap: () {
              Navigator.pop(context);
              _showShareDialog(context);
            },
          ),
          // Only show Revoke All Access if file is shared with others
          if (_isShared)
            ListTile(
              leading: const Icon(Icons.undo, color: AppColors.error),
              title: const Text('Revoke All Access', style: TextStyle(color: AppColors.error)),
              subtitle: const Text(
                'Remove all users from this file',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              onTap: () {
                Navigator.pop(context);
                _confirmRevokeAll(context);
              },
            ),
          ListTile(
            leading: Icon(isProtected ? Icons.lock_reset : Icons.lock_outline, color: AppColors.primary),
            title: Text(
              isProtected ? 'Change Password' : 'Set Password',
              style: const TextStyle(color: Colors.white),
            ),
            onTap: () {
              Navigator.pop(context);
              _showPasswordDialog(context, ref);
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete, color: AppColors.error),
            title: const Text('Delete', style: TextStyle(color: AppColors.error)),
            onTap: () {
              Navigator.pop(context);
              _confirmDelete(context, ref);
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  void _showShareDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => ShareDocumentSheet(
        documentId: widget.document.documentId,
        documentName: widget.document.fileName,
      ),
    );
  }

  void _showPasswordDialog(BuildContext context, WidgetRef ref) {
    String oldPassword = '';
    String newPassword = '';
    final isProtected = widget.document.isPasswordProtected ?? false;
    final title = isProtected ? 'Change Password' : 'Set Password';
    final action = isProtected ? 'Change' : 'Set';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(title, style: const TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isProtected) ...[
              TextField(
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Old Password'),
                onChanged: (val) => oldPassword = val,
              ),
              const SizedBox(height: 16),
            ],
            TextField(
              obscureText: true,
              decoration: const InputDecoration(labelText: 'New Password'),
              onChanged: (val) => newPassword = val,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (newPassword.isEmpty) return;
              if (isProtected && oldPassword.isEmpty) return;
              final api = ApiClient();
              try {
                await api.post('/documents/${widget.document.documentId}/password', data: {
                  'new_password': newPassword,
                  if (isProtected) 'old_password': oldPassword,
                });
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                  showTimedSnackBar(ctx, 
                    SnackBar(
                      content: Text('Password $action successful'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                }
                if (ctx.mounted) {
                  ref.invalidate(documentsProvider);
                  ref.invalidate(dashboardStatsProvider);
                }
              } catch (e) {
                if (ctx.mounted) {
                  showTimedSnackBar(ctx, 
                    SnackBar(
                      content: Text('Failed to $action password: ${apiErrorMessage(e)}'),
                      backgroundColor: AppColors.error,
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: Text(action),
          ),
        ],
      ),
    );
  }

  void _confirmRevokeAll(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.undo, color: AppColors.error, size: 22),
            SizedBox(width: 8),
            Text('Revoke All Access?'),
          ],
        ),
        content: Text(
          'This will remove all shared users from "${widget.document.fileName}". They will immediately lose access. Are you sure?',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final api = ApiClient();
              try {
                final sharesRes = await api.get('/files/${widget.document.documentId}/shares');
                final shares = (sharesRes.data['shared_users'] as List?) ?? [];
                int revoked = 0;
                for (final share in shares) {
                  try {
                    await api.delete('/files/${widget.document.documentId}/shares/${share['share_id']}');
                    revoked++;
                  } catch (_) {}
                }
                if (context.mounted) {
                  showTimedSnackBar(context, 
                    SnackBar(
                      content: Text('$revoked user${revoked == 1 ? '' : 's'} revoked'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                  ref.invalidate(documentsProvider);
                }
              } catch (e) {
                if (context.mounted) {
                  showTimedSnackBar(context, 
                    SnackBar(content: Text('Failed: ${apiErrorMessage(e)}'), backgroundColor: AppColors.error),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Revoke All'),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.delete_outline, color: AppColors.error, size: 22),
            SizedBox(width: 8),
            Text('Delete File?'),
          ],
        ),
        content: Text(
          'Are you sure you want to delete "${widget.document.fileName}"? This cannot be undone.',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final api = ApiClient();
              try {
                await api.delete('/documents/${widget.document.documentId}');
                if (context.mounted) {
                  ref.invalidate(documentsProvider);
                  ref.invalidate(dashboardStatsProvider);
                  showTimedSnackBar(context, 
                    const SnackBar(content: Text('File deleted'), backgroundColor: AppColors.success),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  showTimedSnackBar(context, 
                    SnackBar(content: Text('Failed to delete: ${apiErrorMessage(e)}'), backgroundColor: AppColors.error),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
