import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/api/api_client.dart';
import '../../../core/crypto/encryption_service.dart';
import '../../../core/storage/app_storage.dart';
import '../../../shared/models/user_model.dart';
import '../../dashboard/providers/dashboard_provider.dart';
import '../../documents/providers/documents_provider.dart';
import '../../folders/providers/folders_provider.dart';
import '../../notifications/providers/notifications_provider.dart';
import '../../sharing/providers/sharing_provider.dart';

enum AuthStatus { initial, loading, authenticated, unauthenticated, otpRequired }

class AuthState {
  final AuthStatus status;
  final UserModel? user;
  final String? error;
  final String? otpEmail;

  AuthState({
    this.status = AuthStatus.initial,
    this.user,
    this.error,
    this.otpEmail,
  });

  AuthState copyWith({
    AuthStatus? status,
    UserModel? user,
    String? error,
    String? otpEmail,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: user ?? this.user,
      error: error,
      otpEmail: otpEmail ?? this.otpEmail,
    );
  }
}

class AuthNotifier extends StateNotifier<AuthState> {
  final ApiClient _api = ApiClient();
  final AppStorage _storage = AppStorage();
  final Ref ref;

  AuthNotifier(this.ref) : super(AuthState()) {
    checkAuthStatus();
  }

  Future<void> checkAuthStatus() async {
    state = state.copyWith(status: AuthStatus.loading);
    try {
      final token = await _storage.read(kTokenKey);
      final name = await _storage.read(kUserNameKey);
      final email = await _storage.read(kUserEmailKey);
      final userId = await _storage.read(kUserIdKey);

      if (token != null && token.isNotEmpty && email != null) {
        state = state.copyWith(
          status: AuthStatus.authenticated,
          user: UserModel(
            userId: userId ?? '',
            name: name ?? '',
            email: email,
            createdAt: DateTime.now(),
          ),
        );
      } else {
        state = state.copyWith(status: AuthStatus.unauthenticated);
      }
    } catch (_) {
      state = state.copyWith(status: AuthStatus.unauthenticated);
    }
  }

  Future<void> login(String email, String password) async {
    state = state.copyWith(status: AuthStatus.loading, error: null);
    try {
      final response = await _api.post('/auth/login', data: {
        'email': email,
        'password': password,
      });

      final data = response.data;
      final token = data['access_token'] as String;
      final name = data['name'] as String;
      final userId = data['user_id'] as String;

      await _storage.write(kTokenKey, token);
      await _storage.write(kUserIdKey, userId);
      await _storage.write(kUserEmailKey, email);
      await _storage.write(kUserNameKey, name);

      // End-to-end encryption: derive this session's keys from the password.
      await _setupE2eAfterLogin(password, data);

      state = state.copyWith(
        status: AuthStatus.authenticated,
        user: UserModel(
          userId: userId,
          name: name,
          email: email,
          createdAt: DateTime.now(),
        ),
      );
    } on DioException catch (e) {
      final msg = e.response?.data?['detail'] ?? 'Login failed. Check your credentials.';
      state = state.copyWith(status: AuthStatus.unauthenticated, error: msg.toString());
    } catch (e) {
      state = state.copyWith(status: AuthStatus.unauthenticated, error: 'Unexpected error: $e');
    }
  }

  /// Bring end-to-end encryption online for this session.
  ///
  /// * server disabled/missing migration -> flag off, everything behaves
  ///   exactly like before (plaintext uploads).
  /// * server enabled + identity present  -> derive master key from password.
  /// * server enabled + no identity       -> provision one (new/legacy account).
  /// * stored private key won't unwrap    -> password was reset; provision a
  ///   fresh identity so new files keep working (old files stay locked —
  ///   inherent to password-derived end-to-end keys).
  ///
  /// Any failure degrades gracefully to flag-off instead of blocking login.
  Future<void> _setupE2eAfterLogin(String password, Map<String, dynamic> data) async {
    final enabled = data['e2e_enabled'] == true;
    if (!enabled) {
      EncryptionService.clear();
      await _storage.write(kE2eEnabledKey, '0');
      return;
    }

    final salt = data['encryption_salt'] as String?;
    final encPrivate = data['encrypted_private_key'] as String?;
    final publicKey = data['encryption_public_key'] as String?;

    var ready = false;
    if (salt != null && salt.isNotEmpty && encPrivate != null && publicKey != null) {
      ready = await EncryptionService.unlock(
        password: password,
        saltB64: salt,
        encryptedPrivateB64: encPrivate,
        publicKeyB64: publicKey,
      );
    }

    if (!ready) {
      // First login after migration, or password was reset: create a new
      // identity and store it on the server.
      try {
        final identity = await EncryptionService.createIdentity(password);
        await _api.put('/auth/encryption-keys', data: identity);
        ready = true;
      } catch (_) {
        ready = false;
      }
    }

    if (ready) {
      await _storage.write(kE2eEnabledKey, '1');
    } else {
      EncryptionService.clear();
      await _storage.write(kE2eEnabledKey, '0');
    }
  }

  Future<void> verifyOtp(String otpCode) async {
    state = state.copyWith(status: AuthStatus.loading, error: null);
    try {
      final response = await _api.post('/auth/verify-otp', data: {
        'email': state.otpEmail,
        'otp_code': otpCode,
      });

      final data = response.data;
      final token = data['access_token'] as String;
      final email = data['email'] as String;
      final name = data['name'] as String;
      final userId = data['user_id'] as String;

      await _storage.write(kTokenKey, token);
      await _storage.write(kUserIdKey, userId);
      await _storage.write(kUserEmailKey, email);
      await _storage.write(kUserNameKey, name);

      state = state.copyWith(
        status: AuthStatus.authenticated,
        user: UserModel(
          userId: userId,
          name: name,
          email: email,
          createdAt: DateTime.now(),
        ),
      );
    } on DioException catch (e) {
      final msg = e.response?.data?['detail'] ?? 'OTP verification failed.';
      state = state.copyWith(status: AuthStatus.otpRequired, error: msg.toString());
    } catch (e) {
      state = state.copyWith(status: AuthStatus.otpRequired, error: 'Unexpected error: $e');
    }
  }

  Future<void> resendOtp() async {
    try {
      final res = await _api.post('/auth/resend-otp', data: {
        'email': state.otpEmail,
      });
      final sent = res.data['otp_sent'] != false;
      state = state.copyWith(
        error: sent
            ? null
            : (res.data['email_error']?.toString() ??
                'OTP email could not be sent. Check the backend RESEND_* settings.'),
      );
    } catch (e) {
      String? detail;
      if (e is DioException) {
        final body = e.response?.data;
        if (body is Map && body['detail'] != null) {
          detail = body['detail'].toString();
        }
      }
      state = state.copyWith(
        error: detail ?? 'Failed to resend OTP. Please try again.',
      );
    }
  }

  Future<void> register(String name, String email, String password, String? phone) async {
    state = state.copyWith(status: AuthStatus.loading, error: null);
    try {
      // Pre-generate this account's encryption identity client-side. The
      // server stores it blindly; only this device can ever derive the key
      // that unwraps it (from the password entered here).
      Map<String, String>? identity;
      try {
        identity = await EncryptionService.createIdentity(password);
      } catch (_) {
        identity = null;
      }

      final response = await _api.post('/auth/register', data: {
        'name': name,
        'email': email,
        'password': password,
        if (phone != null && phone.isNotEmpty) 'phone': phone,
        if (identity != null) ...identity,
      });
      
      final data = response.data;

      // Keep the identity only when the server confirmed E2E support.
      if (identity != null && data['e2e_enabled'] == true) {
        await _storage.write(kE2eEnabledKey, '1');
      } else {
        EncryptionService.clear();
        await _storage.write(kE2eEnabledKey, '0');
      }

      state = state.copyWith(
        status: AuthStatus.otpRequired,
        otpEmail: data['email'] as String? ?? email,
        error: data['otp_sent'] == false
            ? (data['email_error']?.toString() ??
                'OTP email could not be sent. Check the backend RESEND_* settings.')
            : null,
      );
    } on DioException catch (e) {
      final msg = e.response?.data?['detail'] ?? 'Registration failed.';
      state = state.copyWith(status: AuthStatus.unauthenticated, error: msg.toString());
    } catch (e) {
      state = state.copyWith(status: AuthStatus.unauthenticated, error: 'Unexpected error: $e');
    }
  }

  Future<bool> forgotPassword(String email) async {
    try {
      final res = await _api.post('/auth/forgot-password', data: {'email': email});
      // The backend deliberately keeps this response generic, but reports
      // delivery failures for registered emails so we can warn the user.
      return res.data['otp_sent'] != false;
    } catch (e) {
      return false;
    }
  }

  Future<bool> resetPassword(String email, String otp, String newPassword) async {
    try {
      await _api.post('/auth/reset-password', data: {
        'email': email,
        'otp_code': otp,
        'new_password': newPassword
      });
      return true;
    } catch (e) {
      if (e is DioException) {
        throw Exception(e.response?.data?['detail'] ?? 'Reset failed');
      }
      throw Exception('Unexpected error');
    }
  }

  Future<void> logout() async {
    state = state.copyWith(status: AuthStatus.loading);
    EncryptionService.clear();
    await _storage.deleteAll();
    state = state.copyWith(status: AuthStatus.unauthenticated, user: null, otpEmail: null);
    
    // Invalidate all data providers to prevent cross-account data leaks
    ref.invalidate(dashboardStatsProvider);
    ref.invalidate(documentsProvider);
    ref.invalidate(foldersProvider);
    ref.invalidate(sharedByMeProvider);
    ref.invalidate(sharedWithMeProvider);
    ref.invalidate(notificationsProvider);
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref);
});
