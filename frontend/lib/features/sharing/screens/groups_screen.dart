import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:dio/dio.dart';
import '../../../core/api/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/responsive.dart';
import '../../../shared/models/group_model.dart';
import '../../../shared/widgets/error_snackbar.dart';
import '../providers/groups_provider.dart';
import '../widgets/group_card.dart';

/// "My Groups" tab — lists groups the user owns or joined,
/// with entry points to Create Group and Group Invitations.
class GroupsScreen extends ConsumerStatefulWidget {
  const GroupsScreen({super.key});

  @override
  ConsumerState<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends ConsumerState<GroupsScreen> {
  @override
  Widget build(BuildContext context) {
    final groupsAsync = ref.watch(groupsProvider);
    final invitationsAsync = ref.watch(groupInvitationsProvider);
    final pendingInvites = invitationsAsync.valueOrNull
            ?.where((i) => i.isPending)
            .length ??
        0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Groups'),
        actions: [
          // Group invitations (spec §3 / §10)
          IconButton(
            tooltip: 'Group invitations',
            icon: Badge(
              isLabelVisible: pendingInvites > 0,
              label: Text('$pendingInvites'),
              child: const Icon(Icons.mail_outline),
            ),
            onPressed: () => context.go('/groups/invitations'),
          ),
          IconButton(
            icon: const Icon(Icons.add_circle_outline),
            onPressed: () => _showCreateGroupDialog(context),
          ),
        ],
      ),
      body: groupsAsync.when(
        data: (groups) {
          if (groups.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.group_off, size: 80, color: AppColors.textSecondary.withValues(alpha: 0.5)),
                  const SizedBox(height: 16),
                  const Text('No groups yet', style: TextStyle(color: AppColors.textSecondary, fontSize: 16)),
                  const SizedBox(height: 8),
                  const Text(
                    'Create groups like Family, Friends, or Work\nto share files with multiple people at once.',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: () => _showCreateGroupDialog(context),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Create Group'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    ),
                  ),
                ],
              ),
            );
          }
          final isWide = Responsive.isDesktop(context) || Responsive.isTablet(context);
          return RefreshIndicator(
            onRefresh: () => ref.read(groupsProvider.notifier).load(),
            child: isWide
                ? GridView.builder(
                    padding: const EdgeInsets.all(16),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: Responsive.isDesktop(context) ? 3 : 2,
                      childAspectRatio: 2.0,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    itemCount: groups.length,
                    itemBuilder: (context, index) {
                      final group = groups[index];
                      return GroupCard(
                        group: group,
                        onTap: () => _openGroup(group),
                        onDelete: () => _confirmDeleteGroup(context, group),
                      );
                    },
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: groups.length,
                    itemBuilder: (context, index) {
                      final group = groups[index];
                      return GroupCard(
                        group: group,
                        onTap: () => _openGroup(group),
                        onDelete: () => _confirmDeleteGroup(context, group),
                      );
                    },
                  ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: ${apiErrorMessage(e)}')),
      ),
    );
  }

  void _openGroup(ShareGroup group) {
    context.go('/groups/${group.id}', extra: group.name);
  }

  void _showCreateGroupDialog(BuildContext context) {
    final nameController = TextEditingController();
    final descController = TextEditingController();
    bool isLoading = false;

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
            left: 24, right: 24, top: 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.group_add, color: AppColors.primary),
                  ),
                  const SizedBox(width: 12),
                  const Text('Create Group', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 20),
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Group Name',
                  hintText: 'e.g. Family, Friends, Work',
                  prefixIcon: Icon(Icons.label_outline),
                ),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descController,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  prefixIcon: Icon(Icons.description_outlined),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: isLoading
                      ? null
                      : () async {
                          if (nameController.text.trim().isEmpty) return;
                          setSheetState(() => isLoading = true);
                          try {
                            await ref.read(groupsProvider.notifier).createGroup(
                              name: nameController.text.trim(),
                              description: descController.text.trim().isNotEmpty
                                  ? descController.text.trim()
                                  : null,
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                          } catch (e) {
                            setSheetState(() => isLoading = false);
                            if (ctx.mounted) {
                              String msg = 'Failed to create group';
                              if (e is DioException && e.response?.data is Map) {
                                msg = e.response?.data['detail'] ?? msg;
                              }
                              showTimedSnackBar(ctx, 
                                SnackBar(content: Text(msg), backgroundColor: AppColors.error),
                              );
                            }
                          }
                        },
                  icon: isLoading
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.add, size: 18),
                  label: Text(isLoading ? 'Creating...' : 'Create Group'),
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

  void _confirmDeleteGroup(BuildContext context, ShareGroup group) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardDark,
        title: const Text('Delete Group?'),
        content: Text('Are you sure you want to delete "${group.name}"? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ref.read(groupsProvider.notifier).deleteGroup(group.id);
              } catch (e) {
                if (context.mounted) {
                  showTimedSnackBar(context, 
                    SnackBar(content: Text('Failed to delete: ${apiErrorMessage(e)}'), backgroundColor: AppColors.error),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
