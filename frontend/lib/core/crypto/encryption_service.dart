import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// End-to-end file encryption (AES-256-GCM).
///
/// Key hierarchy — all of it lives ONLY in the client process:
///
///   masterKey   = PBKDF2-HMAC-SHA256(password, encryptionSalt, 100k)
///                 (re-derived at every login; never stored, never sent)
///   fileKey     = random 32 bytes, unique per document
///   file bytes  = AES-256-GCM(fileKey)          -> stored in Supabase Storage
///   owner wrap  = AES-256-GCM(masterKey, fileKey)  -> documents.wrapped_key
///   share wrap  = AES-256-GCM(HKDF(X25519(ownerPriv, recipientPub), fileId),
///                             fileKey)          -> file_shares.recipient_key
///
/// The server only ever holds ciphertext, a salt, an X25519 public key, and
/// key material wrapped with keys it cannot derive. It never sees the
/// password, the master key, or any plaintext file bytes.
///
/// Serialized blob layout (binary, base64-encoded): nonce(12) || ciphertext || tag(16)
class EncryptionService {
  EncryptionService._();

  static const int _pbkdf2Iterations = 100000;
  static const int _nonceLength = 12;
  static const int _tagLength = 16;
  static const int _keyLength = 32;

  static Uint8List? _masterKey;
  static Uint8List? _privateSeed; // X25519 private key seed (32 bytes)
  static String? _publicKeyB64;

  // ---------------------------------------------------------------
  // State
  // ---------------------------------------------------------------

  /// True when this session can encrypt/decrypt (keys derived in-memory).
  static bool get isReady => _masterKey != null && _privateSeed != null;

  /// This user's X25519 public key (base64), if available.
  static String? get publicKeyB64 => _publicKeyB64;

  /// Drop every key from memory (called on logout).
  static void clear() {
    _masterKey = null;
    _privateSeed = null;
    _publicKeyB64 = null;
  }

  // ---------------------------------------------------------------
  // Identity lifecycle
  // ---------------------------------------------------------------

  /// Register flow: create a brand-new encryption identity from the signup
  /// password. Returns the three fields to send with the register request.
  static Future<Map<String, String>> createIdentity(String password) async {
    final salt = _randomBytes(16);
    _masterKey = await _deriveMasterKey(password, salt);

    final x = X25519();
    final keyPair = await x.newKeyPair();
    _privateSeed = Uint8List.fromList(await keyPair.extractPrivateKeyBytes());
    final publicKey = await keyPair.extractPublicKey();
    _publicKeyB64 = _base64(publicKey.bytes);

    final wrappedPrivate = await _aesEncrypt(_masterKey!, _privateSeed!);
    return {
      'encryption_salt': _base64(salt),
      'encryption_public_key': _publicKeyB64!,
      'encrypted_private_key': _base64(wrappedPrivate),
    };
  }

  /// Login flow: re-derive the master key from this device's password and
  /// unwrap the private key returned by the server.
  /// Returns false when the stored private key cannot be unwrapped (this
  /// happens after a password reset — the caller should re-provision a
  /// fresh identity instead of failing).
  static Future<bool> unlock({
    required String password,
    required String saltB64,
    required String encryptedPrivateB64,
    required String publicKeyB64,
  }) async {
    try {
      final master = await _deriveMasterKey(password, _base64Decode(saltB64));
      final seed = await _aesDecrypt(master, _base64Decode(encryptedPrivateB64));
      if (seed.length != 32) return false;
      _masterKey = master;
      _privateSeed = seed;
      _publicKeyB64 = publicKeyB64;
      return true;
    } catch (_) {
      clear();
      return false;
    }
  }

  // ---------------------------------------------------------------
  // File encryption (owner, at upload time)
  // ---------------------------------------------------------------

  /// Encrypt file bytes with a fresh random file key and wrap that key
  /// with the master key. Returns ciphertext + the owner-wrapped key.
  static Future<EncryptedFile> encryptFile(Uint8List plainBytes) async {
    final master = _masterKey;
    if (master == null) {
      throw StateError('Encryption keys are not ready');
    }
    final fileKey = _randomBytes(_keyLength);
    final ciphertext = await _aesEncrypt(fileKey, plainBytes);
    final wrapped = await _aesEncrypt(master, fileKey);
    return EncryptedFile(bytes: ciphertext, wrappedKey: _base64(wrapped));
  }

  /// Decrypt file bytes using the owner-wrapped key from documents.wrapped_key.
  static Future<Uint8List> decryptFile(Uint8List ciphertext, String wrappedKeyB64) async {
    final master = _masterKey;
    if (master == null) {
      throw StateError('Encryption keys are not ready');
    }
    final fileKey = await _aesDecrypt(master, _base64Decode(wrappedKeyB64));
    return _aesDecrypt(fileKey, ciphertext);
  }

  // ---------------------------------------------------------------
  // Sharing (owner wraps the file key for a recipient)
  // ---------------------------------------------------------------

  /// Wrap this file's key to a recipient's X25519 public key.
  /// Returns the JSON string stored in file_shares.recipient_key:
  /// {"v":1,"o":"<owner public key b64>","k":"<wrapped key b64>"}
  static Future<String> wrapKeyForRecipient({
    required String ownerWrappedKeyB64,
    required String fileId,
    required String recipientPublicKeyB64,
  }) async {
    final master = _masterKey;
    final seed = _privateSeed;
    if (master == null || seed == null) {
      throw StateError('Encryption keys are not ready');
    }
    final fileKey = await _aesDecrypt(master, _base64Decode(ownerWrappedKeyB64));
    final shareKey = await _deriveShareKey(
      privateKeySeed: seed,
      remotePublicKeyB64: recipientPublicKeyB64,
      fileId: fileId,
    );
    final wrapped = await _aesEncrypt(shareKey, fileKey);
    return jsonEncode({
      'v': 1,
      'o': _publicKeyB64,
      'k': _base64(wrapped),
    });
  }

  // ---------------------------------------------------------------
  // Decryption (recipient, on shared files)
  // ---------------------------------------------------------------

  /// Decrypt a shared file using the per-recipient key from
  /// file_shares.recipient_key (ECDH with the owner's public key inside it).
  static Future<Uint8List> decryptSharedFile({
    required Uint8List ciphertext,
    required String recipientKeyJson,
    required String fileId,
  }) async {
    final seed = _privateSeed;
    if (seed == null) {
      throw StateError('Encryption keys are not ready');
    }
    final Map<String, dynamic> meta;
    try {
      meta = jsonDecode(recipientKeyJson) as Map<String, dynamic>;
    } catch (_) {
      throw const FormatException('Invalid recipient key');
    }
    final ownerPublicKey = meta['o'] as String?;
    final wrappedKey = meta['k'] as String?;
    if (ownerPublicKey == null || wrappedKey == null) {
      throw const FormatException('Incomplete recipient key');
    }

    final shareKey = await _deriveShareKey(
      privateKeySeed: seed,
      remotePublicKeyB64: ownerPublicKey,
      fileId: fileId,
    );
    final fileKey = await _aesDecrypt(shareKey, _base64Decode(wrappedKey));
    return _aesDecrypt(fileKey, ciphertext);
  }

  // ---------------------------------------------------------------
  // Primitives
  // ---------------------------------------------------------------

  static Future<Uint8List> _deriveMasterKey(String password, List<int> salt) async {
    final kdf = Pbkdf2.hmacSha256(
      iterations: _pbkdf2Iterations,
      bits: _keyLength * 8,
    );
    final secretKey = await kdf.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );
    return Uint8List.fromList(await secretKey.extractBytes());
  }

  static Future<Uint8List> _deriveShareKey({
    required Uint8List privateKeySeed,
    required String remotePublicKeyB64,
    required String fileId,
  }) async {
    final x = X25519();
    final myKeyPair = await x.newKeyPairFromSeed(privateKeySeed);
    final remote = SimplePublicKey(
      _base64Decode(remotePublicKeyB64),
      type: KeyPairType.x25519,
    );
    final sharedSecret = await x.sharedSecretKey(
      keyPair: myKeyPair,
      remotePublicKey: remote,
    );
    final sharedBytes = await sharedSecret.extractBytes();

    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: _keyLength);
    final derived = await hkdf.deriveKey(
      secretKey: SecretKey(sharedBytes),
      info: utf8.encode('cloudlocker-e2e-share:v1:$fileId'),
    );
    return Uint8List.fromList(await derived.extractBytes());
  }

  /// AES-256-GCM: returns nonce(12) || ciphertext || tag(16).
  static Future<Uint8List> _aesEncrypt(Uint8List key, Uint8List plaintext) async {
    final aes = AesGcm.with256bits();
    final box = await aes.encrypt(plaintext, secretKey: SecretKey(key));
    final out = Uint8List(_nonceLength + box.cipherText.length + box.mac.bytes.length);
    out.setAll(0, box.nonce);
    out.setAll(_nonceLength, box.cipherText);
    out.setAll(_nonceLength + box.cipherText.length, box.mac.bytes);
    return out;
  }

  /// Inverse of [_aesEncrypt]. Throws [ArgumentError] on tampering/wrong key.
  static Future<Uint8List> _aesDecrypt(Uint8List key, Uint8List data) async {
    if (data.length < _nonceLength + _tagLength) {
      throw ArgumentError('Ciphertext is too short');
    }
    final aes = AesGcm.with256bits();
    final nonce = data.sublist(0, _nonceLength);
    final ciphertext = data.sublist(_nonceLength, data.length - _tagLength);
    final tag = data.sublist(data.length - _tagLength);
    final box = SecretBox(ciphertext, nonce: nonce, mac: Mac(tag));
    final plain = await aes.decrypt(box, secretKey: SecretKey(key));
    return Uint8List.fromList(plain);
  }

  static Uint8List _randomBytes(int length) {
    final rng = Random.secure();
    return Uint8List.fromList(List<int>.generate(length, (_) => rng.nextInt(256)));
  }

  static String _base64(List<int> bytes) => base64Encode(bytes);

  static Uint8List _base64Decode(String value) {
    try {
      return base64Decode(value);
    } catch (_) {
      throw const FormatException('Invalid base64 key material');
    }
  }
}

/// Result of encrypting one file at upload time.
class EncryptedFile {
  final Uint8List bytes;
  final String wrappedKey;

  const EncryptedFile({required this.bytes, required this.wrappedKey});
}
