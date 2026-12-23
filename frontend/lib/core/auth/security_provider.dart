import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

class SecurityState {
  final bool isInitialized;
  final bool hasPin;
  final int pinLength;
  final String? recoveryQuestion;
  final bool biometricsAvailable;
  final bool biometricsEnabled;
  final int timeoutMinutes; // 0 = reopen only, 1, 5, 15, 30
  final bool isLocked;
  final bool isAuthenticatingBiometrics;

  const SecurityState({
    this.isInitialized = false,
    this.hasPin = false,
    this.pinLength = 4,
    this.recoveryQuestion,
    this.biometricsAvailable = false,
    this.biometricsEnabled = true,
    this.timeoutMinutes = 5,
    this.isLocked = false,
    this.isAuthenticatingBiometrics = false,
  });

  SecurityState copyWith({
    bool? isInitialized,
    bool? hasPin,
    int? pinLength,
    String? recoveryQuestion,
    bool clearRecoveryQuestion = false,
    bool? biometricsAvailable,
    bool? biometricsEnabled,
    int? timeoutMinutes,
    bool? isLocked,
    bool? isAuthenticatingBiometrics,
  }) {
    return SecurityState(
      isInitialized: isInitialized ?? this.isInitialized,
      hasPin: hasPin ?? this.hasPin,
      pinLength: pinLength ?? this.pinLength,
      recoveryQuestion:
          clearRecoveryQuestion ? null : (recoveryQuestion ?? this.recoveryQuestion),
      biometricsAvailable: biometricsAvailable ?? this.biometricsAvailable,
      biometricsEnabled: biometricsEnabled ?? this.biometricsEnabled,
      timeoutMinutes: timeoutMinutes ?? this.timeoutMinutes,
      isLocked: isLocked ?? this.isLocked,
      isAuthenticatingBiometrics:
          isAuthenticatingBiometrics ?? this.isAuthenticatingBiometrics,
    );
  }
}

class SecurityNotifier extends Notifier<SecurityState> {
  static const _storage = FlutterSecureStorage();
  static const _keyPin = 'tg_local_store_pin';
  static const _keyBiometrics = 'tg_security_biometrics_enabled';
  static const _keyTimeout = 'tg_security_timeout_minutes';
  static const _keyRecoveryQuestion = 'tg_security_recovery_question';
  static const _keyRecoveryAnswer = 'tg_security_recovery_answer';

  final LocalAuthentication _localAuth = LocalAuthentication();

  @override
  SecurityState build() {
    _initialize();
    return const SecurityState();
  }

  Future<void> _initialize() async {
    String? storedPin;
    String? bioPref;
    String? timeoutPref;
    String? storedQuestion;
    bool bioAvailable = false;

    try {
      storedPin = await _storage.read(key: _keyPin);
      bioPref = await _storage.read(key: _keyBiometrics);
      timeoutPref = await _storage.read(key: _keyTimeout);
      storedQuestion = await _storage.read(key: _keyRecoveryQuestion);
    } catch (_) {
      // Ignore secure storage errors in headless/test environments.
    }

    if (!kIsWeb) {
      try {
        final canCheck = await _localAuth.canCheckBiometrics;
        final isSupported = await _localAuth.isDeviceSupported();
        if (canCheck || isSupported) {
          final enrolled = await _localAuth.getAvailableBiometrics();
          bioAvailable = enrolled.isNotEmpty || isSupported;
        }
      } catch (_) {
        bioAvailable = false;
      }
    }

    final hasPin = storedPin != null && storedPin.length >= 4;
    final timeout = int.tryParse(timeoutPref ?? '') ?? 5;
    final bioEnabled = bioPref == null ? bioAvailable : (bioPref == 'true');

    state = state.copyWith(
      isInitialized: true,
      hasPin: hasPin,
      pinLength: hasPin ? storedPin.length : 4,
      recoveryQuestion:
          (storedQuestion != null && storedQuestion.trim().isNotEmpty) ? storedQuestion : null,
      biometricsAvailable: bioAvailable,
      biometricsEnabled: bioEnabled,
      timeoutMinutes: timeout,
      // Lock immediately on cold app launch if a Store PIN is configured.
      isLocked: hasPin,
    );
  }

  Future<void> setPin(
    String pin, {
    String? recoveryQuestion,
    String? recoveryAnswer,
  }) async {
    await _storage.write(key: _keyPin, value: pin);
    String? savedQuestion = state.recoveryQuestion;
    if (recoveryQuestion != null &&
        recoveryQuestion.trim().isNotEmpty &&
        recoveryAnswer != null &&
        recoveryAnswer.trim().isNotEmpty) {
      savedQuestion = recoveryQuestion.trim();
      await _storage.write(key: _keyRecoveryQuestion, value: savedQuestion);
      await _storage.write(
        key: _keyRecoveryAnswer,
        value: recoveryAnswer.trim().toLowerCase(),
      );
    }
    state = state.copyWith(
      hasPin: true,
      pinLength: pin.length,
      recoveryQuestion: savedQuestion,
      isLocked: false,
    );
  }

  Future<void> updateRecoveryQuestion({
    required String question,
    required String answer,
  }) async {
    final trimmedQ = question.trim();
    final trimmedA = answer.trim().toLowerCase();
    if (trimmedQ.isEmpty || trimmedA.isEmpty) return;
    await _storage.write(key: _keyRecoveryQuestion, value: trimmedQ);
    await _storage.write(key: _keyRecoveryAnswer, value: trimmedA);
    state = state.copyWith(recoveryQuestion: trimmedQ);
  }

  Future<void> removePin() async {
    await _storage.delete(key: _keyPin);
    await _storage.delete(key: _keyRecoveryQuestion);
    await _storage.delete(key: _keyRecoveryAnswer);
    state = state.copyWith(
      hasPin: false,
      pinLength: 4,
      clearRecoveryQuestion: true,
      isLocked: false,
    );
  }

  Future<bool> verifyPinOnly(String input) async {
    try {
      final stored = await _storage.read(key: _keyPin);
      return stored != null && stored == input;
    } catch (_) {
      return false;
    }
  }

  Future<bool> verifyRecoveryAnswer(String input) async {
    try {
      final stored = await _storage.read(key: _keyRecoveryAnswer);
      return stored != null && stored == input.trim().toLowerCase();
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateForAdminAction({
    required String reason,
  }) async {
    if (kIsWeb || !state.biometricsAvailable) return false;
    if (state.isAuthenticatingBiometrics) return false;

    state = state.copyWith(isAuthenticatingBiometrics: true);
    try {
      final ok = await _localAuth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
      );
      state = state.copyWith(isAuthenticatingBiometrics: false);
      return ok;
    } catch (_) {
      state = state.copyWith(isAuthenticatingBiometrics: false);
      return false;
    }
  }

  Future<void> setBiometricsEnabled(bool enabled) async {
    await _storage.write(key: _keyBiometrics, value: enabled ? 'true' : 'false');
    state = state.copyWith(biometricsEnabled: enabled);
  }

  Future<void> setTimeoutMinutes(int minutes) async {
    await _storage.write(key: _keyTimeout, value: '$minutes');
    state = state.copyWith(timeoutMinutes: minutes);
  }

  void lockNow() {
    if (!state.hasPin || state.isAuthenticatingBiometrics) return;
    if (!state.isLocked) {
      state = state.copyWith(isLocked: true);
    }
  }

  Future<bool> verifyPin(String input) async {
    try {
      final stored = await _storage.read(key: _keyPin);
      if (stored != null && stored == input) {
        state = state.copyWith(isLocked: false);
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<bool> unlockWithBiometrics({
    String reason = 'Verify your identity to unlock TindaGrid',
  }) async {
    if (kIsWeb || !state.biometricsAvailable) return false;
    if (state.isAuthenticatingBiometrics) return false;

    state = state.copyWith(isAuthenticatingBiometrics: true);
    try {
      final ok = await _localAuth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
      );
      state = state.copyWith(
        isAuthenticatingBiometrics: false,
        isLocked: ok ? false : state.isLocked,
      );
      return ok;
    } catch (_) {
      state = state.copyWith(isAuthenticatingBiometrics: false);
      return false;
    }
  }
}

final securityProvider = NotifierProvider<SecurityNotifier, SecurityState>(
  SecurityNotifier.new,
);
