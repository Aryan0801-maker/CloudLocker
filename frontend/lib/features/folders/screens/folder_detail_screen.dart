import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/models/folder_model.dart';
import '../../../shared/models/document_model.dart';
import '../../documents/widgets/document_options_sheet.dart';
import '../providers/folders_provider.dart';

class FolderDetailScreen extends ConsumerStatefulWidget {
  final String folderId;

  const FolderDetailScreen({
    super.key,
    required this.folderId,
  });

  @override
  ConsumerState<FolderDetailScreen> createState() => _FolderDetailScreenState();
}

class _FileTypeInfo {
  final IconData icon;
  final Color color;
  final String label;

  _FileTypeInfo(this.icon, this.color, this.label);
}

class _FolderDetailScreenState extends ConsumerState<FolderDetailScreen> {
  String _sortColumn = 'name';
  bool _sortAscending = true;
  final Set<String> _selectedDocIds = {};

  String _formatSize(int bytes) {
    if (bytes <= 0) return "0 B";
    const suffixes = ["B", "KB", "MB", "GB", "TB"];
    var i = (log(bytes) / log(1024)).floor();
    return '${(bytes / pow(1024, i)).toStringAsFixed(2)} ${suffixes[i]}';
  }

  String _formatDate(DateTime date) {
    return DateFormat('dd MMM yyyy, hh:mm a').format(date);
  }

  _FileTypeInfo _getFileTypeInfo(String fileName) {
    final ext = fileName.contains('.') ? fileName.split('.').last.toLowerCase() : '';
    switch (ext) {
      case 'pdf':
        return _FileTypeInfo(Icons.picture_as_pdf, const Color(0xFFEF4444), 'PDF Document');
      case 'doc':
      case 'docx':
        return _FileTypeInfo(Icons.description, const Color(0xFF2F80ED), 'Word Document');
      case 'png':
      case 'jpg':
      case 'jpeg':
      case 'gif':
      case 'bmp':
      case 'webp':
        return _FileTypeInfo(Icons.image, const Color(0xFF10B981), 'Image');
      case 'zip':
      case 'rar':
      case '7z':
      case 'tar':
      case 'gz':
        return _FileTypeInfo(Icons.archive, const Color(0xFF8B5CF6), 'ZIP Archive');
      case 'xls':
      case 'xlsx':
        return _FileTypeInfo(Icons.table_chart, const Color(0xFF10B981), 'Spreadsheet');
      case 'ppt':
      case 'pptx':
        return _FileTypeInfo(Icons.slideshow, const Color(0xFFF59E0B), 'Presentation');
      default:
        return _FileTypeInfo(Icons.insert_drive_file, const Color(0xFF94A3B8), 'File');
    }
  }

  void _onSort(String column) {
    setState(() {
      if (_sortColumn == column) {
        _sortAscending = !_sortAscending;
      } else {
        _sortColumn = column;
        _sortAscending = true;
      }
    });
  }

  List<DocumentModel> _sortDocuments(List<DocumentModel> docs) {
    final sorted = List<DocumentModel>.from(docs);
    sorted.sort((a, b) {
      int comparison = 0;
      switch (_sortColumn) {
        case 'name':
          comparison = a.fileName.compareTo(b.fileName);
          break;
        case 'type':
          final aType = _getFileTypeInfo(a.fileName).label;
          final bType = _getFileTypeInfo(b.fileName).label;
          comparison = aType.compareTo(bType);
          break;
        case 'size':
          comparison = a.fileSize.compareTo(b.fileSize);
          break;
        case 'modified':
          comparison = a.uploadDate.compareTo(b.uploadDate);
          break;
      }
      return _sortAscending ? comparison : -comparison;
    });
    return sorted;
  }

  void _showOptionsSheet(DocumentModel doc) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => DocumentOptionsSheet(document: doc),
    );
  }

  Widget _buildHeaderCell(String label, String columnValue) {
    final isSelected = _sortColumn == columnValue;
    return InkWell(
      onTap: () => _onSort(columnValue),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12.0),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : AppColors.textSecondary,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            if (isSelected) ...[
              const SizedBox(width: 4),
              Icon(
                _sortAscending ? Icons.arrow_upward : Icons.arrow_downward,
                size: 16,
                color: Colors.white,
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final foldersAsync = ref.watch(foldersProvider);
    // Assuming folderDetailDocumentsProvider is available as a family provider taking folderId
    // If it doesn't exist, this will cause a compile error, but following the prompt instructions exactly.
    // The user specified: import '../providers/folders_provider.dart'; - has foldersProvider and folderDetailDocumentsProvider(folderId)
    // However, it could be a simple function or provider. We'll use ref.watch.
    final documentsState = ref.watch(folderDetailDocumentsProvider(widget.folderId));

    FolderModel? folder;
    foldersAsync.whenData((folders) {
      try {
        folder = folders.firstWhere((f) => f.folderId == widget.folderId);
      } catch (_) {}
    });

    final folderName = folder?.name ?? 'Loading...';
    // User mentioned 'folder description text', using a placeholder if not in model
    final folderDescription = 'Collection of documents'; 
    final createdAt = folder?.createdAt ?? DateTime.now();

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Section
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back, color: Colors.white),
                        onPressed: () => context.pop(),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                      const SizedBox(width: 16),
                      const Icon(Icons.folder, color: AppColors.primary, size: 32),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          folderName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      // Action buttons

                      const SizedBox(width: 12),
                      ElevatedButton.icon(
                        onPressed: () => context.push('/upload?folderId=${widget.folderId}'),
                        icon: const Icon(Icons.upload, color: Colors.white, size: 20),
                        label: const Text('Upload', style: TextStyle(color: Colors.white)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),

                    ],
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.only(left: 48.0),
                    child: Text(
                      folderDescription,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.only(left: 48.0),
                    child: Text(
                      '${folder?.documentCount ?? 0} items · Modified: ${_formatDate(createdAt)}',
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),

            // Table Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.surfaceDark, width: 2)),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 48,
                    child: documentsState.when(
                      data: (docs) {
                        final allSelected = docs.isNotEmpty && _selectedDocIds.length == docs.length;
                        return Checkbox(
                          value: allSelected,
                          onChanged: (val) {
                            setState(() {
                              if (val == true) {
                                _selectedDocIds.addAll(docs.map((d) => d.documentId));
                              } else {
                                _selectedDocIds.clear();
                              }
                            });
                          },
                          fillColor: WidgetStateProperty.resolveWith((states) {
                            if (states.contains(WidgetState.selected)) {
                              return AppColors.primary;
                            }
                            return null;
                          }),
                        );
                      },
                      loading: () => const SizedBox(),
                      error: (_, __) => const SizedBox(),
                    ),
                  ),
                  Expanded(flex: 3, child: _buildHeaderCell('Name', 'name')),
                  Expanded(flex: 2, child: _buildHeaderCell('Type', 'type')),
                  Expanded(flex: 2, child: _buildHeaderCell('Size', 'size')),
                  Expanded(flex: 2, child: _buildHeaderCell('Modified', 'modified')),
                  const SizedBox(width: 48), // Space for 3-dot menu
                ],
              ),
            ),

            // Table Body
            Expanded(
              child: documentsState.when(
                loading: () => const Center(child: CircularProgressIndicator(color: AppColors.primary)),
                error: (err, stack) => Center(child: Text('Error: $err', style: const TextStyle(color: AppColors.error))),
                data: (docs) {
                  if (docs.isEmpty) {
                    return const Center(
                      child: Text(
                        'This folder is empty',
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 16),
                      ),
                    );
                  }

                  final sortedDocs = _sortDocuments(docs);

                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 8.0),
                    itemCount: sortedDocs.length,
                    itemBuilder: (context, index) {
                      final doc = sortedDocs[index];
                      final isSelected = _selectedDocIds.contains(doc.documentId);
                      final fileInfo = _getFileTypeInfo(doc.fileName);

                      return Container(
                        decoration: BoxDecoration(
                          color: isSelected ? AppColors.surfaceDark.withOpacity(0.5) : Colors.transparent,
                          border: const Border(bottom: BorderSide(color: AppColors.surfaceDark)),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 48,
                              child: Checkbox(
                                value: isSelected,
                                onChanged: (val) {
                                  setState(() {
                                    if (val == true) {
                                      _selectedDocIds.add(doc.documentId);
                                    } else {
                                      _selectedDocIds.remove(doc.documentId);
                                    }
                                  });
                                },
                                fillColor: WidgetStateProperty.resolveWith((states) {
                                  if (states.contains(WidgetState.selected)) {
                                    return AppColors.primary;
                                  }
                                  return null;
                                }),
                              ),
                            ),
                            Expanded(
                              flex: 3,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 12.0),
                                child: Row(
                                  children: [
                                    Icon(fileInfo.icon, color: fileInfo.color, size: 24),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        doc.fileName,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                fileInfo.label,
                                style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                _formatSize(doc.fileSize),
                                style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: Text(
                                _formatDate(doc.uploadDate),
                                style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            SizedBox(
                              width: 48,
                              child: IconButton(
                                icon: const Icon(Icons.more_vert, color: AppColors.textSecondary),
                                onPressed: () => _showOptionsSheet(doc),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
