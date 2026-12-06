import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:harvest/core/constants/app_constants.dart';
import 'package:harvest/core/widgets/app_ui.dart';
import 'package:harvest/core/widgets/rescue_widgets.dart';
import 'package:harvest/features/chat/screens/chat_list_screen.dart';

class DonorDashboardScreen extends StatefulWidget {
  const DonorDashboardScreen({super.key});

  @override
  State<DonorDashboardScreen> createState() => _DonorDashboardScreenState();
}

class _DonorDashboardScreenState extends State<DonorDashboardScreen> {
  static const RolePalette _palette = RolePalette.donor;

  /// Space below the last section so it clears the floating nav and the FAB.
  static const double _bottomClearance = 176;

  int _selectedIndex = 0;

  // Real-time stats
  int totalDonations = 0;
  int activeListings = 0;
  int completedDonations = 0;
  int totalRequests = 0;
  bool _isLoadingStats = true;

  @override
  void initState() {
    super.initState();
    _loadDonorStats();
  }

  // ─── DATA (unchanged) ─────────────────────────────────────────────────────

  Future<void> _loadDonorStats() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      // Guest: nothing to load, so show zeros rather than a permanent dash.
      if (mounted) setState(() => _isLoadingStats = false);
      return;
    }

    try {
      final donationsSnapshot = await FirebaseFirestore.instance.collection('donations').where('donorId', isEqualTo: user.uid).get();

      final activeSnapshot = await FirebaseFirestore.instance.collection('donations').where('donorId', isEqualTo: user.uid).where('status', isEqualTo: 'available').get();

      final completedSnapshot = await FirebaseFirestore.instance.collection('donations').where('donorId', isEqualTo: user.uid).where('status', isEqualTo: 'completed').get();

      // Update core donation counters first so they don't stay at 0
      // when request counting has a transient failure.
      if (!mounted) return;
      setState(() {
        totalDonations = donationsSnapshot.docs.length;
        activeListings = activeSnapshot.docs.length;
        completedDonations = completedSnapshot.docs.length;
        _isLoadingStats = false;
      });

      int requestCount = 0;
      for (final doc in donationsSnapshot.docs) {
        try {
          final requests = await FirebaseFirestore.instance.collection('requests').where('donationId', isEqualTo: doc.id).get();
          requestCount += requests.docs.length;
        } catch (e) {
          debugPrint('Error counting requests for donation ${doc.id}: $e');
        }
      }

      if (!mounted) return;
      setState(() => totalRequests = requestCount);
    } catch (e) {
      debugPrint('Error loading stats: $e');
      if (!mounted) return;
      setState(() => _isLoadingStats = false);
    }
  }

  String _formatTime(Timestamp? timestamp) {
    if (timestamp == null) return 'Just now';
    final now = DateTime.now();
    final date = timestamp.toDate();
    final difference = now.difference(date);
    if (difference.inDays > 0) {
      return '${difference.inDays}d ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours}h ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}m ago';
    } else {
      return 'Just now';
    }
  }

  // ─── NAVIGATION (unchanged targets) ───────────────────────────────────────

  void _openPostDonation() {
    Navigator.pushNamed(context, '/post-donation').then((_) => _loadDonorStats());
  }

  void _openTracking() => Navigator.pushNamed(context, '/donation-tracking');

  void _openDonorRequests() {
    Navigator.pushNamed(context, '/requests', arguments: {'isDonorView': true});
  }

  // ─── BUILD ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      extendBody: true,
      body: RefreshIndicator(
        onRefresh: _loadDonorStats,
        color: _palette.mid,
        backgroundColor: AppColors.surface,
        strokeWidth: 2.5,
        child: SingleChildScrollView(
          // Clamping keeps the hero glued to the top edge on overscroll.
          physics: const AlwaysScrollableScrollPhysics(
            parent: ClampingScrollPhysics(),
          ),
          padding: const EdgeInsets.only(bottom: _bottomClearance),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHero(),
              const SizedBox(height: 24),
              // One orchestrated entrance: hero settles, stats count up,
              // then the sections rise in sequence (all done by ~800ms).
              FadeSlideIn(
                delay: const Duration(milliseconds: 200),
                child: _buildQuickActions(),
              ),
              FadeSlideIn(
                delay: const Duration(milliseconds: 270),
                child: _buildActiveDonations(),
              ),
              FadeSlideIn(
                delay: const Duration(milliseconds: 340),
                child: _buildRecentActivity(),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FadeSlideIn(
        delay: const Duration(milliseconds: 380),
        child: _buildFAB(),
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  // ─── HERO ─────────────────────────────────────────────────────────────────

  Widget _buildHero() {
    final user = FirebaseAuth.instance.currentUser;
    // Prefer displayName, then email prefix, then a generic fallback
    final rawName = user?.displayName?.trim();
    final emailPrefix = user?.email?.split('@').first ?? '';
    final firstName = (rawName != null && rawName.isNotEmpty)
        ? rawName.split(' ').first
        : emailPrefix.isNotEmpty
            ? emailPrefix
            : 'Guest';
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning'
        : hour < 17
            ? 'Good afternoon'
            : 'Good evening';

    return AppHeroHeader(
      gradient: _palette.hero,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FadeSlideIn(
            duration: const Duration(milliseconds: 360),
            offset: const Offset(0, 10),
            child: Row(
              children: [
                Tooltip(
                  message: 'Profile',
                  child: Pressable(
                    onTap: () => Navigator.pushNamed(context, '/profile'),
                    pressedScale: 0.92,
                    child: AppAvatar(
                      name: (rawName != null && rawName.isNotEmpty) ? rawName : firstName,
                      imageUrl: user?.photoURL,
                      size: 44,
                      color: _palette.mid,
                      ring: true,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        greeting,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withValues(alpha: 0.72),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        firstName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                          height: 1.2,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                HeaderIconButton(
                  icon: Icons.notifications_none_rounded,
                  tooltip: 'Requests',
                  badgeCount: totalRequests,
                  onTap: () => Navigator.pushNamed(context, '/requests'),
                ),
                const SizedBox(width: 8),
                HeaderIconButton(
                  icon: Icons.chat_bubble_outline_rounded,
                  tooltip: 'Messages',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ChatListScreen()),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          FadeSlideIn(
            delay: const Duration(milliseconds: 90),
            duration: const Duration(milliseconds: 360),
            offset: const Offset(0, 10),
            child: _buildHeroStats(),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroStats() {
    final divider = Container(
      width: 1,
      margin: const EdgeInsets.symmetric(vertical: 12),
      color: Colors.white.withValues(alpha: 0.14),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'TOTAL DONATIONS',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                      color: Colors.white.withValues(alpha: 0.65),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      _HeroNumber(
                        loading: _isLoadingStats,
                        value: totalDonations,
                        style: GoogleFonts.outfit(
                          fontSize: 44,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.2,
                          height: 1.0,
                          color: Colors.white,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'all time',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppDimensions.radiusRound),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.verified_rounded, size: 14, color: AppColors.wheat),
                  const SizedBox(width: 5),
                  Text(
                    'Verified donor',
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      height: 1.1,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(AppDimensions.radiusL),
            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _HeroStat(
                    label: 'Active',
                    value: activeListings,
                    loading: _isLoadingStats,
                    onTap: _openTracking,
                  ),
                ),
                divider,
                Expanded(
                  child: _HeroStat(
                    label: 'Completed',
                    value: completedDonations,
                    loading: _isLoadingStats,
                  ),
                ),
                divider,
                Expanded(
                  child: _HeroStat(
                    label: 'Requests',
                    value: totalRequests,
                    loading: _isLoadingStats,
                    onTap: _openDonorRequests,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ─── QUICK ACTIONS ────────────────────────────────────────────────────────

  Widget _buildQuickActions() {
    const actions = [
      _ActionItem(icon: Icons.add_rounded, label: 'Post', route: '/post-donation'),
      _ActionItem(icon: Icons.map_rounded, label: 'Map', route: '/map-view'),
      _ActionItem(icon: Icons.inbox_rounded, label: 'Requests', route: '/requests'),
      _ActionItem(icon: Icons.track_changes_rounded, label: 'Track', route: '/donation-tracking'),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Quick actions'),
          const SizedBox(height: 14),
          Row(
            children: [
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(
                  child: _buildActionTile(
                    actions[i],
                    primary: actions[i].route == '/post-donation',
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionTile(_ActionItem a, {required bool primary}) {
    return Pressable(
      pressedScale: 0.95,
      onTap: () {
        if (a.route == '/post-donation') {
          _openPostDonation();
        } else if (a.route == '/requests') {
          _openDonorRequests();
        } else {
          Navigator.pushNamed(context, a.route);
        }
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppDimensions.radiusL),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconBadge(
              icon: a.icon,
              size: 44,
              color: primary ? Colors.white : _palette.mid,
              background: primary ? _palette.mid : _palette.pale,
            ),
            const SizedBox(height: 9),
            Text(
              a.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── ACTIVE DONATIONS ─────────────────────────────────────────────────────

  Widget _buildActiveDonations() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      // Guest: explain why the lists are empty and offer the way in.
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: AppCard(
          padding: EdgeInsets.zero,
          child: AppEmptyState(
            compact: true,
            icon: Icons.volunteer_activism_rounded,
            title: 'Sign in to start donating',
            message:
                'Your donations, requests and activity appear here once you are logged in.',
            actionLabel: 'Login',
            actionIcon: Icons.login_rounded,
            onAction: () => Navigator.pushNamed(context, '/login'),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: 'Active donations',
            actionLabel: 'See all',
            actionColor: _palette.mid,
            onAction: _openTracking,
          ),
          const SizedBox(height: 14),
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('donations').where('donorId', isEqualTo: user.uid).snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return _switchState(
                  Column(
                    key: const ValueKey('loading'),
                    children: const [
                      SkeletonCard(),
                      SizedBox(height: 12),
                      SkeletonCard(),
                    ],
                  ),
                );
              }

              if (snapshot.hasError) {
                debugPrint('❌ Active donations error: ${snapshot.error}');
              }

              // Filter for available donations locally to avoid compound index
              final allDocs = snapshot.data?.docs ?? [];
              final activeDocs = allDocs.where((doc) {
                final data = doc.data() as Map<String, dynamic>;
                return data['status'] == 'available' && (data['isActive'] == true || data['isActive'] == null);
              }).toList();

              // Sort locally by createdAt descending
              activeDocs.sort((a, b) {
                final aData = a.data() as Map<String, dynamic>;
                final bData = b.data() as Map<String, dynamic>;
                final aTime = aData['createdAt'] as Timestamp?;
                final bTime = bData['createdAt'] as Timestamp?;
                if (aTime == null || bTime == null) return 0;
                return bTime.compareTo(aTime);
              });

              final limitedDocs = activeDocs.take(5).toList();

              if (limitedDocs.isEmpty) {
                return _switchState(
                  AppEmptyState(
                    key: const ValueKey('empty'),
                    compact: true,
                    icon: Icons.spa_rounded,
                    color: _palette.mid,
                    title: 'No active listings',
                    message: 'Post your first donation and start making impact.',
                    actionLabel: 'Post a donation',
                    actionIcon: Icons.add_rounded,
                    onAction: _openPostDonation,
                  ),
                );
              }

              return _switchState(
                Column(
                  key: const ValueKey('content'),
                  children: [
                    for (var index = 0; index < limitedDocs.length; index++)
                      Padding(
                        key: ValueKey(limitedDocs[index].id),
                        padding: EdgeInsets.only(top: index == 0 ? 0 : 12),
                        child: FadeSlideIn(
                          index: index,
                          child: _buildDonationItem(limitedDocs[index]),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDonationItem(QueryDocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final images = data['imageUrls'] as List?;
    final firstImage = (images != null && images.isNotEmpty) ? images[0] : null;

    return FutureBuilder<QuerySnapshot>(
      future: FirebaseFirestore.instance.collection('requests').where('donationId', isEqualTo: doc.id).get(),
      builder: (context, requestSnapshot) {
        final requestCount = requestSnapshot.hasData ? requestSnapshot.data!.docs.length : 0;
        return _buildDonationCard(
          title: (data['title'] ?? 'Untitled').toString(),
          category: (data['category'] ?? 'Other').toString(),
          status: (data['status'] ?? 'available').toString(),
          requests: requestCount,
          imageUrl: firstImage is String ? firstImage : null,
          data: data,
        );
      },
    );
  }

  Widget _buildDonationCard({
    required String title,
    required String category,
    required String status,
    required int requests,
    String? imageUrl,
    Map<String, dynamic>? data,
  }) {
    final hasRequests = requests > 0;
    return AppCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          AppNetworkImage(
            url: imageUrl,
            width: 68,
            height: 68,
            borderRadius: BorderRadius.circular(AppDimensions.radiusM),
            placeholderColor: _palette.mid,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                    height: 1.2,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.category_rounded, size: 13, color: AppColors.mediumGray),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        category,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.slate,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    StatusPill.forStatus(status, dense: true),
                    const SizedBox(width: 10),
                    Icon(
                      hasRequests ? Icons.inbox_rounded : Icons.hourglass_empty_rounded,
                      size: 13,
                      color: hasRequests ? AppColors.ink : AppColors.mediumGray,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        hasRequests ? '$requests ${requests == 1 ? 'request' : 'requests'}' : 'Waiting for requests',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 12,
                          fontWeight: hasRequests ? FontWeight.w700 : FontWeight.w500,
                          color: hasRequests ? AppColors.ink : AppColors.mediumGray,
                        ),
                      ),
                    ),
                  ],
                ),
                // Live dispatch / rescue-tier status
                if (data != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: DispatchStatusLine(donation: data),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── RECENT ACTIVITY ──────────────────────────────────────────────────────

  Widget _buildRecentActivity() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Recent activity'),
          const SizedBox(height: 14),
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('donations').where('donorId', isEqualTo: user.uid).snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return _switchState(
                  Column(
                    key: const ValueKey('loading'),
                    children: const [
                      SkeletonCard(showThumbnail: false),
                      SizedBox(height: 12),
                      SkeletonCard(showThumbnail: false),
                    ],
                  ),
                );
              }

              final allDocs = snapshot.data?.docs ?? [];
              final sortedDocs = allDocs.toList();
              sortedDocs.sort((a, b) {
                final aData = a.data() as Map<String, dynamic>;
                final bData = b.data() as Map<String, dynamic>;
                final aTime = aData['createdAt'] as Timestamp?;
                final bTime = bData['createdAt'] as Timestamp?;
                if (aTime == null || bTime == null) return 0;
                return bTime.compareTo(aTime);
              });

              final limitedDocs = sortedDocs.take(5).toList();

              if (limitedDocs.isEmpty) {
                // Deliberately quiet: the section above already carries the
                // full empty state and its call to action.
                return _switchState(
                  Container(
                    key: const ValueKey('empty'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.mist,
                      borderRadius: BorderRadius.circular(AppDimensions.radiusL),
                    ),
                    child: Row(
                      children: [
                        const IconBadge(
                          icon: Icons.history_rounded,
                          size: 40,
                          color: AppColors.mediumGray,
                          background: AppColors.surface,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'No activity yet',
                                style: GoogleFonts.inter(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.ink,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Your donation history will appear here.',
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  height: 1.4,
                                  color: AppColors.slate,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return _switchState(
                AppCard(
                  key: const ValueKey('content'),
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (var index = 0; index < limitedDocs.length; index++) ...[
                        if (index > 0)
                          const Divider(
                            height: 1,
                            thickness: 1,
                            indent: 68,
                            color: AppColors.divider,
                          ),
                        _buildActivityRow(limitedDocs[index]),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildActivityRow(QueryDocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    final status = data['status'] ?? 'available';
    final timestamp = data['createdAt'] as Timestamp?;

    IconData icon;
    String title;

    switch (status) {
      case 'completed':
        icon = Icons.check_circle_rounded;
        title = 'Donation completed';
        break;
      case 'claimed':
        icon = Icons.handshake_rounded;
        title = 'Donation claimed';
        break;
      default:
        icon = Icons.add_circle_rounded;
        title = 'New donation posted';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          IconBadge(icon: icon, size: 40, color: _palette.mid, background: _palette.pale),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  (data['title'] ?? 'Untitled donation').toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    color: AppColors.slate,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            _formatTime(timestamp),
            style: GoogleFonts.inter(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: AppColors.mediumGray,
            ),
          ),
        ],
      ),
    );
  }

  /// Cross-fades between loading / empty / content and eases the height
  /// change so the sections below don't jump.
  Widget _switchState(Widget child) {
    return AnimatedSize(
      duration: AppDurations.medium,
      curve: AppMotion.enter,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: AppDurations.medium,
        switchInCurve: AppMotion.enter,
        switchOutCurve: AppMotion.exit,
        layoutBuilder: (currentChild, previousChildren) => Stack(
          alignment: Alignment.topCenter,
          children: [
            ...previousChildren,
            if (currentChild != null) currentChild,
          ],
        ),
        child: child,
      ),
    );
  }

  // ─── FAB ──────────────────────────────────────────────────────────────────

  Widget _buildFAB() {
    return Pressable(
      onTap: _openPostDonation,
      haptic: true,
      pressedScale: 0.95,
      child: Container(
        height: 52,
        padding: const EdgeInsets.only(left: 16, right: 20),
        decoration: BoxDecoration(
          gradient: AppColors.primaryGradient,
          borderRadius: BorderRadius.circular(AppDimensions.radiusM + 2),
          boxShadow: AppColors.glow(_palette.mid, alpha: 0.32),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.add_rounded, color: Colors.white, size: 22),
            const SizedBox(width: 8),
            Text(
              'Post donation',
              style: GoogleFonts.inter(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.1,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── BOTTOM NAV ───────────────────────────────────────────────────────────

  Widget _buildBottomNav() {
    const items = [
      AppNavItem(icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: 'Home'),
      AppNavItem(icon: Icons.format_list_bulleted_rounded, label: 'Donations'),
      AppNavItem(icon: Icons.map_outlined, activeIcon: Icons.map_rounded, label: 'Map'),
      AppNavItem(icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded, label: 'Profile'),
    ];
    const routes = ['', '/donation-tracking', '/map-view', '/profile'];

    return AppBottomNav(
      items: items,
      currentIndex: _selectedIndex,
      color: _palette.mid,
      onTap: (i) {
        if (_selectedIndex == i) return;
        setState(() => _selectedIndex = i);
        if (routes[i].isNotEmpty) {
          Navigator.pushNamed(context, routes[i]);
        }
      },
    );
  }
}

// ─── SUPPORTING PIECES ──────────────────────────────────────────────────────

class _ActionItem {
  final IconData icon;
  final String label;
  final String route;
  const _ActionItem({required this.icon, required this.label, required this.route});
}

/// A hero figure: a dash while stats load, then the number counting up.
class _HeroNumber extends StatelessWidget {
  final bool loading;
  final int value;
  final TextStyle style;

  const _HeroNumber({
    required this.loading,
    required this.value,
    required this.style,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppDurations.fast,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: Alignment.centerLeft,
        children: [
          ...previousChildren,
          if (currentChild != null) currentChild,
        ],
      ),
      child: loading
          ? Text(
              '–',
              key: const ValueKey('loading'),
              style: style.copyWith(color: Colors.white.withValues(alpha: 0.45)),
            )
          : AnimatedCount(
              key: const ValueKey('value'),
              value: value,
              style: style,
              duration: const Duration(milliseconds: 650),
            ),
    );
  }
}

/// One cell of the secondary stat strip inside the hero.
class _HeroStat extends StatelessWidget {
  final String label;
  final int value;
  final bool loading;
  final VoidCallback? onTap;

  const _HeroStat({
    required this.label,
    required this.value,
    required this.loading,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final labelColor = Colors.white.withValues(alpha: 0.75);
    return Pressable(
      onTap: onTap,
      pressedScale: 0.95,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            _HeroNumber(
              loading: loading,
              value: value,
              style: GoogleFonts.outfit(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                height: 1.1,
                color: Colors.white,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: labelColor,
                    ),
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 2),
                  Icon(Icons.chevron_right_rounded, size: 15, color: labelColor),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
