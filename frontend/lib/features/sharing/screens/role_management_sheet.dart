import 'package:flutter/material.dart';
import '../../../core/api/api_error.dart';
import '../../../shared/widgets/error_snackbar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/models/role_model.dart';
import '../providers/roles_provider.dart';

class RoleManagementSheet extends ConsumerStatefulWidget {
  final String documentId;
  final String? documentName;

  const RoleManagementSheet({
    super.key,
    required this.documentId,
    this.documentName,
  });

  static void show(BuildContext context, String documentId, {String? documentName}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => RoleManagementSheet(
        documentId: documentId,
        documentName: documentName,
      ),
    );
  }

  @override
  ConsumerState<RoleManagementSheet> createState() => _RoleManagementSheetState();
}

class _RoleManagementSheetState extends ConsumerState<RoleManagementSheet> {
  final _emailController = TextEditingController();
  DocumentRole _selectedRole = DocumentRole.viewer;
  bool _isAssigning = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _assignRole() async {
    if (_emailController.text.trim().isEmpty) return;
    setState(() => _isAssigning = true);

    try {
      await ref.read(documentRolesProvider(widget.documentId).notifier).assignRole(
            _emailController.text.trim(),
            _selectedRole,
          );
      if (mounted) {
        _emailController.clear();
        showTimedSnackBar(context, 
          SnackBar(
            content: Text('Role assigned to ${_emailController.text}'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        showTimedSnackBar(context, 
          SnackBar(content: Text('Failed to assign role: ${apiErrorMessage(e)}'), backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isAssigning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rolesAsync = ref.watch(documentRolesProvider(widget.documentId));

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 24,
        right: 24,
        top: 24,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.75,
        ),
        child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.admin_panel_settings, color: AppColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Manage Roles', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      if (widget.documentName != null)
                        Text(
                          widget.documentName!,
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Assign role form
            TextField(
              controller: _emailController,
              decoration: const InputDecoration(
                labelText: 'User Email',
                hintText: 'user@example.com',
                prefixIcon: Icon(Icons.email_outlined),
              ),
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 12),

            // Role selector
            DropdownButtonFormField<DocumentRole>(
              initialValue: _selectedRole,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Assign Role',
                prefixIcon: Icon(Icons.security),
              ),
              selectedItemBuilder: (BuildContext context) {
                return DocumentRole.values.map<Widget>((DocumentRole role) {
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      DocumentRoleModel.roleLabel(role),
                      style: const TextStyle(fontSize: 14),
                    ),
                  );
                }).toList();
              },
              items: DocumentRole.values.map((role) {
                IconData icon;
                switch (role) {
                  case DocumentRole.viewer:
                    icon = Icons.visibility;
                    break;
                  case DocumentRole.editor:
                    icon = Icons.edit;
                    break;
                  case DocumentRole.admin:
                    icon = Icons.admin_panel_settings;
                    break;
                }
                return DropdownMenuItem(
                  value: role,
                  child: Row(
                    children: [
                      Icon(icon, size: 18, color: AppColors.textSecondary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${DocumentRoleModel.roleLabel(role)}  •  ${DocumentRoleModel.getDescription(role)}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
              onChanged: (val) {
                if (val != null) setState(() => _selectedRole = val);
              },
            ),
            const SizedBox(height: 16),

            // Assign button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isAssigning ? null : _assignRole,
                icon: _isAssigning
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.person_add, size: 18),
                label: Text(_isAssigning ? 'Assigning...' : 'Assign Role'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Current roles list
            const Text(
              'Assigned Roles',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),

            rolesAsync.when(
              data: (roles) {
                if (roles.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'No roles assigned yet',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    ),
                  );
                }
                return Column(
                  children: roles.map((role) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.cardDark,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: _getRoleColor(role.role).withValues(alpha: 0.2),
                            child: Text(
                              role.userName.isNotEmpty
                                  ? role.userName[0].toUpperCase()
                                  : role.userEmail[0].toUpperCase(),
                              style: TextStyle(
                                color: _getRoleColor(role.role),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  role.userName.isNotEmpty ? role.userName : role.userEmail,
                                  style: const TextStyle(fontWeight: FontWeight.w500),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: _getRoleColor(role.role).withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        DocumentRoleModel.roleLabel(role.role),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: _getRoleColor(role.role),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        role.userEmail,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textSecondary,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.remove_circle_outline, color: AppColors.error, size: 20),
                            onPressed: () async {
                              final confirm = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  backgroundColor: AppColors.surfaceDark,
                                  title: const Text('Remove Role?'),
                                  content: Text('Remove ${DocumentRoleModel.roleLabel(role.role)} access for ${role.userEmail}?'),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx, false),
                                      child: const Text('Cancel'),
                                    ),
                                    ElevatedButton(
                                      onPressed: () => Navigator.pop(ctx, true),
                                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
                                      child: const Text('Remove', style: TextStyle(color: Colors.white)),
                                    ),
                                  ],
                                ),
                              );
                              if (confirm == true) {
                                await ref
                                    .read(documentRolesProvider(widget.documentId).notifier)
                                    .removeRole(role.userId);
                              }
                            },
                            tooltip: 'Remove Role',
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                );
              },
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Column(
                  children: [
                    const Icon(Icons.cloud_off, color: AppColors.textSecondary, size: 36),
                    const SizedBox(height: 8),
                    const Text(
                      'Could not connect to server',
                      style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Make sure the backend server is running',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: () => ref.invalidate(documentRolesProvider(widget.documentId)),
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Retry'),
                    ),
                  ],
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

  Color _getRoleColor(DocumentRole role) {
    switch (role) {
      case DocumentRole.viewer:
        return AppColors.secondary;
      case DocumentRole.editor:
        return AppColors.warning;
      case DocumentRole.admin:
        return AppColors.primary;
    }
  }
}
