import 'dart:async';

/// Web/non-IO stub for local GGUF LLM runtime.
abstract class LocalLlmBackend {
  bool get isSupported;
  Future<String?> getModelFilePath(String fileName);
  Future<bool> modelExists(String fileName);
  Future<int> modelSizeBytes(String fileName);
  Future<void> deleteModel(String fileName);
  Future<void> downloadModel({
    required String url,
    required String fileName,
    required void Function(double progress, int receivedBytes, int totalBytes) onProgress,
    required bool Function() isCancelled,
  });
  Future<void> loadModel(String filePath);
  Stream<String> generateChat({
    required String systemPrompt,
    required String userPrompt,
    int maxTokens = 160,
  });
  Future<void> stopGeneration();
  Future<void> unloadModel();
}

LocalLlmBackend createLocalLlmBackend() => _StubLocalLlmBackend();

class _StubLocalLlmBackend implements LocalLlmBackend {
  @override
  bool get isSupported => false;

  @override
  Future<String?> getModelFilePath(String fileName) async => null;

  @override
  Future<bool> modelExists(String fileName) async => false;

  @override
  Future<int> modelSizeBytes(String fileName) async => 0;

  @override
  Future<void> deleteModel(String fileName) async {}

  @override
  Future<void> downloadModel({
    required String url,
    required String fileName,
    required void Function(double progress, int receivedBytes, int totalBytes) onProgress,
    required bool Function() isCancelled,
  }) async {
    throw UnsupportedError('Local GGUF inference is supported on Android devices only.');
  }

  @override
  Future<void> loadModel(String filePath) async {}

  @override
  Stream<String> generateChat({
    required String systemPrompt,
    required String userPrompt,
    int maxTokens = 160,
  }) =>
      const Stream<String>.empty();

  @override
  Future<void> stopGeneration() async {}

  @override
  Future<void> unloadModel() async {}
}
