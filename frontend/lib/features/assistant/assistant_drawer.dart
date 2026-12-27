import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_colors.dart';
import '../../core/database/app_database.dart';
import '../../core/localization/language_provider.dart';
import '../../core/theme/frost_surface.dart';
import '../../core/theme/responsive_layout.dart';
import '../../core/utils/feedback_helper.dart';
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

  bool _welcomeAdded = false;

  List<String> _quickChips(bool isTaglish) => isTaglish
      ? const [
          '📊 Kumusta tindahan?',
          '💰 Benta ngayon',
          '🔥 Pinakamabenta',
          '🐢 Matumal',
          '📦 Kulang na stock',
          '⏳ Malapit ma-expire',
          '💎 Halaga ng stock',
          '👥 Sino may utang?',
          '📱 Tubo sa GCash',
          '🚚 Utang sa bodega',
        ]
      : const [
          '📊 Store overview',
          '💰 Sales today',
          '🔥 Top sellers',
          '🐢 Slow movers',
          '📦 Low stock',
          '⏳ Expiring items',
          '💎 Stock value',
          '👥 Top debtors',
          '📱 E-Wallet fees',
          '🚚 Supplier payables',
        ];

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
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
    final isTaglish = ref.read(stringsProvider).isTaglish;
    final engine = OfflineAssistantEngine(db: db);
    final response = await engine.ask(clean, isTaglish: isTaglish);

    await FeedbackHelper.triggerSuccessFeedback();

    if (!mounted) return;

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
  }

  @override
  Widget build(BuildContext context) {
    final tr = ref.watch(stringsProvider);
    if (!_welcomeAdded) {
      _welcomeAdded = true;
      _messages.add(
        ChatMessage(
          isUser: false,
          text: tr.isTaglish
              ? 'Kumusta! Ako si TindaBot, ang iyong offline store assistant. Pindutin ang isa sa mga quick analytics sa itaas o mag-type sa Taglish o Ingles.'
              : 'Hi! I’m TindaBot, your offline store assistant. Tap any quick analytics chip above or ask in English or Filipino.',
        ),
      );
    }
    final chips = _quickChips(tr.isTaglish);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final borderColor = isLight ? AppColors.borderLight : AppColors.borderDark;
    final surfaceColor = isLight ? AppColors.surfaceLight : AppColors.surfaceDark;
    final surfaceMuted = isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark;
    final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;
    final accentForeground = isLight ? Colors.white : AppColors.backgroundDark;
    final textPrimary = isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark;
    final textSecondary = isLight ? AppColors.textSecondaryLight : AppColors.textSecondaryDark;
    final successColor = isLight ? AppColors.success : AppColors.successDark;
    final successBg = isLight ? AppColors.successLight : AppColors.surfaceMutedDark;

    final media = MediaQuery.of(context);
    final isShort = media.size.height < 520;
    final sheetRadius = widget.isModal
        ? BorderRadius.circular(16)
        : const BorderRadius.vertical(top: Radius.circular(18));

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
                    color: surfaceColor,
                    border: Border(bottom: BorderSide(color: borderColor, width: 1.0)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: surfaceMuted,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: borderColor, width: 1.0),
                        ),
                        child: Icon(
                          Icons.auto_awesome_rounded,
                          color: accentColor,
                          size: 18,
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
                                  style: AppTheme.heading(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                    color: textPrimary,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: successBg,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: isLight ? successColor.withAlpha(64) : borderColor,
                                      width: 1.0,
                                    ),
                                  ),
                                  child: Text(
                                    '100% OFFLINE',
                                    style: AppTheme.body(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                      color: successColor,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              tr.isTaglish
                                  ? 'Walang internet kailangan • 0ms Latency'
                                  : 'No internet needed • 0ms Latency',
                              style: AppTheme.body(fontSize: 11, color: textSecondary),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close_rounded, color: textSecondary),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),

                // Quick Suggestion Chips
                Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                    color: surfaceColor,
                    border: Border(bottom: BorderSide(color: borderColor, width: 1.0)),
                  ),
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    scrollDirection: Axis.horizontal,
                    itemCount: chips.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final chip = chips[index];
                      return ActionChip(
                        label: Text(
                          chip,
                          style: AppTheme.body(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: textPrimary,
                          ),
                        ),
                        backgroundColor: surfaceMuted,
                        surfaceTintColor: Colors.transparent,
                        elevation: 0,
                        pressElevation: 0,
                        side: BorderSide(color: borderColor, width: 1.0),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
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
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: accentColor,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          tr.isTaglish
                              ? 'Kinakalkula ang sagot mula sa local database...'
                              : 'Calculating answer from local database...',
                          style: AppTheme.body(
                            fontSize: 11,
                            color: textSecondary,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ),
                  ),

                // Text Input Field Bar
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: surfaceColor,
                    border: Border(top: BorderSide(color: borderColor, width: 1.0)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _textController,
                          textInputAction: TextInputAction.send,
                          onSubmitted: _handleSend,
                          cursorColor: accentColor,
                          style: AppTheme.body(fontSize: 13.5, color: textPrimary),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: surfaceMuted,
                            hintText: tr.isTaglish
                                ? 'Magtanong sa Taglish o Ingles...'
                                : 'Ask in Taglish or English...',
                            hintStyle: AppTheme.body(fontSize: 13, color: textSecondary),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: borderColor, width: 1.0),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: borderColor, width: 1.0),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: accentColor, width: 1.2),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        onPressed: () => _handleSend(_textController.text),
                        icon: const Icon(Icons.send_rounded, size: 19),
                        style: IconButton.styleFrom(
                          backgroundColor: accentColor,
                          foregroundColor: accentForeground,
                          minimumSize: const Size(44, 44),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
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
    final textPrimary = isLight ? AppColors.textPrimaryLight : AppColors.textPrimaryDark;
    final accentColor = isLight ? AppColors.primary : AppColors.primaryDark;
    final userBg = isLight ? AppColors.primary : AppColors.primaryDark;
    final userFg = isLight ? Colors.white : AppColors.backgroundDark;
    final botBg = isLight ? AppColors.surfaceMutedLight : AppColors.surfaceMutedDark;

    if (msg.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12, left: 40),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: userBg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            msg.text,
            style: AppTheme.body(color: userFg, fontSize: 13, fontWeight: FontWeight.w500),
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
          color: botBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor, width: 1.0),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (resp != null) ...[
              Text(
                resp.title,
                style: AppTheme.heading(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: accentColor,
                ),
              ),
              const SizedBox(height: 6),
            ],
            Text(
              msg.text,
              style: AppTheme.body(fontSize: 13, color: textPrimary),
            ),
            if (resp != null && resp.bulletPoints.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...resp.bulletPoints.map((b) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '• ',
                        style: AppTheme.body(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          b,
                          style: AppTheme.body(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: textPrimary,
                          ),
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
