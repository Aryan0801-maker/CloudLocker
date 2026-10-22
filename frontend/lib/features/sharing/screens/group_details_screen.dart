import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/api_error.dart';
import '../../../core/crypto/encryption_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/models/document_model.dart';
import '../../../shared/models/group_model.dart';
import '../../../shared/widgets/error_snackbar.dart';
import '../../auth/providers/auth_provider.dart';
import '../../documents/providers/documents_provider.dart';
import '../providers/groups_provider.dart';
import '../widgets/member_list.dart';

/// GroupDetailsScreen (spec §9)
///
/// Shows one group: members (with roles), files shared with the group,
/// and action buttons. ANY accepted member can invite others or remove
/// another member; non-owners additionally get a "Leave Group" button.
/// The backend independently enforces all of these rules.
class GroupDetailsScreen extends ConsumerStatefulWidget {
  final String groupId;
  final String? initialName;

  const GroupDetailsScreen({
    super.key,
    required this.groupId,
    this.initialName,
  });

  @override
  ConsumerState<GroupDetailsScreen> createState() =>
      _GroupDetailsScreenState();
}

class _GroupDetailsScreenState extends ConsumerState<GroupDetailsScreen> {
  bool _sharing = false;

  Future<void> _reload() async {
    await Future.wait([
      ref.read(groupDetailProvider(widget.groupId).notifier).load(),
      ref.read(groupFilesProvider(widget.groupId).notifier).load(),
    ]);
  }

  // ============================================================
  // ADD MEMBER (owner only) -> creates a PENDING invitation
  // ============================================================
  void _showAddMemberSheet() {
    final emailController = TextEditingController();
    bool isAdding = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
            left: 24,
            right: 24,
            top: 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Invite a member',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              const Text(
                'They will receive an invitation and must Accept\nbefore they can see the group files.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: emailController,
                decoration: const InputDecoration(
                  labelText: 'Email address',
                  hintText: 'user@example.com',
                  prefixIcon: Icon(Icons.person_add_outlined),
                ),
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: isAdding
                      ? null
                      : () async {
                          final email = emailController.text.trim();
                          if (email.isEmpty) return;
                          setSheetState(() => isAdding = true);
                          try {
                            await ref
                                .read(groupDetailProvider(widget.groupId)
                                    .notifier)
                                .inviteMember(email);
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              showTimedSnackBar(
                                context,
                                SnackBar(
                                  content: Text('Invitation sent to $email'),
                                  backgroundColor: AppColors.success,
                                ),
                              );
                            }
                          } catch (e) {
                            setSheetState(() => isAdding = false);
                            if (ctx.mounted) {
                              showTimedSnackBar(
                                ctx,
                                SnackBar(
                                  content: Text(apiErrorMessage(e)),
                                  backgroundColor: AppColors.error,
                                ),
                              );
                            }
                          }
                        },
                  icon: isAdding
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.person_add_alt, size: 18),
                  label: Text(isAdding ? 'Sending...' : 'Send Invitation'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // SHARE FILE WITH GROUP (any member shares THEIR file)
  // ============================================================
  void _showShareFileSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        minChildSize: 0.35,
        builder: (ctx, scrollController) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Share a file with this group',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (_sharing)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Consumer(
                builder: (ctx, ref, _) {
                  final docsAsync = ref.watch(documentsProvider);
                  return docsAsync.when(
                    data: (docs) {
                      if (docs.isEmpty) {
                        return const Center(
                          child: Text(
                            'No files to share yet.\nUpload a file first.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        );
                      }
                      return ListView.builder(
                        controller: scrollController,
                        itemCount: docs.length,
                        itemBuilder: (context, index) {
                          final doc = docs[index];
                          return ListTile(
                            leading: Icon(
                              _iconForType(doc.fileType),
                              color: AppColors.primary,
                            ),
                            title: Text(
                              doc.fileName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: doc.isEncrypted
                                ? const Text(
                                    'Encrypted',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary,
                                    ),
                                  )
                                : null,
                            trailing: _sharing
                                ? null
                                : const Icon(Icons.chevron_right),
                            onTap: _sharing ? null : () => _shareFile(doc),
                          );
                        },
                      );
                    },
                    loading: () => const Center(
                        child: CircularProgressIndicator()),
                    error: (e, _) => Center(
                      child: Text('Error: ${apiErrorMessage(e)}'),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _shareFile(DocumentModel doc) async {
    setState(() => _sharing = true);

    String? error;
    Map<String, String>? recipientKeys;

    // End-to-end encryption: wrap the file key for every member that has
    // encryption keys (same behaviour as the normal share sheet).
    if (doc.isEncrypted) {
      final detail = ref.read(groupDetailProvider(widget.groupId)).valueOrNull;
      final wrapped = doc.wrappedKey;
      if (wrapped == null || wrapped.isEmpty) {
        error = 'Missing file key — sign out and sign in again, then retry.';
      } else if (!EncryptionService.isReady) {
        error = 'Encryption keys not ready — sign out and sign in again.';
      } else if (detail == null) {
        error = 'Group details not loaded yet — pull to refresh and retry.';
      } else {
        final keys = <String, String>{};
        try {
          for (final member in detail.members) {
            if (!member.hasEncryptionKey) continue;
            keys[member.email] = await EncryptionService.wrapKeyForRecipient(
              ownerWrappedKeyB64: wrapped,
              fileId: doc.documentId,
              recipientPublicKeyB64: member.encryptionPublicKey!,
            );
          }
        } catch (_) {
          error = 'Encryption keys not ready — sign out and sign in again.';
        }
        if (error == null && keys.isEmpty) {
          error =
              'No group member has encryption keys yet. Ask them to sign in to this app once, then share again.';
        }
        recipientKeys = keys;
      }
    }

    if (error != null) {
      if (mounted) {
        showTimedSnackBar(
          context,
          SnackBar(content: Text(error), backgroundColor: AppColors.error),
        );
        setState(() => _sharing = false);
      }
      return;
    }

    try {
      await ref.read(groupFilesProvider(widget.groupId).notifier).shareFile(
            fileId: doc.documentId,
            recipientKeys: recipientKeys,
          );
      if (mounted) {
        Navigator.pop(context); // close the picker sheet
        showTimedSnackBar(
          context,
          SnackBar(
            content: Text("'${doc.fileName}' shared with the group"),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        showTimedSnackBar(
          context,
          SnackBar(
            content: Text(apiErrorMessage(e)),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  static IconData _iconForType(String type) {
    final t = type.toLowerCase();
    if (t.contains('pdf')) return Icons.picture_as_pdf;
    if (t.contains('image')) return Icons.image;
    if (t.contains('video')) return Icons.video_file;
    if (t.contains('audio')) return Icons.audio_file;
    if (t.contains('zip') || t.contains('compress')) return Icons.folder_zip;
    if (t.contains('text') || t.contains('sql') || t.contains('doc')) {
      return Icons.description;
    }
    return Icons.insert_drive_file;
  }

  // ============================================================
  // REMOVE MEMBER (owner only, with confirmation)
  // ============================================================
  void _confirmRemoveMember(GroupMember member) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardDark,
        title: const Text('Remove Member?'),
        content: Text(
          'Remove ${member.name.isNotEmpty ? member.name : member.email} from this group? '
          'They will lose access to files shared with the group.',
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
                await ref
                    .read(groupDetailProvider(widget.groupId).notifier)
                    .removeMember(member.userId);
                await ref
                    .read(groupFilesProvider(widget.groupId).notifier)
                    .load();
              } catch (e) {
                if (mounted) {
                  showTimedSnackBar(
                    context,
                    SnackBar(
                      content: Text(apiErrorMessage(e)),
                      backgroundColor: AppColors.error,
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
            ),
            child: const Text('Remove', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // LEAVE GROUP (any non-owner member, with confirmation)
  // ============================================================
  void _confirmLeaveGroup() {
    final detail = ref.read(groupDetailProvider(widget.groupId)).valueOrNull;
    final groupName = detail?.name ?? 'this group';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardDark,
        title: const Text('Leave Group?'),
        content: Text(
          'You will lose access to files shared with "$groupName". '
          'You will need a new invitation to rejoin.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final myUserId =
                  ref.read(authProvider).user?.userId ?? '';
              if (myUserId.isEmpty) return;
              try {
                // Leaving = removing yourself through the same endpoint
                await ref
                    .read(groupDetailProvider(widget.groupId).notifier)
                    .removeMember(myUserId);
                // The group must disappear from My Groups immediately
                ref.read(groupsProvider.notifier).load();
                if (mounted) {
                  showTimedSnackBar(
                    context,
                    const SnackBar(
                      content: Text('You left the group'),
                      backgroundColor: AppColors.success,
                    ),
                  );
                  context.go('/groups');
                }
              } catch (e) {
                if (mounted) {
                  showTimedSnackBar(
                    context,
                    SnackBar(
                      content: Text(apiErrorMessage(e)),
                      backgroundColor: AppColors.error,
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
            ),
            child: const Text('Leave', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(groupDetailProvider(widget.groupId));
    final filesAsync = ref.watch(groupFilesProvider(widget.groupId));
    final myUserId = ref.watch(authProvider).user?.userId ?? '';

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.initialName ?? 'Group'),
      ),
      body: detailAsync.when(
        data: (detail) {
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // ── Group header ──
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color:
                                AppColors.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.group,
                              color: AppColors.primary, size: 26),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                detail.name,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if (detail.ownerName.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Created by: ${detail.ownerName}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                              if (detail.description.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  detail.description,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ],
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color:
                                AppColors.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            detail.iAmOwner ? 'Owner' : 'Member',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // ── Members ──
                _SectionHeader(
                  title: 'Members',
                  subtitle: '${detail.members.length}',
                ),
                const SizedBox(height: 4),
                MemberList(
                  members: detail.members,
                  currentUserId: myUserId,
                  canRemove: true,
                  onRemove: _confirmRemoveMember,
                ),
                const SizedBox(height: 16),

                // ── Shared files ──
                const _SectionHeader(title: 'Shared Files'),
                const SizedBox(height: 4),
                filesAsync.when(
                  data: (files) {
                    if (files.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Center(
                          child: Text(
                            'No files shared with this group yet.',
                            style:
                                TextStyle(color: AppColors.textSecondary),
                          ),
                        ),
                      );
                    }
                    return Column(
                      children: files.map((gf) {
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            _iconForType(gf.fileType ?? ''),
                            color: AppColors.primary,
                          ),
                          title: Text(
                            gf.fileName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14),
                          ),
                          subtitle: Text(
                            [
                              if (gf.sharedByName.isNotEmpty)
                                'Shared by ${gf.sharedByName}',
                              if (gf.isEncrypted) 'Encrypted',
                            ].join('  ·  '),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          trailing: gf.isEncrypted
                              ? const Icon(Icons.lock_outline,
                                  size: 16, color: AppColors.textSecondary)
                              : null,
                        );
                      }).toList(),
                    );
                  },
                  loading: () => const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  error: (e, _) => Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        Text(
                          'Error: ${apiErrorMessage(e)}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.error),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => ref
                              .read(groupFilesProvider(widget.groupId).notifier)
                              .load(),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // ── Actions (any member may invite / share) ──
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _showAddMemberSheet,
                        icon: const Icon(Icons.person_add_alt, size: 18),
                        label: const Text('Add Member'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding:
                              const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _showShareFileSheet,
                        icon: const Icon(Icons.group_add, size: 18),
                        label: const Text('Share File'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          side: const BorderSide(color: AppColors.primary),
                          padding:
                              const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                  ],
                ),

                // ── Leave (owner cannot leave — delete the group instead) ──
                if (!detail.iAmOwner) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _confirmLeaveGroup,
                      icon: const Icon(Icons.logout, size: 18),
                      label: const Text('Leave Group'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.error,
                        side: const BorderSide(color: AppColors.error),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 32),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  apiErrorMessage(e),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.error),
                ),
                const SizedBox(height: 16),
                TextButton(
                  onPressed: () => ref
                      .read(groupDetailProvider(widget.groupId).notifier)
                      .load(),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;

  const _SectionHeader({required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13,
            color: AppColors.textSecondary,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(width: 6),
          Text(
            '($subtitle)',
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}
