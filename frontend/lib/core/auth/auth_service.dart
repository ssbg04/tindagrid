import 'dart:convert';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_facebook_auth/flutter_facebook_auth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:local_auth/local_auth.dart';
import '../constants/api_constants.dart';
import 'auth_models.dart';

class AuthService {
  final http.Client _client;
  final FlutterSecureStorage _storage;
  final LocalAuthentication _localAuth;
  final String baseUrl;

  AuthService({
    http.Client? client,
    FlutterSecureStorage? storage,
    LocalAuthentication? localAuth,
    String? baseUrl,
  })  : _client = client ?? http.Client(),
        _storage = storage ?? const FlutterSecureStorage(),
        _localAuth = localAuth ?? LocalAuthentication(),
        baseUrl = baseUrl ?? ApiConstants.defaultBaseUrl;

  static const _keyAccessToken = 'tg_access_token';
  static const _keyRefreshToken = 'tg_refresh_token';
  static const _keyMerchant = 'tg_merchant_user';
  static const _keyStore = 'tg_store_info';

  /// Register a new merchant with Phone and 4-6 digit Store PIN
  Future<AuthState> register({
    required String phone,
    required String fullName,
    required String pin,
    String? securityQuestion,
    String? securityAnswer,
    String? storeName,
  }) async {
    final response = await _client.post(
      Uri.parse('$baseUrl/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'phone': phone,
        'fullName': fullName,
        'pin': pin,
        'securityQuestion': ?securityQuestion,
        'securityAnswer': ?securityAnswer,
        'storeName': ?storeName,
      }),
    );

    final data = jsonDecode(response.body) as Map<String, dynamic>;

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final user = MerchantUser.fromJson(data['merchant'] as Map<String, dynamic>);
      final store = StoreInfo.fromJson(data['store'] as Map<String, dynamic>);
      final accessToken = data['accessToken'] as String;
      final refreshToken = data['refreshToken'] as String;

      await _persistSession(accessToken, refreshToken, user, store);

      return AuthState(
        isAuthenticated: true,
        user: user,
        store: store,
        accessToken: accessToken,
      );
    } else {
      throw Exception(data['message'] ?? 'Nabigo ang pagpaparehistro');
    }
  }

  /// Login with Phone and Store PIN
  Future<AuthState> login({
    required String phone,
    required String pin,
  }) async {
    final response = await _client.post(
      Uri.parse('$baseUrl/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'phone': phone,
        'pin': pin,
      }),
    );

    final data = jsonDecode(response.body) as Map<String, dynamic>;

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final user = MerchantUser.fromJson(data['merchant'] as Map<String, dynamic>);
      final storesList = data['stores'] as List<dynamic>;
      final store = storesList.isNotEmpty
          ? StoreInfo.fromJson(storesList.first as Map<String, dynamic>)
          : null;
      final accessToken = data['accessToken'] as String;
      final refreshToken = data['refreshToken'] as String;

      await _persistSession(accessToken, refreshToken, user, store);

      return AuthState(
        isAuthenticated: true,
        user: user,
        store: store,
        accessToken: accessToken,
      );
    } else {
      throw Exception(data['message'] ?? 'Maling numero o Store PIN');
    }
  }

  /// Recover forgotten PIN using secret Security Question & Answer
  Future<bool> recoverPin({
    required String phone,
    required String securityQuestion,
    required String securityAnswer,
    required String newPin,
  }) async {
    final response = await _client.post(
      Uri.parse('$baseUrl/auth/recover-pin'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'phone': phone,
        'securityQuestion': securityQuestion,
        'securityAnswer': securityAnswer,
        'newPin': newPin,
      }),
    );

    final data = jsonDecode(response.body) as Map<String, dynamic>;

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return data['success'] as bool? ?? true;
    } else {
      throw Exception(data['message'] ?? 'Nabigo ang pagbawi ng Store PIN');
    }
  }

  /// Authenticate device owner using native biometrics (Fingerprint / Face ID)
  Future<bool> authenticateWithBiometrics({String reason = 'I-verify ang iyong fingerprint para sa Tindahan PIN'}) async {
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      final isSupported = await _localAuth.isDeviceSupported();

      if (!canCheck && !isSupported) return false;

      return await _localAuth.authenticate(
        localizedReason: reason,
        biometricOnly: false, // Allows lock screen pattern/PIN fallback
      );
    } catch (_) {
      return false;
    }
  }

  /// Silently refresh the 30-day access token in background
  Future<String?> refreshAccessToken() async {
    final refreshToken = await _storage.read(key: _keyRefreshToken);
    if (refreshToken == null) return null;

    try {
      final response = await _client.post(
        Uri.parse('$baseUrl/auth/refresh'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'refreshToken': refreshToken}),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final newAccessToken = data['accessToken'] as String;
        final newRefreshToken = data['refreshToken'] as String;

        await _storage.write(key: _keyAccessToken, value: newAccessToken);
        await _storage.write(key: _keyRefreshToken, value: newRefreshToken);

        return newAccessToken;
      }
    } catch (_) {}
    return null;
  }

  /// Load session from encrypted device storage on app launch
  Future<AuthState> loadPersistedSession() async {
    try {
      final accessToken = await _storage.read(key: _keyAccessToken);
      final userJson = await _storage.read(key: _keyMerchant);
      final storeJson = await _storage.read(key: _keyStore);

      if (accessToken != null && userJson != null) {
        final user = MerchantUser.fromJson(jsonDecode(userJson) as Map<String, dynamic>);
        final store = storeJson != null
            ? StoreInfo.fromJson(jsonDecode(storeJson) as Map<String, dynamic>)
            : null;

        return AuthState(
          isAuthenticated: true,
          user: user,
          store: store,
          accessToken: accessToken,
        );
      }
    } catch (_) {}

    return const AuthState(isAuthenticated: false);
  }

  /// Sign in with Google OAuth via Better Auth (/api/auth/sign-in/social)
  Future<AuthState> signInWithGoogle({GoogleSignIn? googleSignIn}) async {
    final gsi = googleSignIn ??
        GoogleSignIn(
          scopes: const ['email', 'profile'],
          clientId: kIsWeb && ApiConstants.googleWebClientId.isNotEmpty
              ? ApiConstants.googleWebClientId
              : null,
          serverClientId: !kIsWeb && ApiConstants.googleWebClientId.isNotEmpty
              ? ApiConstants.googleWebClientId
              : null,
        );

    final account = await gsi.signIn();
    if (account == null) {
      throw Exception('Kinansela ang Google Sign-In');
    }

    final googleAuth = await account.authentication;
    final idToken = googleAuth.idToken;
    final gAccessToken = googleAuth.accessToken;

    if (idToken != null && idToken.isNotEmpty) {
      final response = await _client.post(
        Uri.parse('$baseUrl/api/auth/sign-in/social'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'provider': 'google',
          'idToken': {
            'token': idToken,
            'accessToken': ?gAccessToken,
          },
        }),
      );

      final token = _extractBetterAuthToken(response);
      return _fetchMeAndPersist(token);
    }

    // Flutter Web fallback: google_sign_in_web returns accessToken without idToken
    if (gAccessToken != null && gAccessToken.isNotEmpty) {
      final response = await _client.post(
        Uri.parse('$baseUrl/auth/google-access-token'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'accessToken': gAccessToken}),
      );

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 200 && response.statusCode != 201) {
        throw Exception(data['message'] ?? 'Google Sign-In failed');
      }

      final token = data['accessToken'] as String?;
      if (token == null || token.isEmpty) {
        throw Exception('No session token returned');
      }

      final refreshToken = data['refreshToken'] as String?;
      if (refreshToken != null) {
        await _storage.write(key: _keyRefreshToken, value: refreshToken);
      }
      return _fetchMeAndPersist(token);
    }

    throw Exception(
      'Walang Google token. I-check ang GOOGLE_WEB_CLIENT_ID configuration.',
    );
  }

  /// Sign in with Facebook: native Facebook app first (with browser fallback on Android/iOS),
  /// falling back to Better Auth browser OAuth (/auth/oauth/facebook).
  Future<AuthState> signInWithFacebook() async {
    final isMobile = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);

    if (isMobile) {
      try {
        final result = await FacebookAuth.instance.login(
          permissions: const ['email', 'public_profile'],
          loginBehavior: LoginBehavior.nativeWithFallback,
        );
        if (result.status == LoginStatus.cancelled) {
          throw Exception('Kinansela ang Facebook Sign-In');
        }
        if (result.status == LoginStatus.success && result.accessToken != null) {
          final fbToken = result.accessToken!.tokenString;
          final response = await _client.post(
            Uri.parse('$baseUrl/auth/facebook-access-token'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'accessToken': fbToken}),
          );
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          if (response.statusCode != 200 && response.statusCode != 201) {
            throw Exception(data['message'] ?? 'Facebook Sign-In failed');
          }
          final token = data['accessToken'] as String?;
          if (token == null || token.isEmpty) {
            throw Exception('No session token returned');
          }
          final refreshToken = data['refreshToken'] as String?;
          if (refreshToken != null) {
            await _storage.write(key: _keyRefreshToken, value: refreshToken);
          }
          return _fetchMeAndPersist(token);
        }
      } catch (e) {
        if (e.toString().contains('Kinansela')) rethrow;
        // Fall through to browser OAuth if native SDK fails (e.g. missing key hash)
      }
    }

    try {
      final resultUrl = await FlutterWebAuth2.authenticate(
        url: '$baseUrl/auth/oauth/facebook',
        callbackUrlScheme: 'tindagrid',
      );
      final uri = Uri.parse(resultUrl);
      final error = uri.queryParameters['error'];
      if (error != null && error.isNotEmpty) {
        throw Exception(error);
      }
      final token = uri.queryParameters['token'];
      if (token == null || token.isEmpty) {
        throw Exception('No session token returned from Facebook OAuth');
      }
      return _fetchMeAndPersist(token);
    } on PlatformException catch (e) {
      if (e.code == 'CANCELED') {
        throw Exception('Kinansela ang Facebook Sign-In');
      }
      rethrow;
    }
  }

  /// Sign in with Email & Password via Better Auth (/api/auth/sign-in/email)
  Future<AuthState> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final response = await _client.post(
      Uri.parse('$baseUrl/api/auth/sign-in/email'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email.trim(),
        'password': password,
      }),
    );

    final token = _extractBetterAuthToken(response);
    return _fetchMeAndPersist(token);
  }

  /// Register with Email & Password via Better Auth (/api/auth/sign-up/email)
  Future<AuthState> signUpWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    final response = await _client.post(
      Uri.parse('$baseUrl/api/auth/sign-up/email'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'name': name.trim(),
        'email': email.trim(),
        'password': password,
      }),
    );

    final token = _extractBetterAuthToken(response);
    return _fetchMeAndPersist(token);
  }

  String _extractBetterAuthToken(http.Response response) {
    final Map<String, dynamic> data = response.body.isNotEmpty
        ? jsonDecode(response.body) as Map<String, dynamic>
        : <String, dynamic>{};

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        data['message'] ?? data['error'] ?? 'Nabigo ang pag-sign in',
      );
    }

    final headerToken = response.headers['set-auth-token'];
    final bodyToken = data['token'] as String?;
    final token = (headerToken != null && headerToken.isNotEmpty)
        ? headerToken
        : bodyToken;

    if (token == null || token.isEmpty) {
      throw Exception('Walang session token mula sa Better Auth server');
    }
    return token;
  }

  Future<AuthState> _fetchMeAndPersist(String sessionToken) async {
    final meResponse = await _client.get(
      Uri.parse('$baseUrl/auth/me'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $sessionToken',
      },
    );

    final meData = jsonDecode(meResponse.body) as Map<String, dynamic>;
    if (meResponse.statusCode < 200 || meResponse.statusCode >= 300) {
      throw Exception(meData['message'] ?? 'Hindi makuha ang detalye ng tindahan');
    }

    final user = MerchantUser.fromJson(
      meData['merchant'] as Map<String, dynamic>,
    );
    final storesList = (meData['stores'] as List<dynamic>?) ?? const [];
    final store = storesList.isNotEmpty
        ? StoreInfo.fromJson(storesList.first as Map<String, dynamic>)
        : null;

    await _persistSession(sessionToken, sessionToken, user, store);

    return AuthState(
      isAuthenticated: true,
      user: user,
      store: store,
      accessToken: sessionToken,
    );
  }

  /// Permanently delete cloud merchant account, stores, R2 photos, and auth sessions.
  Future<void> deleteAccount() async {
    final token = await _storage.read(key: _keyAccessToken);
    if (token == null || token.isEmpty) {
      throw Exception('Hindi naka-sign in sa cloud account.');
    }

    final response = await _client.delete(
      Uri.parse('$baseUrl/auth/account'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      String message = 'Nabigo ang pagbura ng account.';
      try {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        message = (data['message'] as String?) ?? message;
      } catch (_) {}
      throw Exception(message);
    }

    await logout();
  }

  /// Logout and clear secure device storage
  Future<void> logout() async {
    try {
      await GoogleSignIn().signOut();
    } catch (_) {}
    await _storage.delete(key: _keyAccessToken);
    await _storage.delete(key: _keyRefreshToken);
    await _storage.delete(key: _keyMerchant);
    await _storage.delete(key: _keyStore);
  }

  Future<void> _persistSession(
    String accessToken,
    String refreshToken,
    MerchantUser user,
    StoreInfo? store,
  ) async {
    await _storage.write(key: _keyAccessToken, value: accessToken);
    await _storage.write(key: _keyRefreshToken, value: refreshToken);
    await _storage.write(key: _keyMerchant, value: jsonEncode(user.toJson()));
    if (store != null) {
      await _storage.write(key: _keyStore, value: jsonEncode(store.toJson()));
    }
  }
}
