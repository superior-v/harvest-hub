import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:harvest/core/constants/app_constants.dart';
import 'package:harvest/core/widgets/app_ui.dart';
import 'package:harvest/models/donation_model.dart';

class DonationTrackingScreen extends StatefulWidget {
  const DonationTrackingScreen({super.key});

  @override
  State<DonationTrackingScreen> createState() => _DonationTrackingScreenState();
}

class _DonationTrackingScreenState extends State<DonationTrackingScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String _selectedFilter = 'All';

  final List<String> filters = [
    'All',
    'Active',
    'Matched',
    'Completed',
    'Cancelled'
  ];

  static const RolePalette _role = RolePalette.donor;
  static const double _tabBarHeight = 58;

  // One subscription per tab for the life of the screen, so changing a filter
  // re-renders the list without dropping back to the loading state.
  Stream<QuerySnapshot>? _donationsStream;
  Stream<QuerySnapshot>? _analyticsStream;

  // When the current list first appeared; items only stagger in around then.
  DateTime? _listEntranceAt;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _selectFilter(String filter) {
    if (filter == _selectedFilter) return;
    setState(() {
      _selectedFilter = filter;
      _listEntranceAt = null;
    });
  }

  // ─── STATUS HELPERS ───────────────────────────────────────────────────────

  IconData _statusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'active':
        return Icons.radio_button_checked_rounded;
      case 'matched':
        return Icons.handshake_rounded;
      case 'completed':
        return Icons.task_alt_rounded;
      case 'cancelled':
        return Icons.cancel_rounded;
      default:
        return Icons.circle_outlined;
    }
  }

  String _statusLabel(String status) {
    final s = status.trim();
    if (s.isEmpty) return 'Unknown';
    return '${s[0].toUpperCase()}${s.substring(1).toLowerCase()}';
  }

  /// The shared pill, plus this screen's own "matched" state.
  Widget _statusPill(String status, {bool dense = false}) {
    if (status.toLowerCase().trim() == 'matched') {
      return StatusPill(
        label: 'Matched',
        color: AppColors.info,
        icon: Icons.handshake_rounded,
        dense: dense,
      );
    }
    return StatusPill.forStatus(status, dense: dense);
  }

  String _relativeTime(DateTime date) {
    final days = DateTime.now().difference(date).inDays;
    return days <= 0 ? 'Today' : '${days}d ago';
  }

  DateTime? _docDate(Map<String, dynamic> data) {
    final value = data['postedDate'] ?? data['createdAt'];
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  // ─── TEXT STYLES ──────────────────────────────────────────────────────────

  TextStyle get _cardTitle => GoogleFonts.outfit(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        height: 1.2,
        color: AppColors.ink,
      );

  TextStyle get _meta => GoogleFonts.inter(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: AppColors.slate,
        height: 1.3,
      );

  TextStyle get _figure => GoogleFonts.outfit(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: AppColors.ink,
        height: 1.15,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  TextStyle get _caption => GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: AppColors.slate,
        height: 1.3,
      );

  // ─── BUILD ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(AppOverlays.onHero);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          _buildAppBar(innerBoxIsScrolled),
        ],
        body: TabBarView(
          controller: _tabController,
          children: [
            _KeepAlive(child: _buildDonationsTab()),
            _KeepAlive(child: _buildAnalyticsTab()),
          ],
        ),
      ),
    );
  }

  // ─── APP BAR ──────────────────────────────────────────────────────────────

  Widget _buildAppBar(bool innerBoxIsScrolled) {
    return SliverAppBar(
      expandedHeight: 194,
      floating: false,
      pinned: true,
      snap: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: _role.deep,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: AppOverlays.onHero,
      automaticallyImplyLeading: false,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(AppDimensions.radiusXL),
        ),
      ),
      leadingWidth: 62,
      leading: Padding(
        padding: const EdgeInsets.only(left: 20),
        child: Center(
          child: HeaderIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Back',
            onTap: () => Navigator.pop(context),
          ),
        ),
      ),
      titleSpacing: 12,
      centerTitle: false,
      title: AnimatedOpacity(
        duration: AppDurations.fast,
        opacity: innerBoxIsScrolled ? 1 : 0,
        child: Text(
          'Track donations',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.outfit(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            color: Colors.white,
          ),
        ),
      ),
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.pin,
        background: DecoratedBox(
          decoration: BoxDecoration(gradient: _role.hero),
          child: CustomPaint(
            painter: const FurrowPainter(),
            child: SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, _tabBarHeight + 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Track donations',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                          height: 1.15,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Monitor your giving journey, from post to pickup',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          height: 1.35,
                          color: Colors.white.withValues(alpha: 0.78),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(_tabBarHeight),
        child: Container(
          height: 44,
          margin: const EdgeInsets.fromLTRB(20, 0, 20, 14),
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(AppDimensions.radiusRound),
          ),
          child: TabBar(
            controller: _tabController,
            indicator: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(AppDimensions.radiusRound),
            ),
            indicatorSize: TabBarIndicatorSize.tab,
            indicatorPadding: EdgeInsets.zero,
            dividerColor: Colors.transparent,
            dividerHeight: 0,
            labelPadding: EdgeInsets.zero,
            splashFactory: NoSplash.splashFactory,
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            labelColor: _role.deep,
            unselectedLabelColor: Colors.white.withValues(alpha: 0.82),
            labelStyle: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
            unselectedLabelStyle: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
            tabs: const [
              Tab(height: 36, text: 'Donations'),
              Tab(height: 36, text: 'Analytics'),
            ],
          ),
        ),
      ),
    );
  }

  // ─── DONATIONS TAB ────────────────────────────────────────────────────────

  Widget _buildDonationsTab() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const SizedBox.shrink();

    _donationsStream ??= FirebaseFirestore.instance
        .collection('donations')
        .where('donorId', isEqualTo: user.uid)
        .snapshots();

    return StreamBuilder<QuerySnapshot>(
      stream: _donationsStream,
      builder: (context, snapshot) {
        final waiting = snapshot.connectionState == ConnectionState.waiting;
        final failed = !waiting && snapshot.hasError;

        var donations = <Donation>[];
        Map<String, int>? counts;

        if (!waiting && !failed) {
          final docs = snapshot.data?.docs ?? [];

          // Map to Donation models
          donations = docs.map((doc) {
            final data = doc.data() as Map<String, dynamic>;
            data['id'] = doc.id; // ensure ID is set

            // Handle Timestamp to String for fromMap
            if (data['postedDate'] == null) {
              if (data['createdAt'] is Timestamp) {
                data['postedDate'] = (data['createdAt'] as Timestamp).toDate().toIso8601String();
              } else {
                data['postedDate'] = DateTime.now().toIso8601String();
              }
            } else if (data['postedDate'] is Timestamp) {
              data['postedDate'] = (data['postedDate'] as Timestamp).toDate().toIso8601String();
            }

            if (data['pickupDate'] is Timestamp) {
              data['pickupDate'] = (data['pickupDate'] as Timestamp).toDate().toIso8601String();
            }

            return Donation.fromMap(data);
          }).toList();

          // Counts for the filter chips (before filtering)
          counts = {
            for (final f in filters)
              f: f == 'All'
                  ? donations.length
                  : donations.where((d) => d.status.toLowerCase() == f.toLowerCase()).length,
          };

          // Apply filter
          if (_selectedFilter != 'All') {
            donations = donations.where((d) => d.status.toLowerCase() == _selectedFilter.toLowerCase()).toList();
          }

          // Sort descending by date
          donations.sort((a, b) => b.postedDate.compareTo(a.postedDate));
        }

        late final Widget content;
        if (waiting) {
          content = const Align(
            key: ValueKey('loading'),
            alignment: Alignment.topCenter,
            child: SkeletonList(
              count: 4,
              padding: EdgeInsets.fromLTRB(20, 6, 20, 24),
            ),
          );
        } else if (failed) {
          content = SingleChildScrollView(
            key: const ValueKey('error'),
            child: AppEmptyState(
              icon: Icons.cloud_off_rounded,
              color: AppColors.error,
              title: 'Couldn\'t load your donations',
              message: 'Error: ${snapshot.error}',
            ),
          );
        } else if (donations.isEmpty) {
          final all = _selectedFilter == 'All';
          content = SingleChildScrollView(
            key: ValueKey('empty-$_selectedFilter'),
            child: AppEmptyState(
              icon: all ? Icons.volunteer_activism_rounded : Icons.inbox_rounded,
              color: _role.mid,
              title: all ? 'No donations yet' : 'No ${_selectedFilter.toLowerCase()} donations',
              message: all
                  ? 'Donations you post will show up here so you can follow them.'
                  : 'Nothing matches this status right now. Try a different filter.',
              actionLabel: all ? null : 'Show all',
              onAction: all ? null : () => _selectFilter('All'),
            ),
          );
        } else {
          final entrance = _listEntranceAt ??= DateTime.now();
          final staggering =
              DateTime.now().difference(entrance) < const Duration(milliseconds: 1000);
          content = ListView.separated(
            key: ValueKey('list-$_selectedFilter'),
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 32),
            itemCount: donations.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final card = _buildDonationCard(donations[index]);
              if (staggering && index < 8) {
                return FadeSlideIn(index: index, child: card);
              }
              return card;
            },
          );
        }

        return Column(
          children: [
            _buildFilterChips(counts),
            Expanded(
              child: AnimatedSwitcher(
                duration: AppDurations.medium,
                switchInCurve: AppMotion.enter,
                switchOutCurve: AppMotion.exit,
                child: content,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFilterChips([Map<String, int>? counts]) {
    return SizedBox(
      height: 60,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filter = filters[index];
          return Center(
            child: AppFilterChip(
              label: filter,
              selected: filter == _selectedFilter,
              color: _role.mid,
              count: counts?[filter],
              onTap: () => _selectFilter(filter),
            ),
          );
        },
      ),
    );
  }

  Widget _buildDonationCard(Donation donation) {
    final hasRecipient = donation.recipientName != null && donation.recipientName!.trim().isNotEmpty;
    final hasPickup = donation.status == 'matched' && donation.pickupDate != null;

    return AppCard(
      onTap: () => _showDonationDetails(donation),
      padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Thumbnail, title, meta, status, menu ──
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppNetworkImage(
                url: donation.imageUrls.isNotEmpty ? donation.imageUrls.first : null,
                width: 64,
                height: 64,
                borderRadius: BorderRadius.circular(AppDimensions.radiusM),
                placeholderIcon: _getCategoryIcon(donation.category),
                placeholderColor: _role.mid,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      donation.title,
                      style: _cardTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${donation.category} · ${donation.quantity}',
                      style: _meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    _statusPill(donation.status, dense: true),
                  ],
                ),
              ),
              SizedBox(
                width: 44,
                height: 44,
                child: IconButton(
                  tooltip: 'More options',
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.more_horiz_rounded, size: 22, color: AppColors.slate),
                  onPressed: () => _showOptionsMenu(donation),
                ),
              ),
            ],
          ),

          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(height: 1, thickness: 1, color: AppColors.divider),
                ),

                // ── Numbers ──
                Row(
                  children: [
                    Expanded(child: _buildStatItem('${donation.views}', 'Views')),
                    _buildStatDivider(),
                    Expanded(child: _buildStatItem('${donation.requests}', 'Requests')),
                    _buildStatDivider(),
                    Expanded(child: _buildStatItem(_relativeTime(donation.postedDate), 'Posted')),
                  ],
                ),

                if (hasRecipient) ...[
                  const SizedBox(height: 12),
                  _buildCardNote(Icons.person_outline_rounded, 'Recipient', donation.recipientName!),
                ],
                if (hasPickup) ...[
                  SizedBox(height: hasRecipient ? 6 : 12),
                  _buildCardNote(Icons.schedule_rounded, 'Pickup', _formatDate(donation.pickupDate!)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatDivider() {
    return Container(
      width: 1,
      height: 28,
      color: AppColors.divider,
      margin: const EdgeInsets.symmetric(horizontal: 12),
    );
  }

  Widget _buildStatItem(String value, String label) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value, style: _figure, maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 2),
        Text(label, style: _caption, maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    );
  }

  Widget _buildCardNote(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 15, color: AppColors.slate),
        const SizedBox(width: 6),
        Text(label, style: _meta),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
              height: 1.3,
            ),
          ),
        ),
      ],
    );
  }

  // ─── ANALYTICS TAB ────────────────────────────────────────────────────────

  Widget _buildAnalyticsTab() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return const SizedBox.shrink();

    _analyticsStream ??= FirebaseFirestore.instance
        .collection('donations')
        .where('donorId', isEqualTo: user.uid)
        .snapshots();

    return StreamBuilder<QuerySnapshot>(
      stream: _analyticsStream,
      builder: (context, snapshot) {
        late final Widget content;
        if (snapshot.connectionState == ConnectionState.waiting) {
          content = _buildAnalyticsSkeleton();
        } else {
          content = _buildAnalyticsContent(snapshot.data?.docs ?? []);
        }
        return AnimatedSwitcher(
          duration: AppDurations.medium,
          switchInCurve: AppMotion.enter,
          switchOutCurve: AppMotion.exit,
          child: content,
        );
      },
    );
  }

  Widget _buildAnalyticsSkeleton() {
    Widget row() => const Row(
          children: [
            Expanded(child: Skeleton(height: 116, radius: AppDimensions.radiusL)),
            SizedBox(width: 12),
            Expanded(child: Skeleton(height: 116, radius: AppDimensions.radiusL)),
          ],
        );
    return SingleChildScrollView(
      key: const ValueKey('analytics-loading'),
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Skeleton(width: 140, height: 18),
          const SizedBox(height: 16),
          row(),
          const SizedBox(height: 12),
          row(),
          const SizedBox(height: 28),
          const Skeleton(width: 190, height: 18),
          const SizedBox(height: 16),
          const Skeleton(height: 150, radius: AppDimensions.radiusL),
        ],
      ),
    );
  }

  Widget _buildAnalyticsContent(List<QueryDocumentSnapshot> docs) {
    int totalDonations = docs.length;
    int completedDonations = 0;
    int totalViews = 0;
    int totalRequests = 0;
    Map<String, int> categoryCounts = {};
    final activity = <({String title, String status, DateTime? date})>[];

    for (var doc in docs) {
      final data = doc.data() as Map<String, dynamic>;
      if (data['status'] == 'completed') completedDonations++;
      totalViews += (data['views'] as num?)?.toInt() ?? 0;
      totalRequests += (data['requests'] as num?)?.toInt() ?? 0;

      final category = data['category'] as String? ?? 'Other';
      categoryCounts[category] = (categoryCounts[category] ?? 0) + 1;

      activity.add((
        title: (data['title'] as String?)?.trim().isNotEmpty == true
            ? (data['title'] as String).trim()
            : 'Untitled donation',
        status: data['status'] as String? ?? '',
        date: _docDate(data),
      ));
    }

    // Sort categories by count
    final sortedCategories = categoryCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final maxCategoryCount = sortedCategories.isEmpty ? 1 : sortedCategories.first.value;

    // Most recently posted first; undated entries last.
    activity.sort((a, b) {
      if (a.date == null && b.date == null) return 0;
      if (a.date == null) return 1;
      if (b.date == null) return -1;
      return b.date!.compareTo(a.date!);
    });
    final recent = activity.take(5).toList();
    final topCategories = sortedCategories.take(5).toList();

    return SingleChildScrollView(
      key: const ValueKey('analytics-content'),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Summary ──
          const FadeSlideIn(
            index: 0,
            child: SectionHeader(
              title: 'Your impact',
              subtitle: 'Making a difference every day',
            ),
          ),
          const SizedBox(height: 14),
          FadeSlideIn(
            index: 1,
            child: Row(
              children: [
                Expanded(
                  child: StatTile(
                    icon: Icons.volunteer_activism_rounded,
                    label: 'Total donations',
                    count: totalDonations,
                    color: _role.mid,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: StatTile(
                    icon: Icons.task_alt_rounded,
                    label: 'Completed',
                    count: completedDonations,
                    color: _role.mid,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FadeSlideIn(
            index: 2,
            child: Row(
              children: [
                Expanded(
                  child: StatTile(
                    icon: Icons.visibility_rounded,
                    label: 'Total views',
                    count: totalViews,
                    color: _role.mid,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: StatTile(
                    icon: Icons.favorite_rounded,
                    label: 'Total requests',
                    count: totalRequests,
                    color: _role.mid,
                  ),
                ),
              ],
            ),
          ),

          if (docs.isEmpty)
            FadeSlideIn(
              index: 3,
              child: AppEmptyState(
                compact: true,
                icon: Icons.insights_rounded,
                color: _role.mid,
                title: 'Nothing to chart yet',
                message: 'Post a donation and your categories and activity will appear here.',
              ),
            ),

          // ── Category bars ──
          if (topCategories.isNotEmpty) ...[
            const SizedBox(height: 28),
            FadeSlideIn(
              index: 3,
              child: _buildSectionCard(
                title: 'Most donated categories',
                subtitle: 'Number of donations per category',
                child: Column(
                  children: [
                    for (var i = 0; i < topCategories.length; i++)
                      _buildCategoryBar(
                        topCategories[i].key,
                        topCategories[i].value,
                        maxCategoryCount,
                        isLast: i == topCategories.length - 1,
                      ),
                  ],
                ),
              ),
            ),
          ],

          // ── Recent activity ──
          if (recent.isNotEmpty) ...[
            const SizedBox(height: 28),
            FadeSlideIn(
              index: 4,
              child: _buildSectionCard(
                title: 'Recent activity',
                subtitle: 'Your latest posts and where they stand',
                child: Column(
                  children: [
                    for (var i = 0; i < recent.length; i++)
                      _buildActivityItem(
                        _statusIcon(recent[i].status),
                        recent[i].title,
                        recent[i].date == null
                            ? _statusLabel(recent[i].status)
                            : '${_statusLabel(recent[i].status)} · posted ${_relativeTime(recent[i].date!).toLowerCase()}',
                        isLast: i == recent.length - 1,
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required Widget child,
    String? subtitle,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: title,
          subtitle: subtitle,
          actionLabel: actionLabel,
          onAction: onAction,
        ),
        const SizedBox(height: 14),
        AppCard(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ],
    );
  }

  /// One row of the category chart: label left, count right, bar beneath.
  /// Every bar is the same hue — length is the only encoding.
  Widget _buildCategoryBar(String category, int count, int max, {bool isLast = false}) {
    final fraction = max <= 0 ? 0.0 : (count / max).clamp(0.0, 1.0);
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    return Semantics(
      label: '$category, $count ${count == 1 ? 'donation' : 'donations'}',
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.only(bottom: isLast ? 0 : 16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '$count',
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: fraction),
              duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 450),
              curve: AppMotion.emphasized,
              builder: (context, value, _) => Container(
                height: 8,
                decoration: BoxDecoration(
                  color: AppColors.dew,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusRound),
                ),
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: value,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.primaryGreen,
                      borderRadius: BorderRadius.circular(AppDimensions.radiusRound),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// One step of the activity timeline: badge on a connecting rail, text, time.
  Widget _buildActivityItem(IconData icon, String text, String time, {bool isLast = false}) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              IconBadge(icon: icon, color: _role.mid, size: 34),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 1.5,
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: AppColors.divider,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    time,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _caption.copyWith(fontSize: 11.5),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── BOTTOM SHEET: DONATION DETAILS ───────────────────────────────────────

  void _showDonationDetails(Donation donation) {
    final hasRecipient = donation.recipientName != null && donation.recipientName!.trim().isNotEmpty;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        minChildSize: 0.5,
        expand: false,
        builder: (context, scrollController) => Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(AppDimensions.radiusXL)),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListView(
            controller: scrollController,
            padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).padding.bottom),
            children: [
              const SheetHandle(),
              const SizedBox(height: 8),
              // Sheet header
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppNetworkImage(
                    url: donation.imageUrls.isNotEmpty ? donation.imageUrls.first : null,
                    width: 60,
                    height: 60,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusM),
                    placeholderIcon: _getCategoryIcon(donation.category),
                    placeholderColor: _role.mid,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          donation.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.outfit(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                            height: 1.2,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          donation.category,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _meta,
                        ),
                        const SizedBox(height: 8),
                        _statusPill(donation.status),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Description
              if (donation.description.trim().isNotEmpty) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.mist,
                    borderRadius: BorderRadius.circular(AppDimensions.radiusM),
                  ),
                  child: Text(
                    donation.description,
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      color: AppColors.slate,
                      height: 1.55,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              // Numbers
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Expanded(child: _buildStatItem('${donation.views}', 'Views')),
                    _buildStatDivider(),
                    Expanded(child: _buildStatItem('${donation.requests}', 'Requests')),
                    _buildStatDivider(),
                    Expanded(child: _buildStatItem(_relativeTime(donation.postedDate), 'Posted')),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(top: 8, bottom: 4),
                child: Divider(height: 1, thickness: 1, color: AppColors.divider),
              ),

              // Detail rows
              InfoRow(
                icon: Icons.inventory_2_rounded,
                label: 'Quantity',
                value: donation.quantity,
                color: _role.mid,
              ),
              InfoRow(
                icon: Icons.fact_check_rounded,
                label: 'Condition',
                value: donation.condition,
                color: _role.mid,
              ),
              InfoRow(
                icon: Icons.location_on_rounded,
                label: 'Location',
                value: donation.location,
                color: _role.mid,
              ),
              InfoRow(
                icon: Icons.calendar_today_rounded,
                label: 'Posted',
                value: _formatDate(donation.postedDate),
                color: _role.mid,
              ),
              if (hasRecipient)
                InfoRow(
                  icon: Icons.person_rounded,
                  label: 'Recipient',
                  value: donation.recipientName!,
                  color: _role.mid,
                ),
              if (donation.pickupDate != null)
                InfoRow(
                  icon: Icons.schedule_rounded,
                  label: 'Pickup',
                  value: _formatDate(donation.pickupDate!),
                  color: _role.mid,
                ),
              const SizedBox(height: 20),

              // Action buttons
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.edit_rounded, size: 18),
                        label: const Text('Edit'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: GradientButton(
                      label: 'Mark Complete',
                      icon: Icons.task_alt_rounded,
                      height: 52,
                      gradient: AppColors.primaryGradient,
                      glowColor: _role.mid,
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── BOTTOM SHEET: OPTIONS ────────────────────────────────────────────────

  void _showOptionsMenu(Donation donation) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppDimensions.radiusXL)),
        ),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SheetHandle(),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        donation.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    _statusPill(donation.status, dense: true),
                  ],
                ),
              ),
              _buildOptionTile(
                icon: Icons.edit_rounded,
                label: 'Edit Donation',
                onTap: () => Navigator.pop(context),
              ),
              _buildOptionTile(
                icon: Icons.share_rounded,
                label: 'Share',
                onTap: () => Navigator.pop(context),
              ),
              if (donation.status == 'active')
                _buildOptionTile(
                  icon: Icons.pause_circle_rounded,
                  label: 'Pause Donation',
                  onTap: () => Navigator.pop(context),
                ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                child: Divider(height: 1, thickness: 1, color: AppColors.divider),
              ),
              _buildOptionTile(
                icon: Icons.delete_rounded,
                label: 'Delete',
                destructive: true,
                onTap: () {
                  Navigator.pop(context);
                  _confirmDelete(donation);
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOptionTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool destructive = false,
  }) {
    final color = destructive ? AppColors.error : _role.mid;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(
            children: [
              IconBadge(icon: icon, color: color, size: 40),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: destructive ? AppColors.error : AppColors.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─── DELETE CONFIRM ───────────────────────────────────────────────────────

  void _confirmDelete(Donation donation) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this donation?'),
        content: Text(
          '"${donation.title}" will be removed from your donations, and this cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            style: TextButton.styleFrom(foregroundColor: AppColors.slate),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              AppSnack.success(context, 'Donation deleted');
            },
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  // ─── HELPERS (ALL UNCHANGED) ──────────────────────────────────────────────

  IconData _getCategoryIcon(String category) {
    switch (category.toLowerCase()) {
      case 'food':
        return Icons.restaurant_rounded;
      case 'clothes':
        return Icons.checkroom_rounded;
      case 'electronics':
        return Icons.devices_rounded;
      case 'books':
        return Icons.menu_book_rounded;
      case 'furniture':
        return Icons.chair_rounded;
      default:
        return Icons.inventory_2_rounded;
    }
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }
}

/// Keeps a tab's subtree (and its stream subscription) alive while the other
/// tab is showing.
class _KeepAlive extends StatefulWidget {
  final Widget child;
  const _KeepAlive({required this.child});

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
