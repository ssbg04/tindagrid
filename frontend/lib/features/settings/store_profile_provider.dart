import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../core/utils/feedback_helper.dart';

class StoreProfile {
  static const String currentConsentVersion = '2026-12';

  final String storeName;
  final String phone;
  final String address;
  final String receiptFooter;
  final bool soundEnabled;
  final bool hapticsEnabled;
  final String? privacyConsentVersion;
  final String? privacyConsentAcceptedAt;
  final bool shareAnonymousCatalog;

  const StoreProfile({
    this.storeName = 'Sari-Sari Store',
    this.phone = '',
    this.address = '',
    this.receiptFooter = 'Salamat sa pagtangkilik!',
    this.soundEnabled = true,
    this.hapticsEnabled = true,
    this.privacyConsentVersion,
    this.privacyConsentAcceptedAt,
    this.shareAnonymousCatalog = false,
  });

  bool get hasAcceptedCloudConsent => privacyConsentVersion == currentConsentVersion;

  StoreProfile copyWith({
    String? storeName,
    String? phone,
    String? address,
    String? receiptFooter,
    bool? soundEnabled,
    bool? hapticsEnabled,
    String? privacyConsentVersion,
    String? privacyConsentAcceptedAt,
    bool? shareAnonymousCatalog,
  }) {
    return StoreProfile(
      storeName: storeName ?? this.storeName,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      receiptFooter: receiptFooter ?? this.receiptFooter,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      privacyConsentVersion: privacyConsentVersion ?? this.privacyConsentVersion,
      privacyConsentAcceptedAt: privacyConsentAcceptedAt ?? this.privacyConsentAcceptedAt,
      shareAnonymousCatalog: shareAnonymousCatalog ?? this.shareAnonymousCatalog,
    );
  }

  Map<String, dynamic> toJson() => {
        'storeName': storeName,
        'phone': phone,
        'address': address,
        'receiptFooter': receiptFooter,
        'soundEnabled': soundEnabled,
        'hapticsEnabled': hapticsEnabled,
        'privacyConsentVersion': privacyConsentVersion,
        'privacyConsentAcceptedAt': privacyConsentAcceptedAt,
        'shareAnonymousCatalog': shareAnonymousCatalog,
      };

  factory StoreProfile.fromJson(Map<String, dynamic> json) {
    return StoreProfile(
      storeName: (json['storeName'] as String?)?.trim().isNotEmpty == true
          ? (json['storeName'] as String).trim()
          : 'Sari-Sari Store',
      phone: (json['phone'] as String?) ?? '',
      address: (json['address'] as String?) ?? '',
      receiptFooter: (json['receiptFooter'] as String?) ?? 'Salamat sa pagtangkilik!',
      soundEnabled: (json['soundEnabled'] as bool?) ?? true,
      hapticsEnabled: (json['hapticsEnabled'] as bool?) ?? true,
      privacyConsentVersion: json['privacyConsentVersion'] as String?,
      privacyConsentAcceptedAt: json['privacyConsentAcceptedAt'] as String?,
      shareAnonymousCatalog: (json['shareAnonymousCatalog'] as bool?) ?? false,
    );
  }
}

class StoreProfileNotifier extends Notifier<StoreProfile> {
  static const _storage = FlutterSecureStorage();
  static const _key = 'tg_store_profile_v1';
  Future<void>? _loadFuture;

  @override
  StoreProfile build() {
    _loadFuture = _load();
    return const StoreProfile();
  }

  Future<void> ensureLoaded() => _loadFuture ??= _load();

  Future<void> _load() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null || raw.isEmpty) return;
      final parsed = StoreProfile.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      FeedbackHelper.soundEnabled = parsed.soundEnabled;
      FeedbackHelper.hapticsEnabled = parsed.hapticsEnabled;
      state = parsed;
    } catch (_) {}
  }

  Future<void> _persist(StoreProfile next) async {
    FeedbackHelper.soundEnabled = next.soundEnabled;
    FeedbackHelper.hapticsEnabled = next.hapticsEnabled;
    state = next;
    try {
      await _storage.write(key: _key, value: jsonEncode(next.toJson()));
    } catch (_) {}
  }

  Future<void> updateProfile({
    required String storeName,
    required String phone,
    required String address,
    required String receiptFooter,
  }) async {
    final cleanedName = storeName.trim().isEmpty ? 'Sari-Sari Store' : storeName.trim();
    await _persist(
      state.copyWith(
        storeName: cleanedName,
        phone: phone.trim(),
        address: address.trim(),
        receiptFooter: receiptFooter.trim(),
      ),
    );
  }

  Future<void> setSoundEnabled(bool enabled) async {
    await _persist(state.copyWith(soundEnabled: enabled));
  }

  Future<void> setHapticsEnabled(bool enabled) async {
    await _persist(state.copyWith(hapticsEnabled: enabled));
  }

  Future<void> acceptCloudConsent({required bool shareAnonymousCatalog}) async {
    await _persist(
      state.copyWith(
        privacyConsentVersion: StoreProfile.currentConsentVersion,
        privacyConsentAcceptedAt: DateTime.now().toIso8601String(),
        shareAnonymousCatalog: shareAnonymousCatalog,
      ),
    );
  }

  Future<void> setShareAnonymousCatalog(bool enabled) async {
    await _persist(state.copyWith(shareAnonymousCatalog: enabled));
  }
}

final storeProfileProvider = NotifierProvider<StoreProfileNotifier, StoreProfile>(() {
  return StoreProfileNotifier();
});
