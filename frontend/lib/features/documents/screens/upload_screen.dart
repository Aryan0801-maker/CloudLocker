import 'package:flutter/material.dart';
import '../../../core/api/api_error.dart';
import '../../../shared/widgets/error_snackbar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:dio/dio.dart';
import '../../../core/theme/app_colors.dart';
import '../../folders/providers/folders_provider.dart';
import '../../../shared/widgets/app_button.dart';
import '../providers/documents_provider.dart';
import '../../dashboard/providers/dashboard_provider.dart';

class UploadScreen extends ConsumerStatefulWidget {
  final String? folderId;
  const UploadScreen({super.key, this.folderId});

  @override
  ConsumerState<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends ConsumerState<UploadScreen> {
  PlatformFile? _selectedFile;
  final _descriptionController = TextEditingController();
  bool _isUploading = false;

  Future<void> _pickFile() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      withData: true,
    );

    if (result != null && result.files.isNotEmpty) {
      setState(() {
        _selectedFile = result.files.first;
      });
    }
  }

  void _upload() async {
    if (_selectedFile == null) return;

    setState(() => _isUploading = true);

    try {
      await ref.read(documentsProvider.notifier).uploadDocument(
        _selectedFile!,
        widget.folderId,
        _descriptionController.text,
      );

      // Refresh dashboard stats provider so recent docs update immediately
      ref.invalidate(dashboardStatsProvider);
      // If uploading to a folder, refresh folder documents
      if (widget.folderId != null) {
        ref.invalidate(folderDetailDocumentsProvider(widget.folderId!));
      }

      if (mounted) {
        setState(() => _isUploading = false);
        showTimedSnackBar(context, 
          const SnackBar(content: Text('Upload successful'), backgroundColor: AppColors.success),
        );
        context.pop();
      }
    } on DioException catch (e) {
      if (mounted) {
        setState(() => _isUploading = false);
        final msg = e.response?.data?['detail'] ?? 'Upload failed';
        showTimedSnackBar(context, 
          SnackBar(content: Text(msg.toString()), backgroundColor: AppColors.error),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploading = false);
        showTimedSnackBar(context, 
          SnackBar(content: Text('Error: ${apiErrorMessage(e)}'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Upload Document')),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              onTap: _pickFile,
              child: Container(
                height: 200,
                decoration: BoxDecoration(
                  color: AppColors.cardDark,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.5),
                    style: BorderStyle.solid,
                    width: 2,
                  ),
                ),
                child: _selectedFile == null
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.upload_file, size: 64, color: AppColors.primary),
                          const SizedBox(height: 16),
                          Text(
                            'Tap to select a file',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ).animate().fadeIn()
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.check_circle, size: 64, color: AppColors.success),
                          const SizedBox(height: 16),
                          Text(
                            _selectedFile!.name,
                            style: Theme.of(context).textTheme.titleMedium,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${(_selectedFile!.size / 1024).toStringAsFixed(1)} KB',
                            style: const TextStyle(color: AppColors.textSecondary),
                          ),
                        ],
                      ).animate().scale(),
              ),
            ),
            const SizedBox(height: 32),
            TextField(
              controller: _descriptionController,
              decoration: const InputDecoration(
                labelText: 'Description (Optional)',
                alignLabelWithHint: true,
              ),
              maxLines: 3,
            ).animate().fadeIn(delay: 200.ms),
            const SizedBox(height: 32),
            if (_isUploading)
              const Column(
                children: [
                  LinearProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Uploading...', style: TextStyle(color: AppColors.primary)),
                ],
              )
            else
              AppButton.primary(
                text: 'Upload',
                icon: Icons.cloud_upload,
                onPressed: _selectedFile == null ? null : _upload,
              ).animate().fadeIn(delay: 400.ms),
          ],
        ),
      ),
    );
  }
}
