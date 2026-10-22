import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:mime/mime.dart';
import 'package:share_plus/share_plus.dart';

import '../theme/app_colors.dart';
import '../../shared/widgets/error_snackbar.dart';
import 'in_app_preview.dart';

/// Non-web (mobile/desktop) implementation.
///
/// View: opens the built-in full-screen preview for PDFs/images/text —
/// everything renders inside the application, never an external browser.
/// Save: hands the bytes to the system share sheet (owner-side flows).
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
  final mime = lookupMimeType(fileName) ?? 'application/octet-stream';
  await Share.shareXFiles(
    [XFile.fromData(bytes, name: fileName, mimeType: mime)],
    text: fileName,
  );
}
