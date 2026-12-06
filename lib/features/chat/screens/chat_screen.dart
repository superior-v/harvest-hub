import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:harvest/core/constants/app_constants.dart';
import 'package:harvest/core/services/chat_service.dart';
import 'package:harvest/core/services/user_preferences_service.dart';
import 'package:harvest/core/widgets/app_ui.dart';

class ChatScreen extends StatefulWidget {
  final String chatId;
  final String otherUserName;
  final String? otherUserPhone;
  final String donationTitle;

  const ChatScreen({
    super.key,
    required this.chatId,
    required this.otherUserName,
    this.otherUserPhone,
    required this.donationTitle,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _chatService = ChatService();
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  final _currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
  final _currentUserName = FirebaseAuth.instance.currentUser?.displayName ?? 'User';

  late final RolePalette _palette =
      RolePalette.of(UserPreferencesService.getUserRoleSync());
  late final Stream<QuerySnapshot> _messagesStream =
      _chatService.getMessagesStream(widget.chatId);

  final List<String> _quickReplies = [
    '⚡ I am 5 minutes away',
    '📍 Where can I park / pick up?',
    '📦 Is this still available?',
    '🏃 On my way to pick up!',
    '🤝 Thank you so much!',
    '⏳ Will be there shortly',
  ];

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent + 60,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _sendMessage(String text, {bool isQuickReply = false}) async {
    if (text.trim().isEmpty) return;
    _textController.clear();
    await _chatService.sendMessage(
      chatId: widget.chatId,
      senderId: _currentUserId,
      senderName: _currentUserName,
      text: text,
      isQuickReply: isQuickReply,
    );
    Future.delayed(const Duration(milliseconds: 100), _scrollToBottom);
  }

  static String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(DateTime(d.year, d.month, d.day)).inDays;
    if (diff <= 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat(d.year == now.year ? 'EEE, d MMM' : 'd MMM yyyy').format(d);
  }

  @override
  Widget build(BuildContext context) {
    final hasPhone =
        widget.otherUserPhone != null && widget.otherUserPhone!.isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          AppHeroHeader(
            gradient: _palette.hero,
            bottomRadius: 24,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Row(
              children: [
                HeaderIconButton(
                  icon: Icons.arrow_back_rounded,
                  tooltip: 'Back',
                  onTap: () => Navigator.pop(context),
                ),
                const SizedBox(width: 12),
                AppAvatar(
                  name: widget.otherUserName,
                  size: 42,
                  color: _palette.bright,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.otherUserName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(
                            Icons.inventory_2_outlined,
                            size: 12,
                            color: Colors.white.withValues(alpha: 0.75),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              // The donation this chat is about
                              widget.donationTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha: 0.78),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (hasPhone) ...[
                  const SizedBox(width: 8),
                  HeaderIconButton(
                    icon: Icons.phone_rounded,
                    tooltip: 'Call (Direct/Masked)',
                    onTap: () => ChatService.launchMaskedCall(widget.otherUserPhone),
                  ),
                ],
              ],
            ),
          ),

          // Messages
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _messagesStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const _MessagesSkeleton();
                }

                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return SingleChildScrollView(
                    child: AppEmptyState(
                      compact: true,
                      icon: Icons.waving_hand_outlined,
                      color: _palette.mid,
                      title: 'Start the Conversation',
                      message:
                          'Use quick replies or type below to coordinate pickup.',
                    ),
                  );
                }

                final messages = snapshot.data!.docs;
                WidgetsBinding.instance
                    .addPostFrameCallback((_) => _scrollToBottom());

                return ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final doc = messages[index];
                    final data = doc.data() as Map<String, dynamic>;
                    final isMe = data['senderId'] == _currentUserId;
                    final text = data['text'] as String? ?? '';
                    final isQuick = data['isQuickReply'] as bool? ?? false;
                    final timestamp = data['createdAt'] as Timestamp?;
                    final time = timestamp?.toDate();
                    final timeStr =
                        time != null ? DateFormat('HH:mm').format(time) : '';

                    // Neighbours, for grouping and day separators
                    Map<String, dynamic>? prev;
                    if (index > 0) {
                      prev = messages[index - 1].data() as Map<String, dynamic>;
                    }
                    final prevTime = (prev?['createdAt'] as Timestamp?)?.toDate();
                    final sameSenderAsPrev =
                        prev != null && prev['senderId'] == data['senderId'];
                    final newDay = time != null &&
                        (prevTime == null ||
                            prevTime.year != time.year ||
                            prevTime.month != time.month ||
                            prevTime.day != time.day);

                    Widget bubble = _MessageBubble(
                      text: text,
                      time: timeStr,
                      isMe: isMe,
                      isQuick: isQuick,
                      palette: _palette,
                    );

                    // Only a message that has just arrived animates in, so
                    // scrolling back through history stays still.
                    final justArrived = index == messages.length - 1 &&
                        (time == null ||
                            DateTime.now().difference(time).inSeconds.abs() < 4);
                    if (justArrived) {
                      bubble = FadeSlideIn(
                        key: ValueKey('in-${doc.id}'),
                        duration: const Duration(milliseconds: 260),
                        offset: Offset(isMe ? 14 : -14, 8),
                        child: bubble,
                      );
                    }

                    return Column(
                      key: ValueKey(doc.id),
                      children: [
                        if (newDay) _DayChip(label: _dayLabel(time)),
                        Padding(
                          padding: EdgeInsets.only(
                            top: index == 0 || newDay
                                ? 0
                                : (sameSenderAsPrev ? 4 : 12),
                          ),
                          child: Align(
                            alignment: isMe
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: bubble,
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),

          // Quick replies
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _quickReplies.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final reply = _quickReplies[index];
                return Pressable(
                  haptic: true,
                  pressedScale: 0.95,
                  onTap: () => _sendMessage(reply, isQuickReply: true),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius:
                          BorderRadius.circular(AppDimensions.radiusRound),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      reply,
                      style: GoogleFonts.inter(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),

          // Composer
          Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppColors.divider)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _textController,
                        textInputAction: TextInputAction.send,
                        textCapitalization: TextCapitalization.sentences,
                        minLines: 1,
                        maxLines: 4,
                        onSubmitted: (val) => _sendMessage(val),
                        style: GoogleFonts.inter(
                          fontSize: 14.5,
                          color: AppColors.ink,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Type a message...',
                          isDense: true,
                          fillColor: AppColors.mist,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 12,
                          ),
                          border: _composerBorder(Colors.transparent),
                          enabledBorder: _composerBorder(Colors.transparent),
                          focusedBorder: _composerBorder(_palette.mid),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _textController,
                      builder: (context, value, _) {
                        final canSend = value.text.trim().isNotEmpty;
                        return Pressable(
                          haptic: true,
                          pressedScale: 0.9,
                          onTap: () => _sendMessage(_textController.text),
                          child: Semantics(
                            label: 'Send message',
                            button: true,
                            child: AnimatedContainer(
                              duration: AppDurations.fast,
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: canSend ? _palette.mid : AppColors.mist,
                                boxShadow: canSend
                                    ? AppColors.glow(_palette.mid, alpha: 0.3)
                                    : null,
                              ),
                              child: Icon(
                                Icons.arrow_upward_rounded,
                                color: canSend ? Colors.white : AppColors.faint,
                                size: 22,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  OutlineInputBorder _composerBorder(Color color) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: BorderSide(color: color, width: 1.4),
      );
}

class _MessageBubble extends StatelessWidget {
  final String text;
  final String time;
  final bool isMe;
  final bool isQuick;
  final RolePalette palette;

  const _MessageBubble({
    required this.text,
    required this.time,
    required this.isMe,
    required this.isQuick,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    const big = Radius.circular(20);
    const small = Radius.circular(6);

    return Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.78,
      ),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      decoration: BoxDecoration(
        color: isMe ? palette.mid : Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: big,
          topRight: big,
          bottomLeft: isMe ? big : small,
          bottomRight: isMe ? small : big,
        ),
        border: isMe ? null : Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment:
            isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            style: GoogleFonts.inter(
              fontSize: 14.5,
              color: isMe ? Colors.white : AppColors.ink,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isQuick) ...[
                Icon(
                  Icons.bolt_rounded,
                  size: 12,
                  color: isMe
                      ? Colors.white.withValues(alpha: 0.75)
                      : AppColors.mediumGray,
                ),
                const SizedBox(width: 2),
                Text(
                  'Quick Reply',
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: isMe
                        ? Colors.white.withValues(alpha: 0.75)
                        : AppColors.mediumGray,
                  ),
                ),
                if (time.isNotEmpty) const SizedBox(width: 6),
              ],
              if (time.isNotEmpty)
                Text(
                  time,
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    color: isMe
                        ? Colors.white.withValues(alpha: 0.75)
                        : AppColors.mediumGray,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  final String label;
  const _DayChip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: AppColors.mist,
            borderRadius: BorderRadius.circular(AppDimensions.radiusRound),
          ),
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.slate,
            ),
          ),
        ),
      ),
    );
  }
}

/// A few bubble-shaped placeholders while the conversation loads.
class _MessagesSkeleton extends StatelessWidget {
  const _MessagesSkeleton();

  @override
  Widget build(BuildContext context) {
    Widget row(bool right, double width) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Align(
            alignment: right ? Alignment.centerRight : Alignment.centerLeft,
            child: Skeleton(width: width, height: 44, radius: 20),
          ),
        );

    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        row(false, 210),
        row(true, 160),
        row(false, 250),
        row(true, 190),
      ],
    );
  }
}
