import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../sync/sync_provider.dart';
import 'auth_models.dart';
import 'auth_service.dart';

final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService();
});

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    _loadSession();
    return const AuthState(isLoading: false);
  }

  AuthService get _authService => ref.read(authServiceProvider);

  Future<void> _loadSession() async {
    try {
      final session = await _authService.loadPersistedSession();
      state = session;
    } catch (_) {
      state = const AuthState(isAuthenticated: false);
    }
  }

  Future<void> register({
    required String phone,
    required String fullName,
    required String pin,
    String? securityQuestion,
    String? securityAnswer,
    String? storeName,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final newState = await _authService.register(
        phone: phone,
        fullName: fullName,
        pin: pin,
        securityQuestion: securityQuestion,
        securityAnswer: securityAnswer,
        storeName: storeName,
      );
      state = newState;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      rethrow;
    }
  }

  Future<void> login({
    required String phone,
    required String pin,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final newState = await _authService.login(phone: phone, pin: pin);
      state = newState;

      // Automatically trigger sync/restore on new device login
      try {
        await ref.read(syncProvider.notifier).syncNow(isSilent: true);
      } catch (_) {}
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      rethrow;
    }
  }

  Future<bool> recoverPin({
    required String phone,
    required String securityQuestion,
    required String securityAnswer,
    required String newPin,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final result = await _authService.recoverPin(
        phone: phone,
        securityQuestion: securityQuestion,
        securityAnswer: securityAnswer,
        newPin: newPin,
      );
      state = state.copyWith(isLoading: false);
      return result;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      rethrow;
    }
  }

  Future<void> signInWithGoogle() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final newState = await _authService.signInWithGoogle();
      state = newState;

      try {
        await ref.read(syncProvider.notifier).syncNow(isSilent: true);
      } catch (_) {}
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      rethrow;
    }
  }

  Future<void> signInWithFacebook() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final newState = await _authService.signInWithFacebook();
      state = newState;

      try {
        await ref.read(syncProvider.notifier).syncNow(isSilent: true);
      } catch (_) {}
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      rethrow;
    }
  }

  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final newState = await _authService.signInWithEmail(
        email: email,
        password: password,
      );
      state = newState;

      try {
        await ref.read(syncProvider.notifier).syncNow(isSilent: true);
      } catch (_) {}
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      rethrow;
    }
  }

  Future<void> signUpWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final newState = await _authService.signUpWithEmail(
        name: name,
        email: email,
        password: password,
      );
      state = newState;

      try {
        await ref.read(syncProvider.notifier).syncNow(isSilent: true);
      } catch (_) {}
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      rethrow;
    }
  }

  Future<bool> unlockWithBiometrics() async {
    return _authService.authenticateWithBiometrics();
  }

  Future<void> logout() async {
    await _authService.logout();
    state = const AuthState(isAuthenticated: false);
  }

  Future<void> deleteAccount() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      await _authService.deleteAccount();
      state = const AuthState(isAuthenticated: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      rethrow;
    }
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);
