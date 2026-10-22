import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import '../theme/app_colors.dart';
import '../../shared/widgets/error_snackbar.dart';

/// File extensions the built-in viewer can render inside the application.
const Set<String> _imageExts = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'};
const Set<String> _textExts = {
  'txt', 'log', 'csv', 'json', 'md', 'xml', 'html',
  'dart', 'py', 'js', 'yaml', 'yml',
};

String _extension(String fileName) {
  final i = fileName.lastIndexOf('.');
  return i == -1 ? '' : fileName.substring(i + 1).toLowerCase();
}

/// Whether [showInAppPreview] can render this file type.
bool supportsInAppPreview(String fileName) {
  final ext = _extension(fileName);
  return ext == 'pdf' || _imageExts.contains(ext) || _textExts.contains(ext);
}

/// Renders [bytes] inside the application — a full-screen route with the
/// app's own chrome. Used by every platform (mobile, desktop, web), so a
/// file never opens in an external browser or a new tab.
///
/// Returns without opening anything (and shows a clear snackbar) for
/// unsupported types; callers can pre-check with [supportsInAppPreview].
Future<void> showInAppPreview(BuildContext context, Uint8List bytes, String fileName) async {
  final ext = _extension(fileName);

  if (_imageExts.contains(ext)) {
    await _showFullScreen(
      context,
      fileName,
      InteractiveViewer(
        minScale: 0.5,
        maxScale: 4,
        child: Center(child: Image.memory(bytes, fit: BoxFit.contain)),
      ),
    );
    return;
  }

  if (ext == 'pdf') {
    await _showFullScreen(context, fileName, SfPdfViewer.memory(bytes));
    return;
  }

  if (_textExts.contains(ext)) {
    String text;
    try {
      text = utf8.decode(bytes);
    } catch (_) {
      text = '';
    }
    if (text.isNotEmpty && text.length < 2 * 1024 * 1024) {
      await _showFullScreen(
        context,
        fileName,
        SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: SelectableText(
            text,
            style: const TextStyle(color: Colors.white, fontSize: 13, fontFamily: 'monospace'),
          ),
        ),
      );
      return;
    }
  }

  if (context.mounted) {
    showTimedSnackBar(
      context,
      const SnackBar(
        content: Text('No in-app preview for this file type.'),
        backgroundColor: AppColors.primary,
      ),
    );
  }
}

Future<void> _showFullScreen(BuildContext context, String title, Widget child) async {
  await Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => Scaffold(
        backgroundColor: AppColors.backgroundDark,
        appBar: AppBar(
          backgroundColor: AppColors.surfaceDark,
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        body: child,
      ),
    ),
  );
}
