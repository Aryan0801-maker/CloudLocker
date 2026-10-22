// Web-only implementation, reached via conditional import from
// platform_file_display.dart — dart:html never compiles on other platforms.
// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter

import 'dart:html' as html;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../../shared/widgets/error_snackbar.dart';
import 'in_app_preview.dart';

/// Web implementation.
///
/// View: renders the bytes with the shared in-app preview (PDF/image/text)
/// inside the Flutter app — never a new browser tab, never an external
/// window. Unsupported types get a clear in-app message.
/// Save (owner-side flows): classic anchor-download with the file name.
/// No plaintext ever leaves the browser.
Future<void> viewBytes(BuildContext context, Uint8List bytes, String fileName) async {
  if (supportsInAppPreview(fileName)) {
    await showInAppPreview(context, bytes, fileName);
    return;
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

Future<void> saveBytes(Uint8List bytes, String fileName) async {
  final blobUrl = _createBlobUrl(bytes, fileName);
  if (blobUrl == null) return;
  final anchor = html.AnchorElement(href: blobUrl)
    ..setAttribute('download', fileName)
    ..style.display = 'none';
  html.document.body?.children.add(anchor);
  anchor.click();
  anchor.remove();
  // Give the download a moment to start before releasing the blob.
  Future.delayed(const Duration(seconds: 10), () {
    html.Url.revokeObjectUrl(blobUrl);
  });
}

String? _createBlobUrl(Uint8List bytes, String fileName) {
  try {
    final blob = html.Blob([bytes], 'application/octet-stream');
    return html.Url.createObjectUrlFromBlob(blob);
  } catch (_) {
    return null;
  }
}
