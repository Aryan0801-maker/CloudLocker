import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Web-safe key-value storage.
/// In-memory store (session-scoped).
class AppStorage {
  static final AppStorage _instance = AppStorage._();
  factory AppStorage() => _instance;
  AppStorage._();

  final Map<String, String> _store = {};

  Future<String?> read(String key) async {
    return _store[key];
  }

  Future<void> write(String key, String value) async {
    _store[key] = value;
  }

  Future<void> delete(String key) async {
    _store.remove(key);
  }

  Future<void> deleteAll() async {
    _store.clear();
  }
}

final appStorageProvider = Provider<AppStorage>((ref) => AppStorage());
