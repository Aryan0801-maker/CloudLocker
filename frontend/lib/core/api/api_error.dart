import 'dart:convert';

import 'package:dio/dio.dart';

/// Central, human-readable translation of API failures.
///
/// Every user-facing error message goes through this so users never see
/// raw DioException dumps like "DioException [bad response]: ...".
String apiErrorMessage(Object e) {
  if (e is DioException) {
    final status = e.response?.statusCode;
    dynamic data = e.response?.data;
    // Binary response types deliver error bodies as bytes.
    if (data is List<int>) {
      try {
        data = jsonDecode(utf8.decode(data));
      } catch (_) {
        data = null;
      }
    }
    if (data is Map && data['detail'] is String && (data['detail'] as String).isNotEmpty) {
      return data['detail'] as String;
    }

    switch (status) {
      case 401:
        return 'Your session has expired. Please sign in again.';
      case 403:
        return 'You do not have access to this file.';
      case 404:
        return 'This file no longer exists.';
      case 429:
        return 'Too many attempts. Please wait a moment and try again.';
      default:
        if (status != null) return 'Request failed (HTTP $status).';
        return e.message ?? 'Network error — check your connection.';
    }
  }
  return '$e';
}
