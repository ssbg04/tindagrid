import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'local_llm_backend_stub.dart'
    if (dart.library.io) 'local_llm_backend_io.dart';

class LocalLlmState {
  final bool isSupported;
  final bool isDownloaded;
  final bool isEnabled;
  final bool isDownloading;
  final bool isLoaded;
  final double downloadProgress;
  final int downloadedBytes;
  final int totalBytes;
  final int modelSizeBytes;
  final String? error;

  const LocalLlmState({
    this.isSupported = false,
    this.isDownloaded = false,
    this.isEnabled = false,
    this.isDownloading = false,
    this.isLoaded = false,
    this.downloadProgress = 0.0,
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.modelSizeBytes = 0,
    this.error,
  });

  LocalLlmState copyWith({
    bool? isSupported,
    bool? isDownloaded,
    bool? isEnabled,
    bool? isDownloading,
    bool? isLoaded,
    double? downloadProgress,
    int? downloadedBytes,
    int? totalBytes,
    int? modelSizeBytes,
    String? error,
    bool clearError = false,
  }) {
    return LocalLlmState(
      isSupported: isSupported ?? this.isSupported,
      isDownloaded: isDownloaded ?? this.isDownloaded,
      isEnabled: isEnabled ?? this.isEnabled,
      isDownloading: isDownloading ?? this.isDownloading,
      isLoaded: isLoaded ?? this.isLoaded,
      downloadProgress: downloadProgress ?? this.downloadProgress,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      modelSizeBytes: modelSizeBytes ?? this.modelSizeBytes,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Manages optional on-device Qwen 2.5 0.5B Instruct (Q4_K_M GGUF) for TindaBot.
/// Model stays unloaded in RAM until TindaBot opens and unloads when TindaBot closes.
class LocalLlmNotifier extends Notifier<LocalLlmState> {
  static const String modelDisplayName = 'Qwen 2.5 0.5B Instruct (Q4_K_M)';
  static const String modelFileName = 'qwen2.5-0.5b-instruct-q4_k_m.gguf';
  static const String modelDownloadUrl =
      'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf';
  static const String _enabledPrefKey = 'tindagrid_local_llm_enabled';

  final LocalLlmBackend _backend = createLocalLlmBackend();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  bool _cancelRequested = false;

  @override
  LocalLlmState build() {
    final supported = _backend.isSupported;
    Future.microtask(_refreshStatus);
    return LocalLlmState(isSupported: supported);
  }

  Future<void> _refreshStatus() async {
    try {
      final supported = _backend.isSupported;
      final exists = supported ? await _backend.modelExists(modelFileName) : false;
      final size = exists ? await _backend.modelSizeBytes(modelFileName) : 0;
      String? savedPref;
      try {
        savedPref = await _storage.read(key: _enabledPrefKey);
      } catch (_) {}
      final enabled = exists && savedPref == 'true';
      state = state.copyWith(
        isSupported: supported,
        isDownloaded: exists,
        isEnabled: enabled,
        modelSizeBytes: size,
        clearError: true,
      );
    } catch (_) {}
  }

  Future<void> setEnabled(bool enabled) async {
    if (enabled && !state.isDownloaded) return;
    try {
      await _storage.write(key: _enabledPrefKey, value: enabled ? 'true' : 'false');
    } catch (_) {}
    if (!enabled) {
      await unloadModel();
    }
    state = state.copyWith(isEnabled: enabled, clearError: true);
  }

  Future<void> downloadModel() async {
    if (!state.isSupported || state.isDownloading) return;
    _cancelRequested = false;
    state = state.copyWith(
      isDownloading: true,
      downloadProgress: 0.0,
      downloadedBytes: 0,
      totalBytes: 0,
      clearError: true,
    );

    try {
      await _backend.downloadModel(
        url: modelDownloadUrl,
        fileName: modelFileName,
        isCancelled: () => _cancelRequested,
        onProgress: (progress, received, total) {
          state = state.copyWith(
            downloadProgress: progress,
            downloadedBytes: received,
            totalBytes: total,
          );
        },
      );

      if (_cancelRequested) {
        state = state.copyWith(
          isDownloading: false,
          downloadProgress: 0.0,
        );
        return;
      }

      final exists = await _backend.modelExists(modelFileName);
      final size = exists ? await _backend.modelSizeBytes(modelFileName) : 0;
      if (exists) {
        try {
          await _storage.write(key: _enabledPrefKey, value: 'true');
        } catch (_) {}
      }
      state = state.copyWith(
        isDownloading: false,
        isDownloaded: exists,
        isEnabled: exists,
        modelSizeBytes: size,
        downloadProgress: exists ? 1.0 : 0.0,
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(
        isDownloading: false,
        error: e.toString(),
      );
    }
  }

  void cancelDownload() {
    _cancelRequested = true;
  }

  Future<void> deleteModel() async {
    await _backend.deleteModel(modelFileName);
    try {
      await _storage.write(key: _enabledPrefKey, value: 'false');
    } catch (_) {}
    state = state.copyWith(
      isDownloaded: false,
      isEnabled: false,
      isLoaded: false,
      modelSizeBytes: 0,
      downloadProgress: 0.0,
      clearError: true,
    );
  }

  /// Lazily loads Qwen 2.5 into RAM and streams a concise reply grounded in SQLite facts.
  Stream<String> generateGroundedReply({
    required String userQuery,
    required String groundedFacts,
    required bool isTaglish,
    bool isOpenEnded = false,
  }) async* {
    if (!state.isSupported || !state.isDownloaded || !state.isEnabled) return;
    final path = await _backend.getModelFilePath(modelFileName);
    if (path == null) return;

    if (!state.isLoaded) {
      await _backend.loadModel(path);
      state = state.copyWith(isLoaded: true);
    }

    final systemPrompt = isOpenEnded
        ? (isTaglish
            ? 'Ikaw si TindaBot, magalang at praktikal na offline assistant para sa sari-sari store. '
              'Sagutin nang direkta at malinaw ang tanong ng may-ari sa natural na Taglish o Ingles (2-4 maikling pangungusap). '
              'Kung kailangan ng numero ng tindahan, gamitin lang ang totoong datos sa ibaba.'
            : 'You are TindaBot, a helpful offline assistant for a neighborhood retail store. '
              'Answer the owner\'s question directly in 2-4 concise sentences. '
              'When referencing store numbers, use only the live store snapshot provided below.')
        : (isTaglish
            ? 'Ikaw si TindaBot, maikling offline assistant para sa sari-sari store. '
              'Gamitin LAMANG ang mga totoong datos na ibinigay. Huwag mag-imbento ng numero. '
              'Sumagot sa 2 hanggang 3 maikling pangungusap sa natural na Taglish.'
            : 'You are TindaBot, a concise offline sari-sari store assistant. '
              'Use ONLY the exact store facts provided below; never invent numbers. '
              'Reply in 2 to 3 short, helpful sentences.');

    final userPrompt = 'Live Store Data:\n$groundedFacts\n\nUser Question: $userQuery';

    yield* _backend.generateChat(
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
      maxTokens: 180,
    );
  }

  Future<void> stopGeneration() async {
    await _backend.stopGeneration();
  }

  Future<void> unloadModel() async {
    await _backend.unloadModel();
    if (state.isLoaded) {
      state = state.copyWith(isLoaded: false);
    }
  }
}

final localLlmProvider = NotifierProvider<LocalLlmNotifier, LocalLlmState>(() {
  return LocalLlmNotifier();
});
