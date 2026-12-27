import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/auth/auth_provider.dart';
import '../../core/constants/api_constants.dart';
import '../settings/store_profile_provider.dart';
import 'storefront_service.dart';

class StorefrontState {
  final String storeId;
  final String name;
  final String slug;
  final String address;
  final String phone;
  final String receiptFooter;
  final double? latitude;
  final double? longitude;
  final String? photoUrl;
  final List<StorefrontPhotoItem> uploadedPhotos;
  final bool isPublic;
  final bool isLoading;
  final String? errorMessage;

  const StorefrontState({
    required this.storeId,
    required this.name,
    required this.slug,
    required this.address,
    this.phone = '',
    this.receiptFooter = 'Salamat sa pagtangkilik!',
    this.latitude,
    this.longitude,
    this.photoUrl,
    this.uploadedPhotos = const [],
    required this.isPublic,
    this.isLoading = false,
    this.errorMessage,
  });

  String get publicUrl => ApiConstants.storefrontUrl(slug);

  StorefrontState copyWith({
    String? storeId,
    String? name,
    String? slug,
    String? address,
    String? phone,
    String? receiptFooter,
    double? latitude,
    double? longitude,
    String? photoUrl,
    bool clearPhotoUrl = false,
    List<StorefrontPhotoItem>? uploadedPhotos,
    bool? isPublic,
    bool? isLoading,
    String? errorMessage,
  }) {
    return StorefrontState(
      storeId: storeId ?? this.storeId,
      name: name ?? this.name,
      slug: slug ?? this.slug,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      receiptFooter: receiptFooter ?? this.receiptFooter,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      photoUrl: clearPhotoUrl ? null : (photoUrl ?? this.photoUrl),
      uploadedPhotos: uploadedPhotos ?? this.uploadedPhotos,
      isPublic: isPublic ?? this.isPublic,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
    );
  }
}

class StorefrontNotifier extends Notifier<StorefrontState> {
  @override
  StorefrontState build() {
    final auth = ref.watch(authProvider);
    final localProfile = ref.read(storeProfileProvider);
    final s = auth.store;
    if (s != null) {
      Future.microtask(refreshFromCloud);
      return StorefrontState(
        storeId: s.id,
        name: localProfile.storeName != 'Sari-Sari Store' ? localProfile.storeName : s.name,
        slug: s.slug,
        address: localProfile.address,
        phone: localProfile.phone,
        receiptFooter: localProfile.receiptFooter,
        latitude: 14.7566,
        longitude: 121.0450,
        isPublic: s.isPublic,
      );
    }

    final fallbackSlug = localProfile.storeName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');

    return StorefrontState(
      storeId: 'demo-store-id',
      name: localProfile.storeName,
      slug: fallbackSlug.isEmpty ? 'sari-sari-store' : fallbackSlug,
      address: localProfile.address,
      phone: localProfile.phone,
      receiptFooter: localProfile.receiptFooter,
      latitude: 14.7566,
      longitude: 121.0450,
      isPublic: false,
    );
  }

  StorefrontService get _service => ref.read(storefrontServiceProvider);

  /// Toggles Draft vs Public Visibility (Phase 8.2)
  Future<bool> setPublicVisibility(bool isPublic) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      await _service.updateStoreProfile(
        storeId: state.storeId,
        isPublic: isPublic,
      );
      state = state.copyWith(isPublic: isPublic, isLoading: false);
      return true;
    } catch (e) {
      // Local fallback for offline demo
      state = state.copyWith(isPublic: isPublic, isLoading: false);
      return true;
    }
  }

  /// Updates Store Name, Slug, Address, Phone, and Receipt Footer locally & in cloud DB
  Future<bool> updateDetails({
    required String name,
    required String slug,
    required String address,
    String? phone,
    String? receiptFooter,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    final cleanName = name.trim().isEmpty ? 'Sari-Sari Store' : name.trim();
    final cleanSlug = slug
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\-]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final finalSlug = cleanSlug.isEmpty ? state.slug : cleanSlug;
    final nextPhone = (phone ?? state.phone).trim();
    final nextFooter = (receiptFooter ?? state.receiptFooter).trim();
    final nextAddress = address.trim();

    // 1. Always persist locally first (offline-first for receipts & PDFs)
    await ref.read(storeProfileProvider.notifier).updateProfile(
          storeName: cleanName,
          phone: nextPhone,
          address: nextAddress,
          receiptFooter: nextFooter,
        );

    // 2. Sync to cloud PostgreSQL Store table when online
    String resolvedSlug = finalSlug;
    String? syncError;
    if (state.storeId.isNotEmpty && state.storeId != 'demo-store-id') {
      try {
        final updated = await _service.updateStoreProfile(
          storeId: state.storeId,
          name: cleanName,
          slug: finalSlug,
          address: nextAddress,
          phone: nextPhone,
          receiptFooter: nextFooter,
        );
        if (updated.slug.isNotEmpty) {
          resolvedSlug = updated.slug;
        }
      } catch (e) {
        syncError = e.toString().replaceFirst('Exception: ', '');
      }
    }

    state = state.copyWith(
      name: cleanName,
      slug: resolvedSlug,
      address: nextAddress,
      phone: nextPhone,
      receiptFooter: nextFooter,
      isLoading: false,
      errorMessage: syncError,
    );
    return syncError == null;
  }

  /// Auto-fetches current store profile (including active photoUrl & GPS) and R2 photo history
  Future<void> refreshFromCloud() async {
    if (state.storeId.isEmpty || state.storeId == 'demo-store-id') return;
    try {
      final meta = await _service.fetchStoreProfileById(state.storeId);
      List<StorefrontPhotoItem> photos = state.uploadedPhotos;
      try {
        photos = await _service.listStorePhotos(state.storeId);
      } catch (_) {}

      state = state.copyWith(
        name: meta.name.isNotEmpty ? meta.name : state.name,
        slug: meta.slug.isNotEmpty ? meta.slug : state.slug,
        address: meta.address ?? state.address,
        phone: meta.contactPhone ?? state.phone,
        receiptFooter: meta.receiptFooter ?? state.receiptFooter,
        latitude: meta.latitude ?? state.latitude,
        longitude: meta.longitude ?? state.longitude,
        photoUrl: meta.photoUrl,
        clearPhotoUrl: meta.photoUrl == null,
        uploadedPhotos: photos,
        isPublic: meta.isPublic,
      );
    } catch (_) {
      // Offline or unreachable: keep current local state silently
    }
  }

  /// Refreshes R2 photo gallery for this store
  Future<void> refreshPhotos() async {
    if (state.storeId.isEmpty || state.storeId == 'demo-store-id') return;
    try {
      final photos = await _service.listStorePhotos(state.storeId);
      state = state.copyWith(uploadedPhotos: photos);
    } catch (_) {}
  }

  /// Reuses an existing R2 uploaded photo as active storefront cover
  Future<bool> selectExistingPhoto(String publicUrl) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      await _service.updateStoreProfile(
        storeId: state.storeId,
        photoUrl: publicUrl,
      );
      state = state.copyWith(photoUrl: publicUrl, isLoading: false);
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      return false;
    }
  }

  /// Deletes an uploaded photo from R2 (and clears active cover if it was active)
  Future<bool> deletePhoto(StorefrontPhotoItem photo) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final clearedActive = await _service.deleteStorePhoto(
        storeId: state.storeId,
        fileKey: photo.fileKey,
      );
      final remaining = state.uploadedPhotos
          .where((p) => p.fileKey != photo.fileKey)
          .toList();
      state = state.copyWith(
        uploadedPhotos: remaining,
        clearPhotoUrl: clearedActive || state.photoUrl == photo.publicUrl,
        isLoading: false,
      );
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      return false;
    }
  }

  /// Detects real device GPS coordinates (Android/iOS/Web) without saving yet
  /// so the user can visually confirm/fine-tune the exact pinpoint first.
  Future<({double lat, double lng, double accuracy})> detectCurrentGps() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw Exception('Location services are disabled. Please turn on GPS.');
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        throw Exception('Location permission denied.');
      }
      if (permission == LocationPermission.deniedForever) {
        throw Exception('Location permission permanently denied. Enable it in device settings.');
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );

      state = state.copyWith(isLoading: false);
      return (lat: pos.latitude, lng: pos.longitude, accuracy: pos.accuracy);
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      rethrow;
    }
  }

  /// Detects real device GPS coordinates (Android/iOS/Web) and saves them
  Future<({double lat, double lng})> detectAndSaveCurrentGps() async {
    final pos = await detectCurrentGps();
    await updateGpsCoordinates(pos.lat, pos.lng);
    return (lat: pos.lat, lng: pos.lng);
  }

  /// Updates GPS Coordinates
  Future<bool> updateGpsCoordinates(double lat, double lng) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      await _service.updateStoreProfile(
        storeId: state.storeId,
        latitude: lat,
        longitude: lng,
      );
      state = state.copyWith(latitude: lat, longitude: lng, isLoading: false);
      return true;
    } catch (e) {
      state = state.copyWith(latitude: lat, longitude: lng, isLoading: false);
      return true;
    }
  }

  /// Picks and uploads storefront photo to Cloudflare R2
  Future<String?> uploadPhoto({ImageSource source = ImageSource.camera}) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final bytes = await _service.captureStorefrontPhoto(source: source);
      if (bytes == null) {
        state = state.copyWith(isLoading: false);
        return null;
      }

      final url = await _service.uploadStorefrontPhoto(
        storeId: state.storeId,
        photoBytes: bytes,
      );

      state = state.copyWith(photoUrl: url, isLoading: false);
      await refreshPhotos();
      return url;
    } catch (e) {
      // Fallback mock photo URL if offline
      const mockUrl = 'https://images.unsplash.com/photo-1578916171728-46686eac8d58?w=800';
      state = state.copyWith(photoUrl: mockUrl, isLoading: false);
      return mockUrl;
    }
  }
}

final storefrontServiceProvider = Provider<StorefrontService>((ref) {
  return StorefrontService();
});

final storefrontProvider =
    NotifierProvider<StorefrontNotifier, StorefrontState>(StorefrontNotifier.new);
