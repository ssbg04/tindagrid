import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:http/http.dart' as http;
import 'package:llama_flutter_android/llama_flutter_android.dart' as llama;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'local_llm_backend_stub.dart';
export 'local_llm_backend_stub.dart' show LocalLlmBackend;

LocalLlmBackend createLocalLlmBackend() => _IoLocalLlmBackend();

class _IoLocalLlmBackend implements LocalLlmBackend {
  llama.LlamaController? _controller;
  String? _loadedPath;

  @override
  bool get isSupported => defaultTargetPlatform == TargetPlatform.android;

  Future<Directory> _modelsDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'models'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  @override
  Future<String?> getModelFilePath(String fileName) async {
    if (!isSupported) return null;
    final dir = await _modelsDir();
    return p.join(dir.path, fileName);
  }

  @override
  Future<bool> modelExists(String fileName) async {
    final path = await getModelFilePath(fileName);
    if (path == null) return false;
    final file = File(path);
    return await file.exists() && (await file.length()) > 10 * 1024 * 1024;
  }

  @override
  Future<int> modelSizeBytes(String fileName) async {
    final path = await getModelFilePath(fileName);
    if (path == null) return 0;
    final file = File(path);
    return await file.exists() ? await file.length() : 0;
  }

  @override
  Future<void> deleteModel(String fileName) async {
    await unloadModel();
    final path = await getModelFilePath(fileName);
    if (path == null) return;
    final file = File(path);
    if (await file.exists()) await file.delete();
    final part = File('$path.part');
    if (await part.exists()) await part.delete();
  }

  @override
  Future<void> downloadModel({
    required String url,
    required String fileName,
    required void Function(double progress, int receivedBytes, int totalBytes) onProgress,
    required bool Function() isCancelled,
  }) async {
    final path = await getModelFilePath(fileName);
    if (path == null) {
      throw UnsupportedError('Local GGUF inference is supported on Android devices only.');
    }

    final partFile = File('$path.part');
    final client = http.Client();
    IOSink? sink;
    try {
      final request = http.Request('GET', Uri.parse(url));
      final response = await client.send(request);
      if (response.statusCode != 200) {
        throw Exception('Download failed (HTTP ${response.statusCode})');
      }

      final total = response.contentLength ?? 0;
      int received = 0;
      final activeSink = partFile.openWrite();
      sink = activeSink;

      await for (final chunk in response.stream) {
        if (isCancelled()) {
          await activeSink.close();
          sink = null;
          if (await partFile.exists()) await partFile.delete();
          return;
        }
        activeSink.add(chunk);
        received += chunk.length;
        final progress = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
        onProgress(progress, received, total);
      }

      await activeSink.flush();
      await activeSink.close();
      sink = null;

      final target = File(path);
      if (await target.exists()) await target.delete();
      await partFile.rename(path);
    } finally {
      await sink?.close();
      client.close();
    }
  }

  @override
  Future<void> loadModel(String filePath) async {
    if (!isSupported) return;
    if (_controller != null && _loadedPath == filePath) {
      final loaded = await _controller!.isModelLoaded();
      if (loaded) return;
    }

    await unloadModel();
    final ctrl = llama.LlamaController();
    await ctrl.loadModel(
      modelPath: filePath,
      threads: 4,
      contextSize: 1024,
    );
    _controller = ctrl;
    _loadedPath = filePath;
  }

  @override
  Stream<String> generateChat({
    required String systemPrompt,
    required String userPrompt,
    int maxTokens = 160,
  }) async* {
    final ctrl = _controller;
    if (ctrl == null) return;
    try {
      await ctrl.clearContext();
    } catch (_) {}

    final buffered = StreamController<String>();
    final rawStream = ctrl.generateChat(
      messages: [
        llama.ChatMessage(role: 'system', content: systemPrompt),
        llama.ChatMessage(role: 'user', content: userPrompt),
      ],
      maxTokens: maxTokens,
      temperature: 0.45,
      topP: 0.9,
      repeatPenalty: 1.12,
    );
    final sub = rawStream.listen(
      buffered.add,
      onError: buffered.addError,
      onDone: buffered.close,
    );
    try {
      yield* buffered.stream;
    } finally {
      await sub.cancel();
    }
  }

  @override
  Future<void> stopGeneration() async {
    await _controller?.stop();
  }

  @override
  Future<void> unloadModel() async {
    final ctrl = _controller;
    _controller = null;
    _loadedPath = null;
    if (ctrl != null) {
      try {
        await ctrl.dispose();
      } catch (_) {}
    }
  }
}
