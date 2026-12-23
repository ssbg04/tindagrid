import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const _storage = FlutterSecureStorage();
  static const _key = 'tg_pref_theme_mode';

  @override
  ThemeMode build() {
    _load();
    return ThemeMode.light;
  }

  Future<void> _load() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == 'dark') {
        state = ThemeMode.dark;
      } else if (raw == 'system') {
        state = ThemeMode.system;
      } else if (raw == 'light') {
        state = ThemeMode.light;
      }
    } catch (_) {}
  }

  Future<void> _persist(ThemeMode mode) async {
    try {
      await _storage.write(key: _key, value: mode.name);
    } catch (_) {}
  }

  void toggleTheme() {
    final next = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    state = next;
    _persist(next);
  }

  void setThemeMode(ThemeMode mode) {
    state = mode;
    _persist(mode);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(() {
  return ThemeModeNotifier();
});

/// Battery Saver / Reduce Blur toggle.
/// Defaults to true (solid flat hairline surfaces, zero BackdropFilter GPU passes)
/// for locked 60fps performance on low and midrange Android devices.
class ReduceBlurNotifier extends Notifier<bool> {
  static const _storage = FlutterSecureStorage();
  static const _key = 'tg_pref_reduce_blur';

  @override
  bool build() {
    _load();
    return true;
  }

  Future<void> _load() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == 'true') {
        state = true;
      } else if (raw == 'false') {
        state = false;
      }
    } catch (_) {}
  }

  Future<void> _persist(bool value) async {
    try {
      await _storage.write(key: _key, value: value ? 'true' : 'false');
    } catch (_) {}
  }

  void toggle() {
    final next = !state;
    state = next;
    _persist(next);
  }

  void setEnabled(bool value) {
    state = value;
    _persist(value);
  }
}

final reduceBlurProvider = NotifierProvider<ReduceBlurNotifier, bool>(() {
  return ReduceBlurNotifier();
});
