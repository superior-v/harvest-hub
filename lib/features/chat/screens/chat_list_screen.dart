import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:harvest/core/constants/app_constants.dart';
import 'package:harvest/core/services/chat_service.dart';
import 'package:harvest/core/services/user_preferences_service.dart';
import 'package:harvest/core/widgets/app_ui.dart';
import 'package:harvest/features/chat/screens/chat_screen.dart';

class ChatListScreen extends StatelessWidget {
  const ChatListScreen({super.key});

  /// "14:05" today, "Yesterday", weekday within a week, otherwise "12 Mar".
  static String _formatWhen(DateTime? time) {
    if (time == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(time.year, time.month, time.day);
    final diff = today.difference(day).inDays;
    if (diff <= 0) return DateFormat('HH:mm').format(time);
    if (diff == 1) return 'Yesterday';
    if (diff < 7) return DateFormat('EEE').format(time);
    return DateFormat('d MMM').format(time);
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
    final chatService = ChatService();
    final palette = RolePalette.of(UserPreferencesService.getUserRoleSync());

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          AppHeroHeader(
            gradient: palette.hero,
            showBack: Navigator.canPop(context),
            title: 'Messages',
            subtitle: 'Coordinate pickups with donors and recipients',
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: chatService.getUserChatsStream(currentUserId),
              builder: (context, snapshot) {
                final Widget body;

                if (snapshot.connectionState == ConnectionState.waiting) {
                  body = const SkeletonList(
                    key: ValueKey('loading'),
                    count: 5,
                    padding: EdgeInsets.fromLTRB(20, 20, 20, 24),
                  );
                } else if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  body = AppEmptyState(
                    key: const ValueKey('empty'),
                    icon: Icons.forum_outlined,
                    color: palette.mid,
                    title: 'No Messages Yet',
                    message:
                        'When you request food or coordinate with donors, your conversations will appear here.',
                  );
                } else {
                  final chats = List<DocumentSnapshot>.from(snapshot.data!.docs);
                  chats.sort((a, b) {
                    final aData = a.data() as Map<String, dynamic>?;
                    final bData = b.data() as Map<String, dynamic>?;
                    final aTime = (aData?['lastMessageAt'] as Timestamp?)?.toDate() ??
                        DateTime(2000);
                    final bTime = (bData?['lastMessageAt'] as Timestamp?)?.toDate() ??
                        DateTime(2000);
                    return bTime.compareTo(aTime);
                  });

                  body = ListView.separated(
                    key: const ValueKey('list'),
                    padding: EdgeInsets.fromLTRB(
                      20,
                      20,
                      20,
                      24 + MediaQuery.of(context).padding.bottom,
                    ),
                    itemCount: chats.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final doc = chats[index];
                      final data = doc.data() as Map<String, dynamic>;
                      final participants =
                          List<String>.from(data['participants'] ?? []);
                      final otherUserId = participants.firstWhere(
                        (id) => id != currentUserId,
                        orElse: () => '',
                      );
                      final participantNames =
                          data['participantNames'] as Map<String, dynamic>? ?? {};
                      final otherUserName =
                          participantNames[otherUserId] as String? ?? 'User';
                      final donationTitle =
                          data['donationTitle'] as String? ?? 'Donation';
                      final lastMessage =
                          data['lastMessage'] as String? ?? 'No messages';
                      final timestamp = data['lastMessageAt'] as Timestamp?;

                      final tile = _ChatTile(
                        name: otherUserName,
                        donationTitle: donationTitle,
                        lastMessage: lastMessage,
                        when: _formatWhen(timestamp?.toDate()),
                        palette: palette,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ChatScreen(
                                chatId: doc.id,
                                otherUserName: otherUserName,
                                donationTitle: donationTitle,
                              ),
                            ),
                          );
                        },
                      );

                      // Only the first screenful staggers in.
                      return index < 8
                          ? FadeSlideIn(
                              key: ValueKey(doc.id),
                              index: index,
                              child: tile,
                            )
                          : KeyedSubtree(key: ValueKey(doc.id), child: tile);
                    },
                  );
                }

                return AnimatedSwitcher(
                  duration: AppDurations.medium,
                  child: body,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatTile extends StatelessWidget {
  final String name;
  final String donationTitle;
  final String lastMessage;
  final String when;
  final RolePalette palette;
  final VoidCallback onTap;

  const _ChatTile({
    required this.name,
    required this.donationTitle,
    required this.lastMessage,
    required this.when,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppAvatar(name: name, size: 48, color: palette.mid),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    if (when.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Text(
                        when,
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.mediumGray,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  lastMessage,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    color: AppColors.slate,
                  ),
                ),
                const SizedBox(height: 8),
                // Which donation this conversation is about
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: palette.pale,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusXS + 2),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.inventory_2_outlined, size: 12, color: palette.mid),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          donationTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: palette.deep,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
