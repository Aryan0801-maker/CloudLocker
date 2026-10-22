import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A file saved into the in-app Downloads library.
///
/// Bytes are held by the application itself — nothing is written to the
/// device's public storage and nothing leaves the app.
class InAppDownload {
  final String id;
  final String fileName;
  final Uint8List bytes;
  final DateTime downloadedAt;

  /// Origin of the file: a shared-file id or an owner-document id, so
  /// tapping the entry can reopen it in the browser with a fresh signed
  /// URL (the same way other files in the app open).
  final String? sharedFileId;
  final String? ownerDocumentId;

  /// Whether a signed URL can serve this file to a browser (plaintext
  /// files only — end-to-end ciphertext is meaningless outside the app).
  final bool openableExternally;

  const InAppDownload({
    required this.id,
    required this.fileName,
    required this.bytes,
    required this.downloadedAt,
    this.sharedFileId,
    this.ownerDocumentId,
    this.openableExternally = false,
  });

  int get sizeBytes => bytes.length;
}

class DownloadsNotifier extends StateNotifier<List<InAppDownload>> {
  DownloadsNotifier() : super(const []);

  /// Save a file into the library (newest first).
  InAppDownload add(
    Uint8List bytes,
    String fileName, {
    String? sharedFileId,
    String? ownerDocumentId,
    bool openableExternally = false,
  }) {
    final now = DateTime.now();
    final entry = InAppDownload(
      id: '${now.microsecondsSinceEpoch}-$fileName',
      fileName: fileName,
      bytes: bytes,
      downloadedAt: now,
      sharedFileId: sharedFileId,
      ownerDocumentId: ownerDocumentId,
      openableExternally: openableExternally,
    );
    state = [entry, ...state];
    return entry;
  }

  void remove(String id) {
    state = state.where((d) => d.id != id).toList();
  }

  void clear() {
    state = const [];
  }
}

final downloadsProvider =
    StateNotifierProvider<DownloadsNotifier, List<InAppDownload>>(
        (ref) => DownloadsNotifier());
