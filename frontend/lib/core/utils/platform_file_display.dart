// Platform-specific display/save of decrypted bytes.
//
// Conditional import: web builds get the blob-URL implementation,
// everything else gets the in-app viewer + share-sheet implementation.
// Neither implementation ever sends plaintext to the server.
export 'platform_file_display_io.dart'
    if (dart.library.html) 'platform_file_display_web.dart';
