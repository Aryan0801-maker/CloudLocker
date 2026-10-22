import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/folder_model.dart';
import '../providers/folders_provider.dart';

class FoldersScreen extends ConsumerStatefulWidget {
  const FoldersScreen({super.key});

  @override
  ConsumerState<FoldersScreen> createState() => _FoldersScreenState();
}

class _FoldersScreenState extends ConsumerState<FoldersScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _sortColumn = 'name';
  bool _sortAscending = true;
  final Set<String> _selectedFolders = {};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // Different colors for folder icons based on folder name
  Color _getFolderColor(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('personal') || lower.contains('document')) return const Color(0xFF8B5CF6); // purple
    if (lower.contains('college') || lower.contains('education') || lower.contains('school') || lower.contains('study')) return const Color(0xFF3B82F6); // blue
    if (lower.contains('project')) return const Color(0xFF10B981); // green
    if (lower.contains('work') || lower.contains('job')) return const Color(0xFFF59E0B); // orange
    if (lower.contains('photo') || lower.contains('image') || lower.contains('media')) return const Color(0xFFEC4899); // pink
    if (lower.contains('download')) return const Color(0xFF06B6D4); // cyan
    final hash = name.hashCode;
    final colors = [
      const Color(0xFF8B5CF6),
      const Color(0xFF3B82F6),
      const Color(0xFF10B981),
      const Color(0xFFF59E0B),
      const Color(0xFFEC4899),
      const Color(0xFF06B6D4),
    ];
    return colors[hash.abs() % colors.length];
  }

  String _formatDate(DateTime date) {
    return DateFormat('dd MMM yyyy, hh:mm a').format(date);
  }

  List<FolderModel> _sortFolders(List<FolderModel> folders) {
    final sorted = List<FolderModel>.from(folders);
    sorted.sort((a, b) {
      int cmp;
      switch (_sortColumn) {
        case 'name':
          cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
          break;
        case 'modified':
          cmp = a.createdAt.compareTo(b.createdAt);
          break;
        case 'size':
          cmp = a.documentCount.compareTo(b.documentCount);
          break;
        default:
          cmp = 0;
      }
      return _sortAscending ? cmp : -cmp;
    });
    return sorted;
  }

  void _toggleSort(String column) {
    setState(() {
      if (_sortColumn == column) {
        _sortAscending = !_sortAscending;
      } else {
        _sortColumn = column;
        _sortAscending = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final foldersAsync = ref.watch(foldersProvider);

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Folders',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Organize your files with secure folders',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Search bar
                  SizedBox(
                    width: 220,
                    height: 40,
                    child: TextField(
                      controller: _searchController,
                      onChanged: (val) => setState(() {}),
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                      decoration: InputDecoration(
                        hintText: 'Search folders...',
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.3),
                          fontSize: 14,
                        ),
                        prefixIcon: const Icon(Icons.search, color: AppColors.textSecondary, size: 18),
                        filled: true,
                        fillColor: AppColors.surfaceDark,
                        contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: AppColors.primary),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Table
            Expanded(
              child: foldersAsync.when(
                data: (folders) {
                  final query = _searchController.text.toLowerCase();
                  var filtered = folders;
                  if (query.isNotEmpty) {
                    filtered = folders
                        .where((f) => f.name.toLowerCase().contains(query))
                        .toList();
                  }
                  final sorted = _sortFolders(filtered);

                  if (sorted.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.folder_open_outlined, size: 64, color: AppColors.textSecondary.withValues(alpha: 0.5)),
                          const SizedBox(height: 16),
                          const Text('No folders found', style: TextStyle(color: AppColors.textSecondary, fontSize: 16)),
                          const SizedBox(height: 24),
                          ElevatedButton.icon(
                            onPressed: () => _showCreateFolderDialog(context, ref),
                            icon: const Icon(Icons.create_new_folder, color: Colors.white),
                            label: const Text('Create Folder', style: TextStyle(color: Colors.white)),
                            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                          ),
                        ],
                      ),
                    );
                  }

                  return Column(
                    children: [
                      // Table header
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                          ),
                        ),
                        child: Row(
                          children: [
                            // Select all checkbox
                            SizedBox(
                              width: 40,
                              child: Checkbox(
                                value: _selectedFolders.length == sorted.length && sorted.isNotEmpty,
                                tristate: true,
                                onChanged: (val) {
                                  setState(() {
                                    if (_selectedFolders.length == sorted.length) {
                                      _selectedFolders.clear();
                                    } else {
                                      _selectedFolders.addAll(sorted.map((f) => f.folderId));
                                    }
                                  });
                                },
                                activeColor: AppColors.primary,
                                side: const BorderSide(color: AppColors.textSecondary),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
                              ),
                            ),
                            // Name column
                            Expanded(
                              flex: 4,
                              child: _buildSortableHeader('Name', 'name'),
                            ),
                            // Modified column
                            Expanded(
                              flex: 3,
                              child: _buildSortableHeader('Modified', 'modified'),
                            ),
                            // Size column
                            Expanded(
                              flex: 1,
                              child: _buildSortableHeader('Size', 'size'),
                            ),
                            // Actions column
                            const SizedBox(width: 40),
                          ],
                        ),
                      ),

                      // Table rows
                      Expanded(
                        child: ListView.builder(
                          padding: const EdgeInsets.only(bottom: 100),
                          itemCount: sorted.length,
                          itemBuilder: (context, index) {
                            final folder = sorted[index];
                            final isSelected = _selectedFolders.contains(folder.folderId);
                            final folderColor = _getFolderColor(folder.name);

                            return Material(
                              color: isSelected
                                  ? AppColors.primary.withValues(alpha: 0.08)
                                  : Colors.transparent,
                              child: InkWell(
                                onTap: () => context.push('/folders/${folder.folderId}'),
                                hoverColor: Colors.white.withValues(alpha: 0.03),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      // Checkbox
                                      SizedBox(
                                        width: 40,
                                        child: Checkbox(
                                          value: isSelected,
                                          onChanged: (val) {
                                            setState(() {
                                              if (val == true) {
                                                _selectedFolders.add(folder.folderId);
                                              } else {
                                                _selectedFolders.remove(folder.folderId);
                                              }
                                            });
                                          },
                                          activeColor: AppColors.primary,
                                          side: const BorderSide(color: AppColors.textSecondary),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
                                        ),
                                      ),
                                      // Folder icon + name
                                      Expanded(
                                        flex: 4,
                                        child: Row(
                                          children: [
                                            Icon(Icons.folder, color: folderColor, size: 28),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    folder.name,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 14,
                                                      fontWeight: FontWeight.w500,
                                                    ),
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '${folder.documentCount} items',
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
                                      ),
                                      // Modified
                                      Expanded(
                                        flex: 3,
                                        child: Text(
                                          _formatDate(folder.createdAt),
                                          style: const TextStyle(
                                            color: AppColors.textSecondary,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                      // Size placeholder
                                      const Expanded(
                                        flex: 1,
                                        child: Text(
                                          '-',
                                          style: TextStyle(
                                            color: AppColors.textSecondary,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                      // Three dot menu
                                      SizedBox(
                                        width: 40,
                                        child: PopupMenuButton<String>(
                                          icon: const Icon(Icons.more_vert, color: AppColors.textSecondary, size: 20),
                                          color: const Color(0xFF1E2235),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                          offset: const Offset(0, 36),
                                          onSelected: (value) => _handleFolderAction(value, folder),
                                          itemBuilder: (context) => [
                                            _buildPopupItem(Icons.folder_open, 'Open', 'open'),
                                            
                                            _buildPopupItem(Icons.edit, 'Rename', 'rename'),
                                            
                                            _buildPopupItem(Icons.delete_outline, 'Delete', 'delete', isDestructive: true),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ).animate().fadeIn(delay: Duration(milliseconds: 30 * index));
                          },
                        ),
                      ),
                    ],
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, st) => Center(child: Text('Error: $e', style: const TextStyle(color: AppColors.error))),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: AppColors.primary,
        shape: const CircleBorder(),
        onPressed: () => _showCreateFolderDialog(context, ref),
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  Widget _buildSortableHeader(String label, String column) {
    final isActive = _sortColumn == column;
    return InkWell(
      onTap: () => _toggleSort(column),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              color: isActive ? Colors.white : AppColors.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            isActive
                ? (_sortAscending ? Icons.arrow_upward : Icons.arrow_downward)
                : Icons.unfold_more,
            size: 14,
            color: isActive ? Colors.white : AppColors.textSecondary,
          ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _buildPopupItem(IconData icon, String label, String value, {bool isDestructive = false}) {
    final color = isDestructive ? AppColors.error : Colors.white;
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(color: color, fontSize: 14)),
        ],
      ),
    );
  }

  void _handleFolderAction(String action, FolderModel folder) {
    switch (action) {
      case 'open':
        context.push('/folders/${folder.folderId}');
        break;
      case 'rename':
        _showRenameFolderDialog(context, ref, folder);
        break;
      case 'delete':
        _showDeleteConfirmation(folder);
        break;
    }
  }

  void _showDeleteConfirmation(FolderModel folder) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Folder?', style: TextStyle(color: Colors.white)),
        content: Text(
          'Are you sure you want to delete "${folder.name}"? This action cannot be undone.',
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(foldersProvider.notifier).deleteFolder(folder.folderId, ref);
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showCreateFolderDialog(BuildContext context, WidgetRef ref) {
    String name = '';
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('New Folder', style: TextStyle(color: Colors.white)),
        content: TextField(
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: 'Folder Name',
            labelStyle: const TextStyle(color: AppColors.textSecondary),
            filled: true,
            fillColor: AppColors.backgroundDark,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppColors.primary),
            ),
          ),
          onChanged: (val) => name = val,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (name.isNotEmpty) {
                await ref.read(foldersProvider.notifier).createFolder(name, ref);
                if (context.mounted) Navigator.pop(context);
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Create', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showRenameFolderDialog(BuildContext context, WidgetRef ref, FolderModel folder) {
    String name = folder.name;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Rename Folder', style: TextStyle(color: Colors.white)),
        content: TextField(
          autofocus: true,
          controller: TextEditingController(text: name),
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: 'Folder Name',
            labelStyle: const TextStyle(color: AppColors.textSecondary),
            filled: true,
            fillColor: AppColors.backgroundDark,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppColors.primary),
            ),
          ),
          onChanged: (val) => name = val,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (name.isNotEmpty) {
                await ref.read(foldersProvider.notifier).renameFolder(folder.folderId, name, ref);
                if (context.mounted) Navigator.pop(context);
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Rename', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
