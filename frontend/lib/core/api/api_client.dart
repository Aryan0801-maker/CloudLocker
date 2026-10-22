import 'dart:typed_data';

import 'package:dio/dio.dart';
import '../constants/app_constants.dart';
import '../storage/app_storage.dart';

class ApiClient {
  late final Dio _dio;
  final AppStorage _storage = AppStorage();

  /// Set by the app shell at startup: invoked when the session is no
  /// longer valid (401 on a non-auth endpoint) so the user is returned
  /// to the login screen instead of seeing raw error dumps.
  static void Function()? onSessionExpired;

  static final ApiClient _instance = ApiClient._internal();
  factory ApiClient() => _instance;

  ApiClient._internal() {
    _dio = Dio(BaseOptions(
      baseUrl: kBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 30),
    ));

    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await _storage.read(kTokenKey);
        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        return handler.next(options);
      },
      onError: (DioException e, handler) async {
        if (e.response?.statusCode == 401) {
          await _storage.delete(kTokenKey);
          // Auth endpoints use 401 for wrong credentials — only a 401 on
          // an authenticated call means the session itself expired.
          final path = e.requestOptions.path.toString();
          final isAuthCall = path.contains('/auth/');
          if (!isAuthCall) {
            onSessionExpired?.call();
          }
        }
        return handler.next(e);
      },
    ));
  }

  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) {
    return _dio.get(path, queryParameters: queryParameters);
  }

  /// Fetch a binary response (raw file bytes) without JSON decoding.
  Future<Uint8List> getBytes(String path, {Map<String, dynamic>? queryParameters}) async {
    final response = await _dio.get<List<int>>(
      path,
      queryParameters: queryParameters,
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(response.data ?? const <int>[]);
  }

  Future<Response> post(String path, {dynamic data}) {
    return _dio.post(path, data: data, options: Options(contentType: 'application/json'));
  }

  Future<Response> put(String path, {dynamic data}) {
    return _dio.put(path, data: data, options: Options(contentType: 'application/json'));
  }

  Future<Response> patch(String path, {dynamic data}) {
    return _dio.patch(path, data: data, options: Options(contentType: 'application/json'));
  }

  Future<Response> delete(String path, {dynamic data}) {
    return _dio.delete(path, data: data, options: Options(contentType: 'application/json'));
  }

  Future<Response> uploadFile(String path, FormData data, {ProgressCallback? onSendProgress}) {
    return _dio.post(
      path,
      data: data,
      onSendProgress: onSendProgress,
      options: Options(contentType: 'multipart/form-data'),
    );
  }
}
