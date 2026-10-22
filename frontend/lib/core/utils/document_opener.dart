import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/api_client.dart';
import '../api/api_error.dart';
import '../theme/app_colors.dart';
import '../utils/secure_file_actions.dart';
import '../../shared/widgets/error_snackbar.dart';
import '../../shared/models/document_model.dart';

/// Owner-side document opening.
///
/// Opens via a short-lived signed URL (previous method) for plaintext
/// documents; end-to-end encrypted files are decrypted in this device's
/// memory and previewed in-app (a signed URL would only serve ciphertext).
/// Password-protected files verify through /unlock first.
class DocumentOpener {
  static Future<void> open(BuildContext context, DocumentModel doc) async {
    final isProtected = doc.isPasswordProtected ?? false;

    if (isProtected) {
      _unlockAndOpenDocument(context, doc);
    } else if (doc.isEncrypted) {
      // End-to-end encrypted: fetch ciphertext, decrypt locally, preview.
      await SecureFileActions.openEncryptedOwner(context, doc);
    } else {
      _openDirectly(context, doc);
    }
  }

  static void _unlockAndOpenDocument(BuildContext context, DocumentModel doc) {
    String password = '';
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceDark,
        title: const Text('Enter Password'),
        content: TextField(
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Password', labelStyle: TextStyle(color: Colors.white54)),
          style: const TextStyle(color: Colors.white),
          onChanged: (val) => password = val,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel', style: TextStyle(color: Colors.white54))),
          ElevatedButton(
            onPressed: () async {
              final api = ApiClient();
              try {
                final response = await api.post('/documents/${doc.documentId}/unlock', data: {
                  'password': password,
                });
                if (!context.mounted) return;
                Navigator.pop(context);
                if (doc.isEncrypted) {
                  await SecureFileActions.openEncryptedOwner(context, doc);
                  return;
                }
                final signedUrl = response.data['signed_url'] as String;
                if (signedUrl.isNotEmpty) {
                  await launchUrl(Uri.parse(signedUrl), mode: LaunchMode.externalApplication);
                }
              } catch (e) {
                if (context.mounted) {
                  showTimedSnackBar(context, 
                    SnackBar(content: Text(apiErrorMessage(e)), backgroundColor: AppColors.error),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
            child: const Text('Unlock', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  static Future<void> _openDirectly(BuildContext context, DocumentModel doc) async {
    if (context.mounted) {
      showTimedSnackBar(context, 
        const SnackBar(
          content: Row(
            children: [
              SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
              SizedBox(width: 12),
              Text('Opening file...'),
            ],
          ),
          duration: Duration(seconds: 2),
          backgroundColor: AppColors.primary,
        ),
      );
    }

    try {
      final api = ApiClient();
      final response = await api.get('/documents/${doc.documentId}/url');
      final signedUrl = response.data['signed_url'] as String;
      if (signedUrl.isNotEmpty) {
        await launchUrl(Uri.parse(signedUrl), mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        showTimedSnackBar(context, 
          SnackBar(content: Text('Failed to open file: ${apiErrorMessage(e)}'), backgroundColor: AppColors.error),
        );
      }
    }
  }
}
