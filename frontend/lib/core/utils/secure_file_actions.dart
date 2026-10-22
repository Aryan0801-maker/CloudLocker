import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/api_error.dart';
import '../theme/app_colors.dart';
import '../../features/downloads/providers/downloads_provider.dart';
import '../../shared/models/document_model.dart';
import '../../shared/widgets/error_snackbar.dart';
import '../crypto/encryption_service.dart';
import 'platform_file_display.dart';

/// Owner-side open/download flows that understand end-to-end encryption.
///
/// Every file — legacy plaintext or E2E-encrypted — is fetched as bytes
/// through the authenticated API and handled inside the application:
/// rendered by the built-in viewer, or saved to the in-app Downloads
/// library. Nothing opens in an external browser or tab.
class SecureFileActions {
  SecureFileActions._();

  static void _message(
    BuildContext ctx,
    String text, {
    Color color = AppColors.primary,
    int seconds = 2,
  }) {
    if (!ctx.mounted) return;
    ScaffoldMessenger.of(ctx).hideCurrentSnackBar();
    showTimedSnackBar(ctx, SnackBar(
      content: Text(text),
      backgroundColor: color,
      duration: Duration(seconds: seconds),
    ));
  }

  static bool get _keysReady => EncryptionService.isReady;

  /// Fetch an owner document's bytes. Encrypted files are decrypted
  /// in-memory with the owner's keys; legacy files pass through as-is.
  static Future<Uint8List> _ownerBytes(DocumentModel doc) async {
    final api = ApiClient();
    final raw = await api.getBytes('/documents/${doc.documentId}/raw');
    if (doc.isEncrypted) {
      final wrapped = doc.wrappedKey;
      if (!_keysReady) {
        throw Exception('Encryption keys not ready — sign out and sign in again.');
      }
      if (wrapped == null || wrapped.isEmpty) {
        throw Exception('Missing file key for this document.');
      }
      return EncryptionService.decryptFile(raw, wrapped);
    }
    return Uint8List.fromList(raw);
  }

  /// Owner: open a document in the in-app viewer (decrypts E2E files first).
  static Future<void> openOwner(BuildContext context, DocumentModel doc) async {
    if (doc.isEncrypted && !_keysReady) {
      _message(context, 'Encryption keys not ready — sign out and sign in again.',
          color: AppColors.error);
      return;
    }

    _message(context, doc.isEncrypted ? 'Decrypting file...' : 'Opening file...');
    try {
      final bytes = await _ownerBytes(doc);
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        await viewBytes(context, bytes, doc.fileName);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        // On 401 the ApiClient interceptor already triggers session-expired
        // redirect — just show a friendly nudge rather than a scary error.
        if (e is DioException && e.response?.statusCode == 401) {
          _message(context, 'Session expired — please sign in again.',
              color: AppColors.error, seconds: 3);
        } else {
          _message(context, 'Cannot open file: ${apiErrorMessage(e)}',
              color: AppColors.error, seconds: 4);
        }
      }
    }
  }

  /// Backwards-compatible alias used by existing call sites.
  static Future<void> openEncryptedOwner(BuildContext context, DocumentModel doc) =>
      openOwner(context, doc);

  /// Owner: download a document into the in-app Downloads library.
  /// Encrypted files are decrypted in-memory first.
  static Future<void> downloadOwner(
    BuildContext context,
    DocumentModel doc, {
    String? successNote,
  }) async {
    if (doc.isEncrypted && !_keysReady) {
      _message(context, 'Encryption keys not ready — sign out and sign in again.',
          color: AppColors.error);
      return;
    }

    _message(context, doc.isEncrypted ? 'Decrypting & saving file...' : 'Preparing download...');
    try {
      final bytes = await _ownerBytes(doc);
      // Saved inside the application's own Downloads library — the file
      // never leaves the app or the device's public storage.
      final container = ProviderScope.containerOf(context, listen: false);
      container.read(downloadsProvider.notifier).add(
            bytes,
            doc.fileName,
            ownerDocumentId: doc.documentId,
            openableExternally: !doc.isEncrypted,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        _message(
          context,
          successNote ?? (doc.isEncrypted ? 'Decrypted file saved to Downloads' : 'File saved to Downloads'),
          color: AppColors.success,
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        _message(context, 'Download failed: ${apiErrorMessage(e)}',
            color: AppColors.error, seconds: 4);
      }
    }
  }

  /// Owner: watermarked download.
  /// * Legacy files: server embeds the invisible watermark (unchanged).
  /// * E2E files: watermarking would require server-side plaintext (impossible
  ///   by design), so the file is decrypted and saved locally instead.
  static Future<void> downloadOwnerWatermarked(BuildContext context, DocumentModel doc) async {
    if (doc.isEncrypted) {
      await downloadOwner(
        context,
        doc,
        successNote: 'Decrypted file saved to Downloads — watermarking applies to regular files',
      );
      return;
    }

    _message(context, 'Generating watermarked download...');
    try {
      final api = ApiClient();
      final bytes = await api.getBytes('/files/${doc.documentId}/download-watermarked');
      final container = ProviderScope.containerOf(context, listen: false);
      container.read(downloadsProvider.notifier).add(
            bytes,
            doc.fileName,
            ownerDocumentId: doc.documentId,
            openableExternally: true,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        _message(context, 'Watermarked file saved to Downloads', color: AppColors.success);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        _message(context, 'Could not generate watermarked download: ${apiErrorMessage(e)}',
            color: AppColors.error, seconds: 4);
      }
    }
  }
}
