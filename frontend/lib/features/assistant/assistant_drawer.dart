import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_colors.dart';
import '../../core/database/app_database.dart';
import '../../core/localization/language_provider.dart';
import '../../core/theme/frost_surface.dart';
import '../../core/theme/responsive_layout.dart';
import '../../core/utils/feedback_helper.dart';
import 'local_llm_service.dart';
import 'offline_assistant_engine.dart';

class ChatMessage {
  final bool isUser;
  final String text;
  final AssistantResponse? response;
  final DateTime timestamp;

  ChatMessage({
    required this.isUser,
    required this.text,
    this.response,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}

class AssistantDrawer extends ConsumerStatefulWidget {
  final bool isModal;

  const AssistantDrawer({super.key, this.isModal = false});

  static void show(BuildContext context) {
    final useModal = ResponsiveLayout.isLandscape(context) ||
        ResponsiveLayout.isDesktop(context);

    if (useModal) {
      showDialog(
        context: context,
        barrierColor: Colors.black.withAlpha(110),
        builder: (_) => const Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: AssistantDrawer(isModal: true),
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      builder: (_) => const AssistantDrawer(isModal: false),
    );
  }

  @override
  ConsumerState<AssistantDrawer> createState() => _AssistantDrawerState();
}

class _AssistantDrawerState extends ConsumerState<AssistantDrawer> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<ChatMessage> _messages = [];
  bool _isLoading = false;

  final List<String> _quickChips = [
    '👥 Sino may utang?',
    '📦 Kulang na stock',
    '💰 Benta ngayon',
    '📱 Tubo sa GCash',
    '🚚 Utang sa bodega',
  ];

  @override
  void initState() {
    super.initState();
    _messages.add(
      ChatMessage(
        isUser: false,
        text: 'Kumusta! Ako si TindaBot, ang iyong offline store assistant. Pindutin ang isa sa mga tanong sa ibaba o mag-type ng nais mong malaman.',
      ),
    );
  }

  @override
  void dispose() {
    ref.read(localLlmProvider.notifier).stopGeneration();
    ref.read(localLlmProvider.notifier).unloadModel();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _handleSend(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return;

    _textController.clear();
    setState(() {
      _messages.add(ChatMessage(isUser: true, text: clean));
      _isLoading = true;
    });
    _scrollToBottom();

    final db = ref.read(databaseProvider);
    final engine = OfflineAssistantEngine(db: db);
    final response = await engine.ask(clean);
    final llmState = ref.read(localLlmProvider);
    final tr = ref.read(stringsProvider);

    await FeedbackHelper.triggerSuccessFeedback();

    if (!mounted) return;

    // Fast path: 0ms deterministic SQLite assistant when optional Qwen 2.5 is OFF
    if (!llmState.isEnabled || !llmState.isDownloaded || !llmState.isSupported) {
      setState(() {
        _messages.add(
          ChatMessage(
            isUser: false,
            text: response.answer,
            response: response,
          ),
        );
        _isLoading = false;
      });
      _scrollToBottom();
      return;
    }

    // Hybrid path: stream Qwen 2.5 0.5B reply grounded on exact SQLite facts
    final isOpenEnded = response.intent == AssistantIntent.unknown ||
        response.intent == AssistantIntent.generalHelp;

    final String groundedFacts;
    if (isOpenEnded) {
      groundedFacts = await engine.buildStoreSnapshot();
    } else {
      final factsBuffer = StringBuffer()
        ..writeln('${response.title}: ${response.answer}');
      for (final b in response.bulletPoints.take(8)) {
        factsBuffer.writeln('- $b');
      }
      groundedFacts = factsBuffer.toString();
    }

    if (!mounted) return;
    final attachedResponse = isOpenEnded ? null : response;
    final botIndex = _messages.length;
    setState(() {
      _messages.add(
        ChatMessage(
          isUser: false,
          text: '',
          response: attachedResponse,
        ),
      );
    });

    final generated = StringBuffer();
    String? llmError;
    try {
      await for (final token in ref.read(localLlmProvider.notifier).generateGroundedReply(
            userQuery: clean,
            groundedFacts: groundedFacts,
            isTaglish: tr.isTaglish,
            isOpenEnded: isOpenEnded,
          )) {
        if (!mounted) break;
        generated.write(token);
        setState(() {
          _messages[botIndex] = ChatMessage(
            isUser: false,
            text: generated.toString().trimLeft(),
            response: attachedResponse,
          );
        });
        _scrollToBottom();
      }
    } catch (e) {
      llmError = e.toString();
    }

    if (mounted) {
      if (generated.toString().trim().isEmpty) {
        setState(() {
          _messages[botIndex] = ChatMessage(
            isUser: false,
            text: llmError != null
                ? '${response.answer}\n\n(Qwen 2.5 error: $llmError)'
                : response.answer,
            response: response,
          );
        });
      }
      setState(() => _isLoading = false);
      _scrollToBottom();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.watch(stringsProvider);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;

    final media = MediaQuery.of(context);
    final isShort = media.size.height < 520;
    final sheetRadius = widget.isModal
        ? BorderRadius.circular(22)
        : const BorderRadius.vertical(top: Radius.circular(24));

    final maxHeight = widget.isModal
        ? media.size.height * (isShort ? 0.90 : 0.82)
        : media.size.height * (isShort ? 0.94 : 0.85);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: widget.isModal ? 620 : double.infinity,
        maxHeight: maxHeight,
      ),
      child: FrostSurface(
        borderRadius: sheetRadius,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: widget.isModal ? 0 : media.viewInsets.bottom,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                if (!widget.isModal)
                  Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 2),
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: borderColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                // Handle Bar & Header
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: borderColor, width: 1.0)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: (isLight ? AppColors.primary : AppColors.primaryDark)
                        .withAlpha(28),
                    radius: 18,
                    child: Icon(
                      Icons.auto_awesome_rounded,
                      color: isLight ? AppColors.primary : AppColors.primaryDark,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'TindaBot AI',
                              style: AppTheme.heading(fontWeight: FontWeight.w800, fontSize: 16),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.green.withAlpha(30),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                ref.watch(localLlmProvider).isEnabled
                                    ? 'QWEN 2.5 LOCAL'
                                    : '100% OFFLINE',
                                style: AppTheme.body(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.green.shade700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          tr.isTaglish ? 'Walang internet kailangan • 0ms Latency' : 'No internet needed • 0ms Latency',
                          style: AppTheme.body(fontSize: 11, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // Quick Suggestion Chips
            Container(
              height: 48,
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: _quickChips.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final chip = _quickChips[index];
                  return ActionChip(
                    label: Text(
                      chip,
                      style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    backgroundColor: isLight ? Colors.grey.shade100 : Colors.grey.shade900,
                    side: BorderSide(color: borderColor),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    onPressed: () => _handleSend(chip.replaceAll(RegExp(r'^[^\s]+\s+'), '')),
                  );
                },
              ),
            ),

            // Messages View
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.all(16),
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final msg = _messages[index];
                  return _buildMessageBubble(context, msg, isLight, borderColor);
                },
              ),
            ),

            // Typing Indicator
            if (_isLoading)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      tr.isTaglish ? 'Kinakalkula ang sagot mula sa local database...' : 'Calculating answer from local database...',
                      style: AppTheme.body(fontSize: 11, color: Colors.grey.shade600, fontStyle: FontStyle.italic),
                    ),
                  ],
                ),
              ),

            // Text Input Field Bar
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isLight ? Colors.white : AppColors.surfaceDark,
                border: Border(top: BorderSide(color: borderColor, width: 1.0)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _textController,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _handleSend,
                      decoration: InputDecoration(
                        hintText: tr.isTaglish ? 'Magtanong sa Taglish o Ingles...' : 'Ask in Taglish or English...',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide(color: borderColor),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: () => _handleSend(_textController.text),
                    icon: const Icon(Icons.send_rounded, size: 20),
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMessageBubble(BuildContext context, ChatMessage msg, bool isLight, Color borderColor) {
    if (msg.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12, left: 40),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Text(
            msg.text,
            style: AppTheme.body(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
          ),
        ),
      );
    }

    final resp = msg.response;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12, right: 30),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isLight ? Colors.grey.shade100 : Colors.grey.shade900,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomRight: Radius.circular(16),
            bottomLeft: Radius.circular(4),
          ),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (resp != null) ...[
              Text(
                resp.title,
                style: AppTheme.heading(fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.primary),
              ),
              const SizedBox(height: 6),
            ],
            Text(
              msg.text,
              style: AppTheme.body(fontSize: 13),
            ),
            if (resp != null && resp.bulletPoints.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...resp.bulletPoints.map((b) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('• ', style: TextStyle(fontWeight: FontWeight.bold)),
                      Expanded(
                        child: Text(
                          b,
                          style: AppTheme.body(fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}
