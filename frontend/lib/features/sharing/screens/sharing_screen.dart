import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/crypto/encryption_service.dart';
import '../../../core/api/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/platform_file_display.dart';
import '../../../shared/responsive.dart';
import '../../../shared/widgets/error_snackbar.dart';
import '../../../shared/models/file_permissions_model.dart';
import '../../downloads/providers/downloads_provider.dart';
import '../providers/sharing_provider.dart';
import 'role_management_sheet.dart';
import 'groups_screen.dart';

class SharingScreen extends ConsumerStatefulWidget {
  const SharingScreen({super.key});

  @override
  ConsumerState<SharingScreen> createState() => _SharingScreenState();
}

class _SharingScreenState extends ConsumerState<SharingScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    // Refresh share lists on open so items always carry current share ids
    // (and fresh expiry/permission state) even after a backend restart.
    Future.microtask(() {
      ref.read(sharedByMeProvider.notifier).load();
      ref.read(sharedWithMeProvider.notifier).load();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shared Files'),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.primary,
          tabs: const [
            Tab(text: 'Shared by Me'),
            Tab(text: 'Shared with Me'),
            Tab(text: 'Groups'),
          ],
        ),
      ),        body: TabBarView(
          controller: _tabController,
          children: [
            _buildSharedByMe(context, ref),
            _buildSharedWithMe(context, ref),
            const GroupsScreen(),
          ],
        ),
    );
  }

  // ============================================================
  // SHARED BY ME TAB
  // ============================================================
  Widget _buildSharedByMe(BuildContext context, WidgetRef ref) {
    final state = ref.watch(sharedByMeProvider);
    return state.when(
      data: (items) {
        if (items.isEmpty) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.share_outlined, size: 80, color: AppColors.textSecondary),
                SizedBox(height: 16),
                Text(
                  "You haven't shared any files.",
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                SizedBox(height: 8),
                Text(
                  'Share a document from the files tab.',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
              ],
            ),
          );
        }
        final isWide = Responsive.isDesktop(context) || Responsive.isTablet(context);
        return RefreshIndicator(
          onRefresh: () => ref.read(sharedByMeProvider.notifier).load(),
          child: isWide
              ? GridView.builder(
                  padding: const EdgeInsets.all(16),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: Responsive.isDesktop(context) ? 2 : 1,
                    childAspectRatio: 2.2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return _SharedByMeCard(item: item);
                  },
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return _SharedByMeCard(item: item);
                  },
                ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: ${apiErrorMessage(e)}')),
    );
  }

  // ============================================================
  // SHARED WITH ME TAB
  // ============================================================
  Widget _buildSharedWithMe(BuildContext context, WidgetRef ref) {
    final state = ref.watch(sharedWithMeProvider);
    return state.when(
      data: (items) {
        if (items.isEmpty) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.inbox_outlined, size: 80, color: AppColors.textSecondary),
                SizedBox(height: 16),
                Text(
                  'No files shared with you.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ],
            ),
          );
        }
        final isWide = Responsive.isDesktop(context) || Responsive.isTablet(context);
        return RefreshIndicator(
          onRefresh: () => ref.read(sharedWithMeProvider.notifier).load(),
          child: isWide
              ? GridView.builder(
                  padding: const EdgeInsets.all(16),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: Responsive.isDesktop(context) ? 2 : 1,
                    childAspectRatio: 2.5,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return _SharedWithMeCard(item: item, ref: ref);
                  },
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return _SharedWithMeCard(item: item, ref: ref);
                  },
                ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: ${apiErrorMessage(e)}')),
    );
  }
}

// ============================================================
// SHARED BY ME CARD
// ============================================================
class _SharedByMeCard extends ConsumerStatefulWidget {
  final SharedByMeModel item;

  _SharedByMeCard({required this.item});

  @override
  ConsumerState<_SharedByMeCard> createState() => _SharedByMeCardState();
}

class _SharedByMeCardState extends ConsumerState<_SharedByMeCard> {

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.description, color: AppColors.primary, size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.item.fileName,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Shared with ${widget.item.totalShared} ${widget.item.totalShared == 1 ? 'person' : 'people'}',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Viewer/Editor counts
            Row(
              children: [
                if (widget.item.viewerCount > 0) ...[
                  _CountBadge(
                    count: widget.item.viewerCount,
                    label: 'Viewer',
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 8),
                ],
                if (widget.item.editorCount > 0) ...[
                  _CountBadge(
                    count: widget.item.editorCount,
                    label: 'Editor',
                    color: AppColors.warning,
                  ),
                ],
                const Spacer(),
                if (widget.item.lastSharedAt != null)
                  Text(
                    'Last: ${_formatDate(widget.item.lastSharedAt!)}',
                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            // Shared users list with revoke
            if (widget.item.sharedUsers.isNotEmpty) ...[
              const Divider(height: 1),
              const SizedBox(height: 8),
              ...widget.item.sharedUsers.map((user) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 12,
                          backgroundColor: (user.isViewer ? AppColors.primary : AppColors.warning)
                              .withValues(alpha: 0.2),
                          child: Text(
                            (user.userName.isNotEmpty ? user.userName[0] : user.userEmail[0])
                                .toUpperCase(),
                            style: TextStyle(
                              fontSize: 11,
                              color: user.isViewer ? AppColors.primary : AppColors.warning,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user.userName.isNotEmpty ? user.userName : user.userEmail,
                                style: const TextStyle(fontSize: 12),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                user.userEmail,
                                style: const TextStyle(fontSize: 10, color: AppColors.textSecondary),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        _RoleBadge(role: user.role),
                        const SizedBox(width: 4),
                        // Unsend / Revoke button
                        SizedBox(
                          width: 28,
                          height: 28,
                          child: IconButton(
                            padding: EdgeInsets.zero,
                            icon: const Icon(Icons.undo, size: 16, color: AppColors.error),
                            tooltip: 'Unsend',
                            onPressed: () => _confirmRevoke(
                              context,
                              widget.item.fileId,
                              user.shareId,
                              user.userName.isNotEmpty ? user.userName : user.userEmail,
                              user.userId,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )),
            ],
            const SizedBox(height: 8),
            // Manage roles button
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  RoleManagementSheet.show(context, widget.item.fileId, documentName: widget.item.fileName);
                },
                icon: const Icon(Icons.admin_panel_settings, size: 16),
                label: const Text('Manage Access'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary, width: 1),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(String dateStr) {
    try {
      final dt = DateTime.parse(dateStr);
      return DateFormat('MMM dd, yyyy').format(dt);
    } catch (_) {
      return dateStr;
    }
  }

  void _confirmRevoke(BuildContext context, String fileId, String shareId, String userName, String userId) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.undo, color: AppColors.error, size: 22),
            SizedBox(width: 8),
            Text('Unsend Access?'),
          ],
        ),
        content: Text(
          'Revoke access for "$userName"? They will immediately lose access to this file.',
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
              try {
                await ref.read(sharedByMeProvider.notifier).revoke(fileId, shareId, userId: userId);
                if (context.mounted) {
                  showTimedSnackBar(context, 
                    SnackBar(
                      content: Text('Access revoked for $userName'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  showTimedSnackBar(context, 
                    SnackBar(content: Text('Failed to revoke: ${apiErrorMessage(e)}'), backgroundColor: AppColors.error),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Unsend'),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// SHARED WITH ME CARD
// ============================================================
class _SharedWithMeCard extends StatelessWidget {
  final SharedWithMeModel item;
  final WidgetRef ref;

  const _SharedWithMeCard({required this.item, required this.ref});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: item.isExpired ? AppColors.cardDark.withValues(alpha: 0.5) : null,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Icon(
          Icons.description,
          color: item.isExpired ? AppColors.textSecondary : AppColors.secondary,
          size: 36,
        ),
        title: Text(
          item.fileName,
          style: const TextStyle(fontWeight: FontWeight.w600),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              'Shared by: ${item.ownerName.isNotEmpty ? item.ownerName : item.ownerEmail}',
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                _RoleBadge(role: item.role),
                if (item.isPasswordProtected) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.lock, size: 9, color: AppColors.warning),
                        SizedBox(width: 3),
                        Text(
                          'Protected',
                          style: TextStyle(fontSize: 9, color: AppColors.warning, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
                if (item.expiryLabel != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: (item.isExpired ? AppColors.error : AppColors.warning)
                          .withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      item.expiryLabel!,
                      style: TextStyle(
                        fontSize: 9,
                        color: item.isExpired ? AppColors.error : AppColors.warning,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                if (!item.allowDownload) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.error.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'No Download',
                      style: TextStyle(fontSize: 9, color: AppColors.error, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                if (item.sharedAt != null)
                  Text(
                    _formatDate(item.sharedAt!),
                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                  ),
              ],
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Unshare / Leave button
            IconButton(
              icon: const Icon(Icons.undo, size: 18, color: AppColors.error),
              tooltip: 'Leave this shared file',
              onPressed: () => _confirmLeave(context),
            ),
            const SizedBox(width: 4),
            // Watermarked download
            if (!item.isExpired && item.allowDownload)
              IconButton(
                icon: const Icon(Icons.branding_watermark, size: 18, color: AppColors.primary),
                tooltip: 'Download with watermark (traceable)',
                onPressed: () => _downloadWithWatermark(context),
              ),
            const SizedBox(width: 4),
            ElevatedButton.icon(
              onPressed: item.isExpired ? null : () => _openFile(context),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('View'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.secondary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmLeave(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.undo, color: AppColors.error, size: 22),
            SizedBox(width: 8),
            Text('Leave Shared File?'),
          ],
        ),
        content: Text(
          'Are you sure you want to leave "${item.fileName}"? You will lose access to this file.',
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
              try {
                await ref.read(sharedWithMeProvider.notifier).leaveShare(item.fileId);
                if (context.mounted) {
                  showTimedSnackBar(context, 
                    const SnackBar(
                      content: Text('You have left this shared file'),
                      backgroundColor: AppColors.success,
                    ),
                  );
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
            child: const Text('Leave'),
          ),
        ],
      ),
    );
  }

  Future<void> _openFile(BuildContext ctx) async {
    // If file is password-protected, show password dialog first
    if (item.isPasswordProtected) {
      final accessToken = await _showPasswordDialog(ctx);
      if (accessToken == null || !ctx.mounted) return; // User cancelled or widget disposed
      await _openFileWithToken(ctx, accessToken);
    } else {
      if (!ctx.mounted) return;
      await _openFileWithToken(ctx, null);
    }
  }

  Future<String?> _showPasswordDialog(BuildContext context) async {
    final passwordController = TextEditingController();
    String? accessToken;
    bool isLoading = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surfaceDark,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.lock, color: AppColors.warning, size: 22),
              const SizedBox(width: 8),
              const Text('File Password Required'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '"${item.fileName}" is password-protected.',
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: passwordController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Enter file password',
                  prefixIcon: Icon(Icons.key),
                ),
                autofocus: true,
                onSubmitted: (_) async {
                  if (passwordController.text.isEmpty) return;
                  setDialogState(() => isLoading = true);
                  try {
                    accessToken = await ref.read(sharedWithMeProvider.notifier)
                        .verifyFilePassword(item.fileId, passwordController.text);
                    if (ctx.mounted) Navigator.pop(ctx);
                  } catch (e) {
                    setDialogState(() => isLoading = false);
                    if (ctx.mounted) {
                      showTimedSnackBar(ctx, 
                        SnackBar(
                          content: Text(e.toString().contains('403') ? 'Incorrect password' : apiErrorMessage(e)),
                          backgroundColor: AppColors.error,
                        ),
                      );
                    }
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: isLoading ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: isLoading
                  ? null
                  : () async {
                      if (passwordController.text.isEmpty) return;
                      setDialogState(() => isLoading = true);
                      try {
                        accessToken = await ref.read(sharedWithMeProvider.notifier)
                            .verifyFilePassword(item.fileId, passwordController.text);
                        if (ctx.mounted) Navigator.pop(ctx);
                      } catch (e) {
                        setDialogState(() => isLoading = false);
                        if (ctx.mounted) {
                          showTimedSnackBar(ctx, 
                            SnackBar(
                              content: Text(e.toString().contains('403') ? 'Incorrect file password' : 'Verification failed'),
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
              child: isLoading
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Verify'),
            ),
          ],
        ),
      ),
    );

    passwordController.dispose();
    return accessToken;
  }  Future<void> _downloadWithWatermark(BuildContext context) async {
    if (item.isPasswordProtected) {
      final accessToken = await _showPasswordDialog(context);
      if (accessToken == null || !context.mounted) return;
      await _downloadWithWatermarkToken(context, accessToken);
    } else {
      if (!context.mounted) return;
      await _downloadWithWatermarkToken(context, null);
    }
  }

  Future<void> _downloadWithWatermarkToken(BuildContext context, String? accessToken) async {
    final notifier = ref.read(sharedWithMeProvider.notifier);
    showTimedSnackBar(context, 
      SnackBar(
        content: Text(
          item.isEncrypted ? 'Decrypting file on your device...' : 'Generating watermarked download...',
        ),
        backgroundColor: AppColors.primary,
        duration: const Duration(seconds: 2),
      ),
    );
    try {
      final Uint8List bytes;
      if (item.isEncrypted) {
        // Server watermarking is impossible for E2E files (it would need
        // plaintext) — decrypt locally and save instead.
        bytes = await _decryptSharedBytes(notifier, accessToken, forDownload: true);
      } else {
        bytes = await notifier.fetchWatermarkedBytes(item.fileId, accessToken: accessToken);
      }
      // Saved inside the application's own Downloads library; plaintext
      // files reopen in the browser from there via a fresh signed URL.
      ref.read(downloadsProvider.notifier).add(
            bytes,
            item.fileName,
            sharedFileId: item.isEncrypted ? null : item.fileId,
            openableExternally: !item.isEncrypted,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        showTimedSnackBar(context, 
          SnackBar(
            content: Text(item.isEncrypted
                ? 'Decrypted file saved to Downloads'
                : 'Watermarked file saved to Downloads'),
            backgroundColor: AppColors.success,
            duration: const Duration(seconds: 4),
            action: SnackBarAction(
              label: 'View',
              textColor: Colors.white,
              onPressed: () => context.go('/downloads'),
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        showTimedSnackBar(context, 
          SnackBar(
            content: Text('Download failed: ${_detailMessage(e)}'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  /// Best-effort human-readable reason from a failed API call, via the
  /// central error translator (backend `detail` first, clear 401 text).
  String _detailMessage(Object e) => apiErrorMessage(e);

  /// Fetch ciphertext for an encrypted shared file and decrypt it with
  /// this user's keys + the per-share wrapped key.
  Future<Uint8List> _decryptSharedBytes(
    SharedWithMeNotifier notifier,
    String? accessToken, {
    bool forDownload = false,
  }) async {
    if (!EncryptionService.isReady) {
      throw Exception('Encryption keys not ready — sign out and sign in again');
    }
    final recipientKey = item.recipientKey;
    if (recipientKey == null || recipientKey.isEmpty) {
      throw Exception('Missing your file key for this share — ask the owner to re-share');
    }
    final ciphertext = await notifier.fetchRawBytes(
      item.fileId,
      accessToken: accessToken,
      forDownload: forDownload,
    );
    return EncryptionService.decryptSharedFile(
      ciphertext: ciphertext,
      recipientKeyJson: recipientKey,
      fileId: item.fileId,
    );
  }

  Future<void> _openFileWithToken(BuildContext context, String? accessToken) async {
    final notifier = ref.read(sharedWithMeProvider.notifier);

    // End-to-end encrypted files: a browser can only see ciphertext, so
    // they decrypt and render inside the app. Everything else opens in
    // the browser via a short-lived signed URL — the same way the owner's
    // own files open.
    if (item.isEncrypted) {
      showTimedSnackBar(context, 
        const SnackBar(
          content: Text('Decrypting document...'),
          backgroundColor: AppColors.primary,
          duration: Duration(seconds: 2),
        ),
      );
      try {
        final bytes = await _decryptSharedBytes(notifier, accessToken);
        if (context.mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          await viewBytes(context, bytes, item.fileName);
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).hideCurrentSnackBar();
          final msg = (e is DioException && e.response?.statusCode == 401)
              ? 'Session expired — please sign in again.'
              : 'Cannot open file: ${_detailMessage(e)}';
          showTimedSnackBar(context, 
            SnackBar(content: Text(msg), backgroundColor: AppColors.error),
          );
        }
      }
      return;
    }

    showTimedSnackBar(context, 
      const SnackBar(
        content: Text('Opening in browser...'),
        backgroundColor: AppColors.primary,
        duration: Duration(seconds: 2),
      ),
    );
    try {
      final url = await notifier.getViewUrl(item.fileId, accessToken: accessToken);
      if (url == null || url.isEmpty) {
        throw Exception('No link available for this file');
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        final msg = (e is DioException && e.response?.statusCode == 401)
            ? 'Session expired — please sign in again.'
            : 'Cannot open file: ${_detailMessage(e)}';
        showTimedSnackBar(context, 
          SnackBar(content: Text(msg), backgroundColor: AppColors.error),
        );
      }
    }
  }

  String _formatDate(String dateStr) {
    try {
      final dt = DateTime.parse(dateStr);
      return DateFormat('MMM dd, yyyy').format(dt);
    } catch (_) {
      return dateStr;
    }
  }
}

// ============================================================
// SHARED WIDGETS
// ============================================================

class _RoleBadge extends StatelessWidget {
  final String role;
  const _RoleBadge({required this.role});

  @override
  Widget build(BuildContext context) {
    final color = role == 'editor' ? AppColors.warning : AppColors.primary;
    final label = role == 'editor' ? 'Editor' : 'Viewer';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  final int count;
  final String label;
  final Color color;

  const _CountBadge({required this.count, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$count ${count == 1 ? label : '${label}s'}',
        style: TextStyle(
          fontSize: 11,
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
