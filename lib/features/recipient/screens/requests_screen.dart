import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:harvest/core/constants/app_constants.dart';
import 'package:harvest/core/services/firestore_service.dart';
import 'package:harvest/core/widgets/app_ui.dart';
import 'package:harvest/models/request_model.dart';

class RequestsScreen extends StatefulWidget {
  const RequestsScreen({super.key});

  @override
  State<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends State<RequestsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String _selectedFilter = 'All';
  final FirestoreService _firestoreService = FirestoreService();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  late Future<String> _userRoleFuture;

  final List<String> filters = [
    'All',
    'Pending',
    'Approved',
    'Rejected',
    'Completed',
    'Cancelled'
  ];

  bool _initializedRole = false;

  /// Role handed over by the route arguments, when there is one. Lets the
  /// screen wear the right tint from the first frame.
  String? _knownRole;

  /// The single tint source for the screen. Resolved from the role in [build].
  RolePalette _palette = RolePalette.recipient;

  /// Cards that already played their entrance, so scrolling back does not
  /// replay it.
  final Set<String> _entered = <String>{};

  static const double _tabBarHeight = 62;
  static const double _expandedHeight = 190;

  LinearGradient get _ctaGradient => LinearGradient(
        colors: [_palette.mid, _palette.deep],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedRole) {
      final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
      if (args != null && args.containsKey('isDonorView')) {
        final isDonorView = args['isDonorView'] == true;
        _knownRole = isDonorView ? 'donor' : 'recipient';
        _userRoleFuture = Future.value(_knownRole!);
      } else {
        _userRoleFuture = _resolveUserRole();
      }
      _initializedRole = true;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ─── BUILD ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _userRoleFuture,
      initialData: _knownRole,
      builder: (context, roleSnapshot) {
        final role = roleSnapshot.data?.toLowerCase();
        final isDonor = role == 'donor';
        _palette = isDonor ? RolePalette.donor : (role == 'farmer' ? RolePalette.farmer : RolePalette.recipient);

        return Scaffold(
          backgroundColor: AppColors.background,
          body: NestedScrollView(
            headerSliverBuilder: (context, innerBoxIsScrolled) => [
              _buildAppBar(isDonor),
            ],
            body: TabBarView(
              controller: _tabController,
              children: [
                _buildActiveTab(roleSnapshot),
                _buildHistoryTab(roleSnapshot),
              ],
            ),
          ),
        );
      },
    );
  }

  // ─── APP BAR ──────────────────────────────────────────────────────────────

  Widget _buildAppBar(bool isDonor) {
    final palette = _palette;
    final topInset = MediaQuery.of(context).padding.top;
    final title = isDonor ? 'Incoming requests' : 'My requests';
    final subtitle = isDonor ? 'Review and respond to recipient requests' : 'Track and manage donation requests';

    return SliverAppBar(
      expandedHeight: _expandedHeight,
      pinned: true,
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: palette.deep,
      surfaceTintColor: Colors.transparent,
      foregroundColor: Colors.white,
      automaticallyImplyLeading: false,
      systemOverlayStyle: AppOverlays.onHero,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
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
      flexibleSpace: LayoutBuilder(
        builder: (context, constraints) {
          final minHeight = topInset + kToolbarHeight + _tabBarHeight;
          final maxHeight = topInset + _expandedHeight;
          final t = ((constraints.maxHeight - minHeight) / (maxHeight - minHeight)).clamp(0.0, 1.0);

          return Stack(
            fit: StackFit.expand,
            children: [
              AnimatedContainer(
                duration: AppDurations.medium,
                decoration: BoxDecoration(gradient: palette.hero),
              ),
              const CustomPaint(painter: FurrowPainter()),
              // Collapsed: compact title beside the back button.
              Positioned(
                top: topInset,
                left: 74,
                right: 20,
                height: kToolbarHeight,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: (1 - t * 2).clamp(0.0, 1.0),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        title,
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
                  ),
                ),
              ),
              // Expanded: full title block above the tabs.
              Positioned(
                left: 20,
                right: 20,
                bottom: _tabBarHeight + 8,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: Curves.easeIn.transform(t),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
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
                          subtitle,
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
            ],
          );
        },
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(_tabBarHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
          child: Container(
            height: 48,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppDimensions.radiusRound),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            child: TabBar(
              controller: _tabController,
              indicator: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppDimensions.radiusRound),
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              overlayColor: const WidgetStatePropertyAll(Colors.transparent),
              splashFactory: NoSplash.splashFactory,
              labelPadding: EdgeInsets.zero,
              labelColor: palette.deep,
              unselectedLabelColor: Colors.white.withValues(alpha: 0.82),
              labelStyle: GoogleFonts.inter(fontSize: 13.5, fontWeight: FontWeight.w700),
              unselectedLabelStyle: GoogleFonts.inter(fontSize: 13.5, fontWeight: FontWeight.w600),
              tabs: const [
                Tab(height: 40, text: 'Active'),
                Tab(height: 40, text: 'History'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─── TABS ─────────────────────────────────────────────────────────────────

  Widget _buildActiveTab(AsyncSnapshot<String> roleSnapshot) {
    return Column(
      children: [
        FadeSlideIn(child: _buildFilterChips()),
        Expanded(child: _buildRequestsList(showActive: true, roleSnapshot: roleSnapshot)),
      ],
    );
  }

  Widget _buildHistoryTab(AsyncSnapshot<String> roleSnapshot) {
    return _buildRequestsList(showActive: false, roleSnapshot: roleSnapshot);
  }

  // ─── FILTER CHIPS ─────────────────────────────────────────────────────────

  Widget _buildFilterChips() {
    return SizedBox(
      height: 62,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
        itemCount: filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filter = filters[index];
          return Center(
            child: AppFilterChip(
              label: filter,
              selected: filter == _selectedFilter,
              color: _palette.mid,
              onTap: () => setState(() => _selectedFilter = filter),
            ),
          );
        },
      ),
    );
  }

  // ─── REQUESTS LIST (logic unchanged) ─────────────────────────────────────

  Widget _buildRequestsList({required bool showActive, required AsyncSnapshot<String> roleSnapshot}) {
    if (roleSnapshot.connectionState == ConnectionState.waiting) {
      return _buildLoading(showActive: showActive);
    }

    final user = _auth.currentUser;
    if (user == null) {
      return _buildEmptyState(showActive: showActive, isDonor: false, emptyBecauseAuth: true);
    }

    final role = roleSnapshot.data ?? 'recipient';
    final isDonor = role.toLowerCase() == 'donor';
    final stream = isDonor ? _firestoreService.getDonorIncomingRequests(user.uid) : _firestoreService.getUserRequests(user.uid);

    return StreamBuilder<QuerySnapshot>(
      stream: stream,
      builder: (context, snapshot) {
        Widget child;

        if (snapshot.hasError) {
          debugPrint('Requests stream error: ${snapshot.error}');
          child = KeyedSubtree(
            key: const ValueKey('error'),
            child: _scrollCentered(
              AppEmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'Could not load requests',
                message: 'Please check your internet connection and try again',
                actionLabel: 'Retry',
                actionIcon: Icons.refresh_rounded,
                color: _palette.mid,
                onAction: () => setState(() {
                  _userRoleFuture = _resolveUserRole();
                }),
              ),
            ),
          );
        } else if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          child = KeyedSubtree(
            key: const ValueKey('loading'),
            child: _buildLoading(showActive: showActive),
          );
        } else {
          final requests = snapshot.data?.docs.map(_mapRequestDoc).toList() ?? <DonationRequest>[];

          // Sort locally to avoid needing a composite index in Firestore
          requests.sort((a, b) => b.requestDate.compareTo(a.requestDate));

          final filteredRequests = requests.where((r) {
            final status = _normalizeStatus(r.status);
            final isActive = status == 'pending' || status == 'approved';
            if (showActive && !isActive) return false;
            if (!showActive && isActive) return false;
            if (_selectedFilter != 'All' && status != _selectedFilter.toLowerCase()) {
              return false;
            }
            return true;
          }).toList();

          if (filteredRequests.isEmpty) {
            child = KeyedSubtree(
              key: const ValueKey('empty'),
              child: _buildEmptyState(showActive: showActive, isDonor: isDonor),
            );
          } else {
            final bottomInset = MediaQuery.of(context).padding.bottom;
            child = ListView.separated(
              key: const ValueKey('list'),
              padding: EdgeInsets.fromLTRB(20, showActive ? 2 : 18, 20, 32 + bottomInset),
              itemCount: filteredRequests.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final request = filteredRequests[index];
                final entranceKey = '${showActive ? 'a' : 'h'}-${request.id}';
                final instant = index >= 8 || !_entered.add(entranceKey);
                return FadeSlideIn(
                  key: ValueKey(entranceKey),
                  index: index,
                  delay: instant ? Duration.zero : null,
                  duration: instant ? Duration.zero : const Duration(milliseconds: 420),
                  child: _buildRequestCard(request),
                );
              },
            );
          }
        }

        return AnimatedSwitcher(
          duration: AppDurations.medium,
          switchInCurve: AppMotion.enter,
          switchOutCurve: AppMotion.exit,
          child: child,
        );
      },
    );
  }

  Widget _buildLoading({required bool showActive}) {
    return Align(
      alignment: Alignment.topCenter,
      child: SkeletonList(
        count: 4,
        padding: EdgeInsets.fromLTRB(20, showActive ? 2 : 18, 20, 24),
      ),
    );
  }

  /// Centres a state view but lets it scroll if the viewport is too short.
  Widget _scrollCentered(Widget child) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: child,
        ),
      ),
    );
  }

  Widget _buildEmptyState({required bool showActive, required bool isDonor, bool emptyBecauseAuth = false}) {
    final title = emptyBecauseAuth ? 'Login required' : (showActive ? 'No active requests' : 'No history yet');
    final subtitle = emptyBecauseAuth ? 'Please sign in to view requests' : (isDonor ? (showActive ? 'Incoming recipient requests will appear here' : 'Completed or declined requests will appear here') : (showActive ? 'Browse donations and submit requests' : 'Your completed requests will appear here'));

    return _scrollCentered(
      AppEmptyState(
        icon: emptyBecauseAuth ? Icons.lock_outline_rounded : (showActive ? Icons.inbox_rounded : Icons.history_rounded),
        title: title,
        message: subtitle,
        color: _palette.mid,
      ),
    );
  }

  // ─── SHARED PIECES ────────────────────────────────────────────────────────

  /// Pill with the model's wording and the app-wide lifecycle colours.
  Widget _statusPill(String normalizedStatus, {bool dense = false}) {
    final base = StatusPill.forStatus(normalizedStatus);
    return StatusPill(
      label: DonationRequest.getStatusText(normalizedStatus),
      color: base.color,
      icon: base.icon,
      dense: dense,
    );
  }

  /// Steps reached on requested → approved → completed, or null when the
  /// status sits outside that path (rejected, cancelled).
  int? _lifecycleStep(String normalizedStatus) {
    switch (normalizedStatus) {
      case 'pending':
        return 1;
      case 'approved':
        return 2;
      case 'completed':
        return 3;
      default:
        return null;
    }
  }

  /// Category badge + title + status pill. Shared by cards and the detail sheet.
  Widget _buildRequestHeader(
    DonationRequest request,
    String normalizedStatus, {
    required String caption,
    Widget? trailing,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconBadge(
          icon: _getCategoryIcon(request.donationCategory),
          color: _palette.mid,
          size: 46,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                request.donationTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.outfit(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                  height: 1.25,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Flexible(child: _statusPill(normalizedStatus, dense: true)),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.mediumGray,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing],
      ],
    );
  }

  Widget _metaRow({required Widget leading, required String text}) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          SizedBox(width: 22, height: 22, child: Center(child: leading)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: AppColors.slate,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metaIcon(IconData icon) => Icon(icon, size: 17, color: AppColors.mediumGray);

  /// Secondary action: tinted fill, or an outline when [outlined].
  Widget _softButton({
    required String label,
    required Color color,
    required VoidCallback onTap,
    IconData? icon,
    bool outlined = false,
    double height = 46,
  }) {
    return Pressable(
      onTap: onTap,
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: outlined ? Colors.transparent : color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(AppDimensions.radiusM),
          border: outlined ? Border.all(color: color.withValues(alpha: 0.45), width: 1.2) : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 7),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tintedNote({
    required IconData icon,
    required String text,
    Color fill = AppColors.mist,
    Color iconColor = AppColors.mediumGray,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppDimensions.radiusS + 2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 15, color: iconColor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 12.5,
                height: 1.4,
                color: AppColors.slate,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── REQUEST CARD ─────────────────────────────────────────────────────────

  Widget _buildRequestCard(DonationRequest request) {
    final palette = _palette;
    final normalizedStatus = _normalizeStatus(request.status);
    final isCurrentUserDonor = _auth.currentUser?.uid == request.donorId;
    final daysSince = DateTime.now().difference(request.requestDate).inDays;
    final step = _lifecycleStep(normalizedStatus);
    final isActive = normalizedStatus == 'pending' || normalizedStatus == 'approved';
    final hasPickup = normalizedStatus == 'approved' && request.scheduledPickupDate != null;
    final counterpartName = isCurrentUserDonor ? request.recipientName : request.donorName;

    // ── Contextual actions (conditions unchanged) ──
    Widget? actions;
    if (normalizedStatus == 'pending' && !isCurrentUserDonor) {
      actions = Row(
        children: [
          Expanded(
            child: _softButton(
              label: 'Edit request',
              icon: Icons.edit_rounded,
              color: palette.mid,
              onTap: () => _editRequest(request),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _softButton(
              label: 'Cancel',
              color: AppColors.error,
              outlined: true,
              onTap: () => _cancelRequest(request),
            ),
          ),
        ],
      );
    } else if (normalizedStatus == 'pending' && isCurrentUserDonor) {
      actions = Row(
        children: [
          Expanded(
            child: _softButton(
              label: 'Reject',
              color: AppColors.error,
              outlined: true,
              onTap: () => _rejectRequest(request),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GradientButton(
              label: 'Approve',
              icon: Icons.check_rounded,
              height: 46,
              gradient: _ctaGradient,
              glowColor: palette.mid,
              onPressed: () => _approveRequest(request),
            ),
          ),
        ],
      );
    } else if (hasPickup) {
      actions = _softButton(
        label: 'View pickup details',
        icon: Icons.event_available_rounded,
        color: palette.mid,
        onTap: () => _showPickupDetails(request),
      );
    }

    return AppCard(
      onTap: () => _showRequestDetails(request),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Top: item + status + menu ──
          _buildRequestHeader(
            request,
            normalizedStatus,
            caption: daysSince == 0 ? 'Today' : '${daysSince}d ago',
            trailing: Tooltip(
              message: 'More options',
              child: Pressable(
                onTap: () => _showOptionsMenu(request),
                pressedScale: 0.9,
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: const BoxDecoration(
                        color: AppColors.mist,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.more_horiz_rounded, size: 20, color: AppColors.slate),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // ── Lifecycle ──
          if (isActive && step != null) ...[
            const SizedBox(height: 14),
            _LifecycleBar(reached: step, color: palette.mid),
          ],

          // ── Meta ──
          const SizedBox(height: 6),
          _metaRow(
            leading: AppAvatar(name: counterpartName, size: 22, color: palette.mid),
            text: isCurrentUserDonor ? 'Requested by $counterpartName' : 'Donor · $counterpartName',
          ),
          _metaRow(
            leading: _metaIcon(Icons.calendar_today_rounded),
            text: 'Requested ${_formatDate(request.requestDate)}',
          ),
          if (hasPickup)
            _metaRow(
              leading: _metaIcon(Icons.event_available_rounded),
              text: 'Pickup scheduled · ${_formatDate(request.scheduledPickupDate!)}',
            ),

          // ── Message snippet ──
          if (request.message.isNotEmpty) ...[
            const SizedBox(height: 12),
            _tintedNote(icon: Icons.format_quote_rounded, text: request.message),
          ],

          // ── Rejected: donor response ──
          if (normalizedStatus == 'rejected' && request.donorResponse != null) ...[
            const SizedBox(height: 10),
            _tintedNote(
              icon: Icons.info_outline_rounded,
              text: request.donorResponse!,
              fill: AppColors.errorPale,
              iconColor: AppColors.error,
            ),
          ],

          // ── Actions ──
          if (actions != null) ...[
            const SizedBox(height: 14),
            const Divider(height: 1, thickness: 1, color: AppColors.divider),
            const SizedBox(height: 14),
            actions,
          ],
        ],
      ),
    );
  }

  // ─── REQUEST DETAILS SHEET (logic unchanged) ──────────────────────────────

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text.toUpperCase(),
        style: GoogleFonts.inter(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
          color: AppColors.mediumGray,
        ),
      ),
    );
  }

  Widget _stickyActions(Widget child) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: child,
        ),
      ),
    );
  }

  void _showRequestDetails(DonationRequest request) {
    final palette = _palette;
    final normalizedStatus = _normalizeStatus(request.status);
    final step = _lifecycleStep(normalizedStatus);
    final isCurrentUserDonor = _auth.currentUser?.uid == request.donorId;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      clipBehavior: Clip.antiAlias,
      builder: (sheetContext) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        minChildSize: 0.5,
        expand: false,
        builder: (context, scrollController) => Column(
          children: [
            const SheetHandle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
              child: _buildRequestHeader(
                request,
                normalizedStatus,
                caption: 'Request · ${request.id}',
              ),
            ),
            const Divider(height: 1, thickness: 1, color: AppColors.divider),
            // Scrollable body
            Expanded(
              child: SingleChildScrollView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (step != null) ...[
                      _sectionLabel('Progress'),
                      const SizedBox(height: 8),
                      _LifecycleBar(reached: step, color: palette.mid, showLabels: true),
                      const SizedBox(height: 24),
                    ],

                    _sectionLabel('Donation details'),
                    InfoRow(
                      icon: _getCategoryIcon(request.donationCategory),
                      label: 'Item',
                      value: request.donationTitle,
                      color: palette.mid,
                    ),
                    InfoRow(
                      icon: Icons.category_rounded,
                      label: 'Category',
                      value: request.donationCategory,
                      color: palette.mid,
                    ),
                    InfoRow(
                      icon: Icons.volunteer_activism_rounded,
                      label: 'Donor',
                      value: request.donorName,
                      color: palette.mid,
                    ),
                    InfoRow(
                      icon: Icons.person_rounded,
                      label: 'Requested by',
                      value: request.recipientName,
                      color: palette.mid,
                    ),

                    const SizedBox(height: 24),
                    _sectionLabel('Request details'),
                    InfoRow(
                      icon: Icons.calendar_today_rounded,
                      label: 'Submitted',
                      value: _formatDate(request.requestDate),
                      color: palette.mid,
                    ),
                    if (request.responseDate != null)
                      InfoRow(
                        icon: Icons.mark_email_read_rounded,
                        label: 'Response',
                        value: _formatDate(request.responseDate!),
                        color: palette.mid,
                      ),

                    // Message
                    if (request.message.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.mist,
                          borderRadius: BorderRadius.circular(AppDimensions.radiusM),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isCurrentUserDonor ? 'Their message' : 'Your message',
                              style: GoogleFonts.inter(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.mediumGray,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              request.message,
                              style: GoogleFonts.inter(
                                fontSize: 13.5,
                                height: 1.5,
                                color: AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // Donor response
                    if (request.donorResponse != null && request.donorResponse!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      InfoRow(
                        icon: Icons.reply_rounded,
                        label: 'Donor response',
                        value: request.donorResponse!,
                        color: palette.mid,
                      ),
                    ],

                    // Pickup
                    if (request.pickupAddress != null || request.scheduledPickupDate != null) ...[
                      const SizedBox(height: 24),
                      _sectionLabel('Pickup'),
                      if (request.scheduledPickupDate != null)
                        InfoRow(
                          icon: Icons.event_available_rounded,
                          label: 'Scheduled',
                          value: _formatDate(request.scheduledPickupDate!),
                          color: palette.mid,
                        ),
                      if (request.pickupAddress != null)
                        InfoRow(
                          icon: Icons.location_on_rounded,
                          label: 'Pickup location',
                          value: request.pickupAddress!,
                          color: palette.mid,
                        ),
                    ],
                  ],
                ),
              ),
            ),

            // Sticky CTA
            if (normalizedStatus == 'approved')
              _stickyActions(
                GradientButton(
                  label: 'Contact donor',
                  icon: Icons.message_rounded,
                  gradient: _ctaGradient,
                  glowColor: palette.mid,
                  onPressed: () => Navigator.pop(sheetContext),
                ),
              ),
            if (normalizedStatus == 'pending')
              _stickyActions(
                Row(
                  children: [
                    Expanded(
                      child: _softButton(
                        label: 'Cancel',
                        color: AppColors.error,
                        outlined: true,
                        height: 54,
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _cancelRequest(request);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GradientButton(
                        label: 'Edit request',
                        gradient: _ctaGradient,
                        glowColor: palette.mid,
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _editRequest(request);
                        },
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

  // ─── PICKUP DETAILS SHEET (logic unchanged) ───────────────────────────────

  void _showPickupDetails(DonationRequest request) {
    final palette = _palette;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      clipBehavior: Clip.antiAlias,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SheetHandle(),
              const SizedBox(height: 6),
              Text('Pickup details', style: AppTextStyles.heading3),
              const SizedBox(height: 2),
              Text(
                request.donationTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodyMedium,
              ),
              const SizedBox(height: 12),
              InfoRow(
                icon: Icons.event_rounded,
                label: 'Date',
                value: _formatDate(request.scheduledPickupDate!),
                color: palette.mid,
              ),
              InfoRow(
                icon: Icons.location_on_rounded,
                label: 'Address',
                value: request.pickupAddress ?? 'Not specified',
                color: palette.mid,
              ),
              InfoRow(
                icon: Icons.person_rounded,
                label: 'Donor',
                value: request.donorName,
                color: palette.mid,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _softButton(
                      label: 'Close',
                      color: AppColors.slate,
                      height: 54,
                      onTap: () => Navigator.pop(sheetContext),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: GradientButton(
                      label: 'Directions',
                      icon: Icons.directions_rounded,
                      gradient: _ctaGradient,
                      glowColor: palette.mid,
                      onPressed: () => Navigator.pop(sheetContext),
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

  // ─── OPTIONS MENU (logic unchanged) ───────────────────────────────────────

  void _showOptionsMenu(DonationRequest request) {
    showModalBottomSheet(
      context: context,
      clipBehavior: Clip.antiAlias,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SheetHandle(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Request options', style: AppTextStyles.heading4),
                  const SizedBox(height: 2),
                  Text(
                    request.donationTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodySmall,
                  ),
                ],
              ),
            ),
            if (request.status == 'pending') ...[
              _buildOptionTile(
                icon: Icons.edit_rounded,
                label: 'Edit request',
                onTap: () {
                  Navigator.pop(sheetContext);
                  _editRequest(request);
                },
              ),
              _buildOptionTile(
                icon: Icons.cancel_rounded,
                label: 'Cancel request',
                destructive: true,
                onTap: () {
                  Navigator.pop(sheetContext);
                  _cancelRequest(request);
                },
              ),
            ],
            if (request.status == 'approved')
              _buildOptionTile(
                icon: Icons.message_rounded,
                label: 'Contact donor',
                onTap: () => Navigator.pop(sheetContext),
              ),
            _buildOptionTile(
              icon: Icons.share_rounded,
              label: 'Share',
              onTap: () => Navigator.pop(sheetContext),
            ),
            if (request.status == 'completed' || request.status == 'rejected')
              _buildOptionTile(
                icon: Icons.delete_rounded,
                label: 'Delete',
                destructive: true,
                onTap: () {
                  Navigator.pop(sheetContext);
                  _deleteRequest(request);
                },
              ),
            const SizedBox(height: 10),
          ],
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
    final color = destructive ? AppColors.error : _palette.mid;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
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

  // ─── DIALOGS (logic unchanged) ────────────────────────────────────────────

  void _editRequest(DonationRequest request) {
    AppSnack.info(context, 'Edit request feature coming soon');
  }

  void _showConfirmDialog({
    required IconData icon,
    required String title,
    required String message,
    required String dismissLabel,
    required String confirmLabel,
    required VoidCallback onConfirm,
  }) {
    showDialog(
      context: context,
      builder: (dialogContext) => Dialog(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: IconBadge(icon: icon, color: AppColors.error, size: 52)),
              const SizedBox(height: 16),
              Text(title, textAlign: TextAlign.center, style: AppTextStyles.heading3),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center, style: AppTextStyles.bodyMedium),
              const SizedBox(height: 22),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.error),
                onPressed: () {
                  Navigator.pop(dialogContext);
                  onConfirm();
                },
                child: Text(confirmLabel),
              ),
              const SizedBox(height: 4),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.slate,
                  minimumSize: const Size(0, 46),
                ),
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(dismissLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _cancelRequest(DonationRequest request) {
    _showConfirmDialog(
      icon: Icons.cancel_rounded,
      title: 'Cancel this request?',
      message: 'The request will be withdrawn and moved to your history.',
      dismissLabel: 'Keep request',
      confirmLabel: 'Yes, cancel request',
      onConfirm: () => _updateRequestStatus(request.id, 'cancelled', successMessage: 'Request cancelled'),
    );
  }

  void _deleteRequest(DonationRequest request) {
    _showConfirmDialog(
      icon: Icons.delete_rounded,
      title: 'Delete this request?',
      message: 'This action cannot be undone.',
      dismissLabel: 'Cancel',
      confirmLabel: 'Delete request',
      onConfirm: () {
        if (!mounted) return;
        AppSnack.success(context, 'Request deleted');
      },
    );
  }

  // ─── HELPERS (all unchanged) ──────────────────────────────────────────────

  Future<String> _resolveUserRole() async {
    final user = _auth.currentUser;
    if (user == null) return 'recipient';

    try {
      final doc = await _firestoreService.getUserProfile(user.uid);
      final data = doc.data() as Map<String, dynamic>?;
      return (data?['role'] as String? ?? 'recipient').toLowerCase();
    } catch (_) {
      return 'recipient';
    }
  }

  DonationRequest _mapRequestDoc(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? <String, dynamic>{};
    final status = _normalizeStatus((data['status'] as String? ?? 'pending'));

    return DonationRequest(
      id: doc.id,
      donationId: data['donationId'] as String? ?? '',
      donationTitle: data['donationTitle'] as String? ?? 'Donation Item',
      donationCategory: data['donationCategory'] as String? ?? 'Other',
      recipientId: data['recipientId'] as String? ?? '',
      recipientName: data['recipientName'] as String? ?? 'Recipient',
      donorId: data['donorId'] as String? ?? '',
      donorName: data['donorName'] as String? ?? 'Donor',
      status: status,
      message: data['message'] as String? ?? '',
      requestDate: _toDateTime(data['createdAt']) ?? DateTime.now(),
      responseDate: _toDateTime(data['responseDate'] ?? data['updatedAt']),
      pickupAddress: data['pickupAddress'] as String?,
      scheduledPickupDate: _toDateTime(data['scheduledPickupDate']),
      donorResponse: data['donorResponse'] as String?,
    );
  }

  DateTime? _toDateTime(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String && value.isNotEmpty) {
      return DateTime.tryParse(value);
    }
    return null;
  }

  String _normalizeStatus(String status) {
    final lower = status.toLowerCase();
    if (lower == 'accepted') return 'approved';
    return lower;
  }

  Future<void> _updateRequestStatus(String requestId, String status, {required String successMessage}) async {
    try {
      await _firestoreService.updateRequestStatus(requestId, status);
      if (!mounted) return;
      AppSnack.success(context, successMessage);
    } catch (e) {
      if (!mounted) return;
      AppSnack.error(context, 'Failed to update request: $e');
    }
  }

  void _approveRequest(DonationRequest request) {
    _updateRequestStatus(request.id, 'approved', successMessage: 'Request approved');
  }

  void _rejectRequest(DonationRequest request) {
    _updateRequestStatus(request.id, 'rejected', successMessage: 'Request rejected');
  }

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
      case 'medicine':
        return Icons.medication_rounded;
      case 'toys':
        return Icons.toys_rounded;
      case 'organic waste':
        return Icons.eco_rounded;
      case 'manure':
        return Icons.recycling_rounded;
      case 'seeds':
        return Icons.grass_rounded;
      default:
        return Icons.inventory_2_rounded;
    }
  }

  String _formatDate(DateTime date) {
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }
}

// ─── LIFECYCLE INDICATOR ──────────────────────────────────────────────────

/// Slim three-step track for requested → approved → completed. The fill
/// animates from empty each time it appears.
class _LifecycleBar extends StatelessWidget {
  static const List<String> _steps = ['Requested', 'Approved', 'Completed'];

  /// How many steps have been reached (1–3).
  final int reached;
  final Color color;
  final bool showLabels;

  const _LifecycleBar({
    required this.reached,
    required this.color,
    this.showLabels = false,
  });

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    return Semantics(
      label: 'Step $reached of ${_steps.length}: ${_steps[reached - 1]}',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: reached.toDouble()),
            duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 450),
            curve: AppMotion.emphasized,
            builder: (context, value, _) => Row(
              children: [
                for (var i = 0; i < _steps.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(
                    child: Container(
                      height: 4,
                      alignment: Alignment.centerLeft,
                      decoration: BoxDecoration(
                        color: AppColors.mist,
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: FractionallySizedBox(
                        widthFactor: (value - i).clamp(0.0, 1.0),
                        child: Container(
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (showLabels) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 0; i < _steps.length; i++)
                  Expanded(
                    child: Text(
                      _steps[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: i == 0 ? TextAlign.start : (i == _steps.length - 1 ? TextAlign.end : TextAlign.center),
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: i < reached ? FontWeight.w700 : FontWeight.w500,
                        color: i < reached ? AppColors.ink : AppColors.faint,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
