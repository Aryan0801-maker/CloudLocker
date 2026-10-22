import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:digital_locker/core/crypto/encryption_service.dart';

void main() {
  test('owner encrypt -> decrypt round-trip', () async {
    final identity = await EncryptionService.createIdentity('Owner!Pass123');
    expect(identity['encryption_salt'], isNotEmpty);
    expect(identity['encryption_public_key'], isNotEmpty);
    expect(identity['encrypted_private_key'], isNotEmpty);
    expect(EncryptionService.isReady, isTrue);

    final plain = Uint8List.fromList(List<int>.generate(5000, (i) => i % 256));
    final enc = await EncryptionService.encryptFile(plain);

    // Ciphertext must be strictly larger than plaintext (nonce + GCM tag).
    expect(enc.bytes.length, plain.length + 12 + 16);
    // Ciphertext must not equal plaintext.
    expect(enc.bytes.sublist(12, 12 + plain.length), isNot(equals(plain)));

    final dec = await EncryptionService.decryptFile(enc.bytes, enc.wrappedKey);
    expect(dec, equals(plain));
  });

  test('wrong owner key cannot decrypt (tamper / wrong password)', () async {
    await EncryptionService.createIdentity('Owner!Pass123');
    final plain = Uint8List.fromList([1, 2, 3, 4, 5]);
    final enc = await EncryptionService.encryptFile(plain);

    // Corrupt one ciphertext byte -> GCM authentication must fail.
    final tampered = Uint8List.fromList(enc.bytes);
    tampered[15] ^= 0xFF;
    await expectLater(
      EncryptionService.decryptFile(tampered, enc.wrappedKey),
      throwsA(anything),
    );

    // A wrapped key from a different account must fail too.
    await EncryptionService.createIdentity('Other!Pass456');
    await expectLater(
      EncryptionService.decryptFile(enc.bytes, enc.wrappedKey),
      throwsA(anything),
    );
  });

  test('owner wraps key -> recipient (separate identity) decrypts', () async {
    // 1. Create the RECIPIENT identity first (saved, then overwritten).
    final recipient = await EncryptionService.createIdentity('Recipient!Pass1');

    // 2. Overwrite service state with the OWNER identity.
    await EncryptionService.createIdentity('Owner!Pass123');

    // 3. Owner encrypts a file at "upload time".
    final enc = await EncryptionService.encryptFile(
      Uint8List.fromList(utf8.encode('confidential shared document')),
    );

    // 4. Owner wraps the file key to the recipient's public key.
    final recipientKeyJson = await EncryptionService.wrapKeyForRecipient(
      ownerWrappedKeyB64: enc.wrappedKey,
      fileId: 'file-123',
      recipientPublicKeyB64: recipient['encryption_public_key']!,
    );
    final meta = jsonDecode(recipientKeyJson) as Map<String, dynamic>;
    expect(meta['v'], 1);
    expect(meta['o'], isNotEmpty);
    expect(meta['k'], isNotEmpty);

    // 5. Recipient "logs in" on this device: derive from THEIR password.
    final unlocked = await EncryptionService.unlock(
      password: 'Recipient!Pass1',
      saltB64: recipient['encryption_salt']!,
      encryptedPrivateB64: recipient['encrypted_private_key']!,
      publicKeyB64: recipient['encryption_public_key']!,
    );
    expect(unlocked, isTrue);

    // 6. Recipient decrypts the shared ciphertext.
    final dec = await EncryptionService.decryptSharedFile(
      ciphertext: enc.bytes,
      recipientKeyJson: recipientKeyJson,
      fileId: 'file-123',
    );
    expect(utf8.decode(dec), 'confidential shared document');

    // 7. The same key must NOT decrypt under a different file id
    //    (HKDF binds the wrapped key to the file).
    await expectLater(
      EncryptionService.decryptSharedFile(
        ciphertext: enc.bytes,
        recipientKeyJson: recipientKeyJson,
        fileId: 'file-WRONG',
      ),
      throwsA(anything),
    );
  });

  test('unlock fails gracefully with a wrong password', () async {
    final identity = await EncryptionService.createIdentity('Right!Pass1');
    final ok = await EncryptionService.unlock(
      password: 'WrongPass99!',
      saltB64: identity['encryption_salt']!,
      encryptedPrivateB64: identity['encrypted_private_key']!,
      publicKeyB64: identity['encryption_public_key']!,
    );
    expect(ok, isFalse);
    expect(EncryptionService.isReady, isFalse); // cleared, not half-loaded
  });

  test('clear() drops all key material', () async {
    await EncryptionService.createIdentity('Owner!Pass123');
    expect(EncryptionService.isReady, isTrue);
    EncryptionService.clear();
    expect(EncryptionService.isReady, isFalse);
    expect(EncryptionService.publicKeyB64, isNull);
  });
}
