import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:digital_locker/features/downloads/providers/downloads_provider.dart';

void main() {
  test('downloads library starts empty', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(downloadsProvider), isEmpty);
  });

  test('add keeps newest first; remove and clear work', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(downloadsProvider.notifier);

    final first = Uint8List.fromList([1, 2, 3]);
    final second = Uint8List.fromList([9, 9]);

    notifier.add(first, 'one.pdf');
    notifier.add(
      second,
      'two.png',
      sharedFileId: 'file-42',
      openableExternally: true,
    );

    final items = container.read(downloadsProvider);
    expect(items.length, 2);
    expect(items.first.fileName, 'two.png');
    expect(items.first.bytes, second);
    // Origin metadata survives so the library can reopen files externally.
    expect(items.first.sharedFileId, 'file-42');
    expect(items.first.openableExternally, isTrue);
    expect(items.last.openableExternally, isFalse);
    expect(items.first.sizeBytes, 2);
    expect(items.last.fileName, 'one.pdf');
    expect(items.last.sizeBytes, 3);

    notifier.remove(items.first.id);
    expect(container.read(downloadsProvider).single.fileName, 'one.pdf');

    notifier.clear();
    expect(container.read(downloadsProvider), isEmpty);
  });
}
