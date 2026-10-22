import 'package:flutter/material.dart';
import '../../../core/api/api_error.dart';
import '../../../shared/widgets/error_snackbar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import 'package:intl/intl.dart';

import '../../../core/api/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/models/document_model.dart';
import '../../../shared/responsive.dart';
import '../../../core/utils/document_opener.dart';
import '../../../core/utils/secure_file_actions.dart';
import '../../sharing/screens/share_document_sheet.dart';
import '../../folders/providers/folders_provider.dart';
import '../providers/documents_provider.dart';
import '../widgets/document_options_sheet.dart';

class DocumentsScreen extends ConsumerStatefulWidget {
  const DocumentsScreen({super.key});

  @override
  ConsumerState<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends ConsumerState<DocumentsScreen> {
  String _selectedFilter = 'All';
  final TextEditingController _searchController = TextEditingController();
  
  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    setState(() {});
  }

  void _showDocumentOptions(BuildContext context, DocumentModel doc) {
    DocumentOptionsSheet.show(context, doc);
  }

  @override
  Widget build(BuildContext context) {
    final docsAsync = ref.watch(documentsProvider);

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12),
              child: Row(
                children: [
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.shield, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'cloudLocker',
                    style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                ],
              ),
            ),
            
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('My Files', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text('Home', style: TextStyle(color: AppColors.primary, fontSize: 14)),
                      const SizedBox(width: 4),
                      const Icon(Icons.chevron_right, color: Colors.white54, size: 16),
                      const SizedBox(width: 4),
                      const Text('My Files', style: TextStyle(color: Colors.white54, fontSize: 14)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            
            // Search Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: AppColors.surfaceDark,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search, color: Colors.white54),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: _onSearchChanged,
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(
                          hintText: 'Search files...',
                          hintStyle: TextStyle(color: Colors.white54),
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                    const Icon(Icons.filter_list, color: Colors.white54),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Filters
            _buildFilters(),
            const SizedBox(height: 16),
            
            // File List
            Expanded(
              child: docsAsync.when(
                data: (docs) {
                  final filtered = _filterDocs(docs);
                  final isWide = Responsive.isDesktop(context) || Responsive.isTablet(context);
                  
                  return Stack(
                    children: [
                      if (!isWide)
                        // Mobile: list view
                        _buildListView(context, filtered)
                      else
                        // Tablet/Desktop: grid view
                        _buildGridView(context, filtered),
                      
                      // Bottom FAB and Storage Status
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(right: 24.0, bottom: 16),
                              child: FloatingActionButton(
                                backgroundColor: AppColors.primary,
                                shape: const CircleBorder(),
                                onPressed: () => context.push('/upload'),
                                child: const Icon(Icons.add, color: Colors.white),
                              ),
                            ),
                            _buildStorageBarCard(context, docs),
                          ],
                        ),
                      ),
                    ],
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, st) => Center(child: Text('Error: ${apiErrorMessage(e)}')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<DocumentModel> _filterDocs(List<DocumentModel> docs) {
    var filtered = docs;
    final query = _searchController.text.toLowerCase();
    
    if (query.isNotEmpty) {
      filtered = filtered.where((d) => d.fileName.toLowerCase().contains(query)).toList();
    }
    
    if (_selectedFilter == 'All') return filtered;
    return filtered.where((doc) {
      final ext = p.extension(doc.fileName).toLowerCase();
      final type = doc.fileType.toLowerCase();

      if (_selectedFilter == 'PDF') {
        return ext == '.pdf' || type.contains('pdf');
      }
      if (_selectedFilter == 'Images') {
        return ['.jpg', '.jpeg', '.png', '.gif', '.webp', '.svg'].contains(ext) || type.contains('image');
      }
      if (_selectedFilter == 'Documents') {
        return ['.doc', '.docx', '.txt', '.rtf'].contains(ext) || type.contains('word') || type.contains('text');
      }
      return true;
    }).toList();
  }

  Widget _buildListView(BuildContext context, List<DocumentModel> filtered) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 24.0).copyWith(bottom: 120),
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final doc = filtered[index];
        return _buildDocumentCard(context, doc);
      },
    );
  }

  Widget _buildGridView(BuildContext context, List<DocumentModel> filtered) {
    final width = MediaQuery.of(context).size.width;
    final crossAxisCount = width >= 1100 ? 4 : 3;
    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 24.0).copyWith(bottom: 120),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        childAspectRatio: 1.2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final doc = filtered[index];
        return _buildDocumentGridCard(context, doc);
      },
    );
  }

  Widget _buildDocumentCard(BuildContext context, DocumentModel doc) {
    final ext = p.extension(doc.fileName).replaceAll('.', '').toUpperCase();
    final dateFormatted = DateFormat('dd MMM yyyy').format(doc.uploadDate);
    final isProtected = doc.isPasswordProtected ?? false;
    
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.surfaceDark,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: doc.iconColor.withOpacity(0.2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: isProtected 
              ? const Icon(Icons.lock, color: Colors.white, size: 24)
              : Icon(doc.iconData, color: doc.iconColor, size: 24),
          ),
        ),
        title: Text(
          doc.fileName,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4.0),
          child: Text(
            '$ext • ${doc.formattedSize} • $dateFormatted',
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.more_vert, color: Colors.white54),
          onPressed: () => _showDocumentOptions(context, doc),
        ),
        onTap: () => DocumentOpener.open(context, doc),
      ),
     ),
    );
  }

  Widget _buildDocumentGridCard(BuildContext context, DocumentModel doc) {
    final ext = p.extension(doc.fileName).replaceAll('.', '').toUpperCase();
    final isProtected = doc.isPasswordProtected ?? false;
    
    return Material(
      color: AppColors.surfaceDark,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => DocumentOpener.open(context, doc),
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(height: 8),
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: doc.iconColor.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: isProtected
                          ? const Icon(Icons.lock, color: Colors.white, size: 28)
                          : Icon(doc.iconData, color: doc.iconColor, size: 28),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    doc.fileName,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500, fontSize: 13),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$ext • ${doc.formattedSize}',
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                ],
              ),
            ),
            // Three-dot menu
            Positioned(
              top: 4,
              right: 4,
              child: PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: Colors.white54, size: 18),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                color: AppColors.surfaceDark,
                onSelected: (value) => _handleMenuAction(context, doc, value),
                itemBuilder: (context) => [
                  const PopupMenuItem(value: 'open', child: Text('Open', style: TextStyle(fontSize: 13))),
                  const PopupMenuItem(value: 'share', child: Text('Share', style: TextStyle(fontSize: 13))),
                  const PopupMenuItem(value: 'download', child: Text('Download', style: TextStyle(fontSize: 13))),
                  const PopupMenuItem(value: 'rename', child: Text('Rename', style: TextStyle(fontSize: 13))),
                  const PopupMenuItem(value: 'move', child: Text('Move to Folder', style: TextStyle(fontSize: 13))),
                  const PopupMenuItem(value: 'password', child: Text('Set Password', style: TextStyle(fontSize: 13))),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete', style: TextStyle(fontSize: 13, color: AppColors.error)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _handleMenuAction(BuildContext context, DocumentModel doc, String action) {
    switch (action) {
      case 'open':
        DocumentOpener.open(context, doc);
        break;
      case 'share':
        ShareDocumentSheet.show(context, doc);
        break;
      case 'download':
        _downloadFile(context, doc);
        break;
      case 'rename':
        _showRenameDialog(context, doc);
        break;
      case 'move':
        _showMoveDialog(context, doc);
        break;
      case 'password':
        _showPasswordDialog(context, doc);
        break;
      case 'delete':
        _confirmDelete(context, doc);
        break;
    }
  }

  Future<void> _downloadFile(BuildContext context, DocumentModel doc) async {
    // Handles both legacy files and end-to-end encrypted files (decrypted
    // in-memory first, then handed to the platform save flow).
    await SecureFileActions.downloadOwner(context, doc);
  }

  void _showRenameDialog(BuildContext context, DocumentModel doc) {
    final controller = TextEditingController(text: doc.fileName);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Rename File', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: controller,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            labelText: 'File Name',
            hintText: 'Enter new file name',
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final newName = controller.text.trim();
              if (newName.isEmpty || newName == doc.fileName) {
                Navigator.pop(ctx);
                return;
              }
              try {
                final api = ApiClient();
                await api.put('/documents/${doc.documentId}', data: {
                  'file_name': newName,
                });
                ref.read(documentsProvider.notifier).loadDocuments();
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                  showTimedSnackBar(context, 
                    const SnackBar(content: Text('File renamed'), backgroundColor: AppColors.success),
                  );
                }
              } catch (e) {
                if (ctx.mounted) {
                  showTimedSnackBar(context, 
                    SnackBar(content: Text('Failed to rename: ${apiErrorMessage(e)}'), backgroundColor: AppColors.error),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Rename'),
          ),
        ],
      ),
    );
  }

  void _showMoveDialog(BuildContext context, DocumentModel doc) {
    final foldersAsync = ref.read(foldersProvider);
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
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
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Move to Folder',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 16),
              ),
            ),
            const SizedBox(height: 8),
            foldersAsync.when(
              data: (folders) {
                if (folders.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No folders yet', style: TextStyle(color: AppColors.textSecondary)),
                  );
                }
                return ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: folders.length,
                  itemBuilder: (ctx, index) {
                    final folder = folders[index];
                    final isCurrentFolder = doc.folderId == folder.folderId;
                    return ListTile(
                      leading: Icon(
                        isCurrentFolder ? Icons.folder_open : Icons.folder,
                        color: isCurrentFolder ? AppColors.primary : AppColors.textSecondary,
                      ),
                      title: Text(
                        folder.name,
                        style: TextStyle(
                          color: isCurrentFolder ? AppColors.primary : Colors.white,
                          fontWeight: isCurrentFolder ? FontWeight.w600 : FontWeight.normal,
                        ),
                      ),
                      subtitle: isCurrentFolder ? const Text('Current folder', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)) : null,
                      onTap: isCurrentFolder ? null : () async {
                        try {
                          final api = ApiClient();
                          await api.put('/documents/${doc.documentId}', data: {
                            'folder_id': folder.folderId,
                          });
                          ref.read(documentsProvider.notifier).loadDocuments();
                          if (ctx.mounted) {
                            Navigator.pop(ctx);
                            showTimedSnackBar(context, 
                              SnackBar(content: Text('Moved to ${folder.name}'), backgroundColor: AppColors.success),
                            );
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            showTimedSnackBar(context, 
                              SnackBar(content: Text('Failed to move: ${apiErrorMessage(e)}'), backgroundColor: AppColors.error),
                            );
                          }
                        }
                      },
                    );
                  },
                );
              },
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
              error: (e, _) => Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Error loading folders: ${apiErrorMessage(e)}', style: const TextStyle(color: AppColors.error)),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  void _showPasswordDialog(BuildContext context, DocumentModel doc) {
    String newPassword = '';
    final isProtected = doc.isPasswordProtected ?? false;
    final title = isProtected ? 'Change Password' : 'Set Password';
    final action = isProtected ? 'Change' : 'Set';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(title, style: const TextStyle(color: Colors.white)),
        content: TextField(
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Password'),
          onChanged: (val) => newPassword = val,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (newPassword.isEmpty) return;
              try {
                final api = ApiClient();
                await api.post('/documents/${doc.documentId}/password', data: {
                  'new_password': newPassword,
                });
                ref.read(documentsProvider.notifier).loadDocuments();
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                  showTimedSnackBar(context, 
                    SnackBar(content: Text('Password $action successful'), backgroundColor: AppColors.success),
                  );
                }
              } catch (e) {
                if (ctx.mounted) {
                  showTimedSnackBar(context, 
                    SnackBar(content: Text('Failed to $action password: ${apiErrorMessage(e)}'), backgroundColor: AppColors.error),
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

  void _confirmDelete(BuildContext context, DocumentModel doc) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cardDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.delete_outline, color: AppColors.error, size: 22),
            SizedBox(width: 8),
            Text('Delete File?'),
          ],
        ),
        content: Text(
          'Are you sure you want to delete "${doc.fileName}"? This cannot be undone.',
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
                // Route through the notifier so the dashboard stats cache is
                // invalidated too — otherwise the dashboard keeps showing
                // the deleted file until a manual refresh.
                await ref.read(documentsProvider.notifier).deleteDocument(doc.documentId);
                if (context.mounted) {
                  showTimedSnackBar(context, 
                    const SnackBar(content: Text('File deleted'), backgroundColor: AppColors.success),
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
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    final filters = ['All', 'Documents', 'Images', 'PDF', 'Others'];
    return SizedBox(
      height: 36,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        itemCount: filters.length,
        itemBuilder: (context, index) {
          final filter = filters[index];
          final isSelected = _selectedFilter == filter;
          return Padding(
            padding: const EdgeInsets.only(right: 12.0),
            child: InkWell(
              onTap: () => setState(() => _selectedFilter = filter),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: isSelected ? AppColors.primary : Colors.white24,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Center(
                  child: Text(
                    filter,
                    style: TextStyle(
                      color: isSelected ? AppColors.primary : Colors.white,
                      fontSize: 13,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildStorageBarCard(BuildContext context, List<DocumentModel> docs) {
    // Count ALL documents — files inside folders consume storage too.
    int totalBytes = 0;
    for (var doc in docs) {
      totalBytes += doc.fileSize;
    }
    final maxBytes = 100 * 1024 * 1024; // 100 MB
    final fraction = (totalBytes / maxBytes).clamp(0.0, 1.0);
    final percent = (fraction * 100).round();
    final usedMb = (totalBytes / (1024 * 1024)).toStringAsFixed(2);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.cloud_outlined, color: AppColors.primary),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Documents Storage', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: fraction,
                    backgroundColor: Colors.white10,
                    valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                    minHeight: 6,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('$usedMb MB of 100 MB used', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                    Text('$percent%', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
