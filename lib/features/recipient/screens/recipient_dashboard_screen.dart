import 'dart:async';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:harvest/core/constants/app_constants.dart';
import 'package:harvest/core/services/chat_service.dart';
import 'package:harvest/core/services/dispatch_engine.dart';
import 'package:harvest/core/services/dispatch_service.dart';
import 'package:harvest/core/services/firestore_service.dart';
import 'package:harvest/core/services/map_service.dart';
import 'package:harvest/core/services/rescue_cascade.dart';
import 'package:harvest/core/widgets/app_ui.dart';
import 'package:harvest/core/widgets/food_safety_widgets.dart';
import 'package:harvest/core/widgets/rescue_widgets.dart';
import 'package:harvest/features/chat/screens/chat_list_screen.dart';
import 'package:harvest/features/chat/screens/chat_screen.dart';

/// Recipient-side screens wear the ocean palette.
const RolePalette _role = RolePalette.recipient;

const LinearGradient _requestGradient = LinearGradient(
  colors: [AppColors.wave, AppColors.deepOcean],
);

/// Height of the image at the top of a donation card.
const double _cardImageHeight = 108;

class RecipientDashboardScreen extends StatefulWidget {
  const RecipientDashboardScreen({super.key});

  @override
  State<RecipientDashboardScreen> createState() => _RecipientDashboardScreenState();
}

class _RecipientDashboardScreenState extends State<RecipientDashboardScreen> {
  int _selectedIndex = 0;
  String _selectedCategory = 'All';
  final FirestoreService _firestoreService = FirestoreService();
  final MapService _mapService = MapService();
  final ChatService _chatService = ChatService();

  // ── Geo-radius state ───────────────────────────────────────────────────
  double? _userLat;
  double? _userLng;
  bool _isLocating = false;

  /// Active radius in km. null = 'Any Distance' (no filter).
  double? _selectedRadius;
  static const List<double> _radiusOptions = [1, 5, 10, 25];

  List<String> _categories = [
    'All',
    'Food',
    'Clothes',
    'Electronics',
    'Furniture',
    'Books',
    'Toys',
    'Medicine',
    'Other'
  ];

  bool _isFarmer = false;

  IconData _getCategoryIcon(String category) {
    switch (category.toLowerCase()) {
      case 'all':
        return Icons.apps_rounded;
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
      case 'toys':
        return Icons.toys_rounded;
      case 'medicine':
        return Icons.medical_services_rounded;
      case 'animal feed':
        return Icons.pets_rounded;
      case 'compost':
      case 'organic waste':
        return Icons.compost_rounded;
      case 'raw produce':
        return Icons.eco_rounded;
      case 'cooked meals':
        return Icons.rice_bowl_rounded;
      case 'manure':
        return Icons.agriculture_rounded;
      case 'seeds':
        return Icons.grass_rounded;
      default:
        return Icons.inventory_2_rounded;
    }
  }

  final DispatchService _dispatchService = DispatchService();

  /// Offers and rescue tiers change with the clock, not with the database,
  /// so the list is re-evaluated on a slow tick.
  Timer? _clockTick;

  /// Offers this NGO has answered or let run out, hidden straight away
  /// while the stream catches up.
  final Set<String> _dismissedOffers = {};

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  @override
  void initState() {
    super.initState();
    _checkUserRole();
    _autoFetchLocation();
    _clockTick = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clockTick?.cancel();
    super.dispose();
  }

  /// Silently try to get location on startup. No error dialogs — just
  /// enables radius filtering if permission is already granted.
  Future<void> _autoFetchLocation() async {
    try {
      final pos = await _mapService.getCurrentLocation();
      if (pos != null && mounted) {
        setState(() {
          _userLat = pos.latitude;
          _userLng = pos.longitude;
        });
        _shareLocationForDispatch();
      }
    } catch (_) {}
  }

  /// An NGO is only offered food when the matcher knows where it is, so its
  /// position is stored on its profile whenever it is known.
  void _shareLocationForDispatch() {
    final uid = _uid;
    if (uid == null || _isFarmer || _userLat == null || _userLng == null) return;
    _dispatchService.saveRecipientLocation(uid, _userLat!, _userLng!);
  }

  // ─── RESCUE OFFERS ────────────────────────────────────────────────────────

  Future<void> _acceptOffer(String donationId, Map<String, dynamic> donation) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    String name = user.displayName ?? '';
    if (name.isEmpty) {
      try {
        final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
        name = (doc.data()?['name'] as String?) ?? '';
      } catch (_) {}
    }
    if (name.isEmpty) name = user.email?.split('@').first ?? 'Recipient';

    final outcome = await _dispatchService.acceptOffer(
      donationId: donationId,
      recipientId: user.uid,
      recipientName: name,
      recipientEmail: user.email,
    );
    if (!mounted) return;

    switch (outcome) {
      case OfferOutcome.accepted:
        setState(() => _dismissedOffers.add(donationId));
        AppSnack.show(
          context,
          'Pickup accepted. The donor has been told you are coming.',
          type: AppSnackType.success,
          actionLabel: 'View',
          onAction: () => Navigator.pushNamed(context, '/requests'),
        );
        break;
      case OfferOutcome.noLongerYours:
        setState(() => _dismissedOffers.add(donationId));
        AppSnack.info(context, 'That offer has already moved on.');
        break;
      case OfferOutcome.denied:
        AppSnack.error(context, 'Could not accept: the database rules blocked the update.');
        break;
      default:
        AppSnack.error(context, 'Could not accept the offer. Check your connection and try again.');
    }
  }

  Future<void> _passOffer(String donationId) async {
    final uid = _uid;
    if (uid == null) return;
    final outcome = await _dispatchService.passOffer(donationId: donationId, recipientId: uid);
    if (!mounted) return;
    if (outcome == OfferOutcome.passed || outcome == OfferOutcome.noLongerYours) {
      setState(() => _dismissedOffers.add(donationId));
      AppSnack.info(context, 'Passed to the next NGO.');
    } else {
      AppSnack.error(context, 'Could not pass the offer. It will move on when the timer ends.');
    }
  }

  void _offerExpired(String donationId, DispatchState state) {
    final uid = _uid;
    if (uid != null) {
      _dispatchService.recordTimedOut(
        donationId: donationId,
        recipientId: uid,
        candidate: state.current,
      );
    }
    if (mounted) setState(() => _dismissedOffers.add(donationId));
  }

  Widget _buildOffersSection(List<QueryDocumentSnapshot> offers) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: offers.length == 1 ? 'Rescue offer' : 'Rescue offers',
            subtitle: 'Yours first. Answer before the timer runs out.',
          ),
          const SizedBox(height: 12),
          for (final doc in offers) ...[
            Builder(builder: (context) {
              final data = doc.data() as Map<String, dynamic>;
              final state = DispatchEngine.stateOf(data);
              return FadeSlideIn(
                key: ValueKey('offer-${doc.id}-${state.index}'),
                child: RescueOfferCard(
                  donation: data,
                  state: state,
                  onAccept: () => _acceptOffer(doc.id, data),
                  onPass: () => _passOffer(doc.id),
                  onExpired: () => _offerExpired(doc.id, state),
                  onDetails: () => _showDonationDetails(data, doc.id),
                ),
              );
            }),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  /// Explicitly fetch location (called from the location control in the header).
  Future<void> _fetchUserLocation() async {
    setState(() => _isLocating = true);
    try {
      final granted = await _mapService.requestLocationPermission();
      if (!granted) {
        if (mounted) {
          AppSnack.error(context, 'Location permission required for radius filtering');
        }
        return;
      }
      final pos = await _mapService.getCurrentLocation();
      if (pos != null && mounted) {
        setState(() {
          _userLat = pos.latitude;
          _userLng = pos.longitude;
        });
        _shareLocationForDispatch();
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  Future<void> _checkUserRole() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (doc.exists && mounted) {
        final data = doc.data() as Map<String, dynamic>;
        if (data['role'] == 'farmer') {
          setState(() {
            _isFarmer = true;
            _categories = [
              'All',
              // Food that has moved down the rescue cascade
              'Animal Feed',
              'Compost',
              'Organic Waste',
              'Manure',
              'Seeds',
              'Other'
            ];
          });
        }
      }
    }
  }

  // ─── BUILD ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      extendBody: true,
      body: Column(
        children: [
          _buildHeader(),
          FadeSlideIn(index: 1, child: _buildCategoryChips()),
          FadeSlideIn(index: 2, child: _buildRadiusFilterBar()),
          Expanded(
            child: _selectedIndex == 0
                ? _buildBrowseTab()
                : Center(
                    child: Text(
                      'Requests tab',
                      style: GoogleFonts.inter(fontSize: 15, color: AppColors.slate),
                    ),
                  ),
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  // ─── HEADER ───────────────────────────────────────────────────────────────

  Widget _buildHeader() {
    final user = FirebaseAuth.instance.currentUser;
    final rawName = user?.displayName?.trim();
    final emailPrefix = user?.email?.split('@').first ?? '';
    final firstName = (rawName != null && rawName.isNotEmpty)
        ? rawName.split(' ').first
        : emailPrefix.isNotEmpty
            ? emailPrefix
            : 'there';

    return AppHeroHeader(
      gradient: _role.hero,
      eyebrow: 'Hello, $firstName',
      title: 'Browse Donations',
      subtitle: 'Find what your community needs',
      actions: [
        HeaderIconButton(
          icon: Icons.chat_bubble_outline_rounded,
          tooltip: 'Messages',
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ChatListScreen()),
            );
          },
        ),
        Tooltip(
          message: 'Profile',
          child: Pressable(
            pressedScale: 0.9,
            onTap: () => Navigator.pushNamed(context, '/profile'),
            child: AppAvatar(name: firstName, size: 40, color: AppColors.sky, ring: true),
          ),
        ),
      ],
      bottom: _buildLocationControl(),
    );
  }

  /// Shows whether distances are available and lets the user (re)fetch
  /// their position.
  Widget _buildLocationControl() {
    final hasLocation = _userLat != null;
    final String message = _isLocating
        ? 'Finding your location…'
        : hasLocation
            ? 'Using your current location'
            : 'Turn on location to filter by distance';

    return Pressable(
      onTap: _isLocating ? null : _fetchUserLocation,
      child: Container(
        constraints: const BoxConstraints(minHeight: 46),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppDimensions.radiusM),
          border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: _isLocating
                  ? const Padding(
                      padding: EdgeInsets.all(2),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : Icon(
                      hasLocation
                          ? Icons.my_location_rounded
                          : Icons.location_searching_rounded,
                      size: 19,
                      color: hasLocation ? _role.bright : Colors.white,
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AnimatedSwitcher(
                duration: AppDurations.fast,
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [...previous, if (current != null) current],
                ),
                child: Text(
                  message,
                  key: ValueKey(message),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            if (!_isLocating) ...[
              const SizedBox(width: 8),
              Icon(
                hasLocation ? Icons.refresh_rounded : Icons.chevron_right_rounded,
                size: 19,
                color: Colors.white.withValues(alpha: 0.75),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ─── CATEGORY CHIPS ───────────────────────────────────────────────────────

  Widget _buildCategoryChips() {
    return SizedBox(
      height: 64,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
        itemCount: _categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final cat = _categories[index];
          return Center(
            child: AppFilterChip(
              label: cat,
              icon: _getCategoryIcon(cat),
              color: _role.mid,
              selected: _selectedCategory == cat,
              onTap: () => setState(() => _selectedCategory = cat),
            ),
          );
        },
      ),
    );
  }

  // ─── RADIUS FILTER BAR ────────────────────────────────────────────────────

  Widget _buildRadiusFilterBar() {
    final hasLocation = _userLat != null;
    return SizedBox(
      height: 50,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
        children: [
          Center(
            child: Text(
              'WITHIN',
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
                color: AppColors.mediumGray,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Center(
            child: AppFilterChip(
              label: 'Any',
              color: _role.mid,
              selected: _selectedRadius == null,
              onTap: () => setState(() => _selectedRadius = null),
            ),
          ),
          // Radius chips stay inert until a location is known, as before.
          for (final r in _radiusOptions) ...[
            const SizedBox(width: 8),
            Center(
              child: IgnorePointer(
                ignoring: !hasLocation,
                child: AnimatedOpacity(
                  duration: AppDurations.fast,
                  opacity: hasLocation ? 1 : 0.45,
                  child: AppFilterChip(
                    label: '${r.toInt()} km',
                    color: _role.mid,
                    selected: _selectedRadius == r,
                    onTap: () => setState(() => _selectedRadius = r),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ─── BROWSE TAB ───────────────────────────────────────────────────────────

  Widget _buildBrowseTab() {
    return _buildDonationsStream();
  }

  SliverGridDelegate _gridDelegate(BuildContext context) {
    // Text rows grow with the system font size; the image does not.
    final textBlock = MediaQuery.textScalerOf(context).scale(112);
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: 2,
      mainAxisExtent: _cardImageHeight + 46 + textBlock,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
    );
  }

  // ─── DONATIONS STREAM (UNCHANGED LOGIC) ──────────────────────────────────

  Widget _buildDonationsStream() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('donations').orderBy('createdAt', descending: true).limit(100).snapshots(),
      builder: (context, snapshot) {
        return AnimatedSwitcher(
          duration: AppDurations.medium,
          switchInCurve: AppMotion.enter,
          switchOutCurve: AppMotion.exit,
          child: _buildStreamState(context, snapshot),
        );
      },
    );
  }

  Widget _buildStreamState(BuildContext context, AsyncSnapshot<QuerySnapshot> snapshot) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return _buildLoadingGrid(context);
    }

    if (snapshot.hasError) {
      return _buildErrorState(snapshot.error.toString());
    }

    if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
      return _buildEmptyState();
    }

    // Local filtering (category + role + rescue tier + dispatch + radius)
    final allDocs = snapshot.data!.docs;
    final now = DateTime.now();
    final uid = _uid;

    // Timed offers currently held by this NGO sit above the board.
    final offers = _isFarmer
        ? <QueryDocumentSnapshot>[]
        : allDocs.where((doc) {
            if (_dismissedOffers.contains(doc.id)) return false;
            final data = doc.data() as Map<String, dynamic>;
            if (data['status'] != 'available') return false;
            if (RescueCascade.tierOf(data, now: now) != RescueTier.people) return false;
            return DispatchEngine.stateOf(data, now: now).isOfferedTo(uid);
          }).toList();
    final offerIds = offers.map((d) => d.id).toSet();

    final filteredDonations = allDocs.where((doc) {
      final data = doc.data() as Map<String, dynamic>;
      if (data['status'] != 'available') return false;
      if (offerIds.contains(doc.id)) return false; // shown as an offer instead

      // Role and rescue tier: NGOs see food that is still safe for people;
      // farmers see what has moved on to animal feed or compost.
      if (!RescueCascade.visibleTo(data, isFarmer: _isFarmer, now: now)) return false;

      // While one NGO holds an exclusive offer, nobody else can request it.
      if (!_isFarmer && !DispatchEngine.onOpenBoardFor(data, uid, now: now)) return false;

      final docCategory = data['category'] as String? ?? 'Other';
      final tier = RescueCascade.tierOf(data, now: now);

      if (_selectedCategory == 'Animal Feed') {
        if (tier != RescueTier.animalFeed) return false;
      } else if (_selectedCategory == 'Compost') {
        if (tier != RescueTier.compost) return false;
      } else if (_selectedCategory == 'Food') {
        // "Food" covers every food category, not only the literal one.
        if (!RescueCascade.isFood(docCategory)) return false;
      } else if (_selectedCategory != 'All') {
        if (docCategory != _selectedCategory) return false;
      }

      // Radius filter: only apply when a radius is selected AND we have user location
      if (_selectedRadius != null && _userLat != null && _userLng != null) {
        final donLat = (data['latitude'] as num?)?.toDouble();
        final donLng = (data['longitude'] as num?)?.toDouble();
        if (donLat == null || donLng == null) {
          // No coordinates on this donation — exclude from radius-filtered view
          return false;
        }
        final distKm = _mapService.calculateDistance(_userLat!, _userLng!, donLat, donLng);
        if (distKm > _selectedRadius!) return false;
      }

      return true;
    }).toList();

    // Sort by distance when radius is active
    if (_selectedRadius != null && _userLat != null && _userLng != null) {
      filteredDonations.sort((a, b) {
        final aData = a.data() as Map<String, dynamic>;
        final bData = b.data() as Map<String, dynamic>;
        final aLat = (aData['latitude'] as num?)?.toDouble();
        final aLng = (aData['longitude'] as num?)?.toDouble();
        final bLat = (bData['latitude'] as num?)?.toDouble();
        final bLng = (bData['longitude'] as num?)?.toDouble();
        if (aLat == null || aLng == null) return 1;
        if (bLat == null || bLng == null) return -1;
        final aDist = _mapService.calculateDistance(_userLat!, _userLng!, aLat, aLng);
        final bDist = _mapService.calculateDistance(_userLat!, _userLng!, bLat, bLng);
        return aDist.compareTo(bDist);
      });
    }

    if (filteredDonations.isEmpty && offers.isEmpty) {
      return _buildEmptyState();
    }

    return CustomScrollView(
      // Re-keyed per filter so a new selection cross-fades and staggers in,
      // while live stream updates within a filter do not.
      key: ValueKey('grid|$_selectedCategory|$_selectedRadius'),
      slivers: [
        if (offers.isNotEmpty) SliverToBoxAdapter(child: _buildOffersSection(offers)),
        if (filteredDonations.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
              child: Text(
                'Nothing else on the board right now.',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(fontSize: 13.5, color: AppColors.slate),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 110),
            sliver: SliverGrid(
              gridDelegate: _gridDelegate(context),
              delegate: SliverChildBuilderDelegate(
                childCount: filteredDonations.length,
                (context, index) {
                  final donation = filteredDonations[index].data() as Map<String, dynamic>;
                  // Calculate distance to this donation
                  final donLat = (donation['latitude'] as num?)?.toDouble();
                  final donLng = (donation['longitude'] as num?)?.toDouble();
                  double? distKm;
                  if (_userLat != null && _userLng != null && donLat != null && donLng != null) {
                    distKm = _mapService.calculateDistance(_userLat!, _userLng!, donLat, donLng);
                  }
                  final card =
                      _buildDonationCard(donation, filteredDonations[index].id, distKm: distKm);
                  return index < 8 ? FadeSlideIn(index: index, child: card) : card;
                },
              ),
            ),
          ),
      ],
    );
  }

  // ─── LOADING GRID ─────────────────────────────────────────────────────────

  Widget _buildLoadingGrid(BuildContext context) {
    return GridView.builder(
      key: const ValueKey('loading'),
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 110),
      gridDelegate: _gridDelegate(context),
      itemCount: 6,
      itemBuilder: (_, __) => const _DonationCardSkeleton(),
    );
  }

  // ─── ERROR STATE ──────────────────────────────────────────────────────────

  Widget _buildErrorState(String error) {
    return SingleChildScrollView(
      key: const ValueKey('error'),
      padding: const EdgeInsets.only(bottom: 110),
      child: AppEmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Unable to load donations',
        message: error,
        color: _role.mid,
        actionLabel: 'Try again',
        actionIcon: Icons.refresh_rounded,
        onAction: () => setState(() {}),
      ),
    );
  }

  // ─── EMPTY STATE ──────────────────────────────────────────────────────────

  Widget _buildEmptyState() {
    return SingleChildScrollView(
      key: ValueKey('empty|$_selectedCategory'),
      padding: const EdgeInsets.only(bottom: 110),
      child: AppEmptyState(
        icon: Icons.inbox_rounded,
        title: 'No donations available',
        message: _selectedCategory == 'All' ? 'Check back later for new items' : 'No items in $_selectedCategory category',
        color: _role.mid,
      ),
    );
  }

  // ─── DONATION CARD ────────────────────────────────────────────────────────

  Widget _buildDonationCard(Map<String, dynamic> donation, String donationId, {double? distKm}) {
    final imageUrls = List<String>.from(donation['imageUrls'] ?? []);
    final imageUrl = imageUrls.isNotEmpty ? imageUrls[0] : null;
    final category = (donation['category'] as String?) ?? 'Other';

    // Parse food safety fields
    final pickupDeadlineTs = donation['pickupDeadline'];
    final DateTime? pickupDeadline = pickupDeadlineTs is Timestamp ? pickupDeadlineTs.toDate() : null;
    final dietaryTags = List<String>.from(donation['dietaryTags'] ?? []);
    final allergenTags = List<String>.from(donation['allergenTags'] ?? []);
    final isFood = RescueCascade.isFood(category);
    // Set once food has moved past people, to animal feed or compost
    final rescueTier = RescueCascade.tierOf(donation);
    final downTier = rescueTier == RescueTier.animalFeed || rescueTier == RescueTier.compost;

    final donorName = (donation['donorName'] as String?)?.trim() ?? '';
    final location = (donation['location'] as String?)?.trim() ?? '';

    return AppCard(
      padding: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      onTap: () => _showDonationDetails(donation, donationId),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Image area ──
          SizedBox(
            height: _cardImageHeight,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AppNetworkImage(
                  url: imageUrl,
                  height: _cardImageHeight,
                  width: double.infinity,
                  placeholderIcon: _getCategoryIcon(category),
                  placeholderColor: _role.mid,
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  right: 44,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _ImagePill(
                      icon: _getCategoryIcon(category),
                      iconColor: _role.mid,
                      label: category,
                    ),
                  ),
                ),
                // Allergen warning — full list is in the detail sheet
                if (isFood && allergenTags.isNotEmpty)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Tooltip(
                      message: 'Contains allergens: ${allergenTags.join(', ')}',
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.94),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.warning_amber_rounded,
                          size: 15,
                          color: AppColors.warning,
                        ),
                      ),
                    ),
                  ),
                // Dietary tags (compact)
                if (isFood && dietaryTags.isNotEmpty)
                  Positioned(
                    bottom: 8,
                    left: 8,
                    right: 8,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _ImagePill(
                        icon: DietaryTag.iconFor(dietaryTags.first),
                        iconColor: DietaryTag.colorFor(dietaryTags.first),
                        label: dietaryTags.length > 1
                            ? '${dietaryTags.first} +${dietaryTags.length - 1}'
                            : dietaryTags.first,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // ── Details ──
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      '${donation['title'] ?? 'Untitled'}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                        letterSpacing: -0.2,
                        height: 1.2,
                      ),
                    ),
                  ),
                  _buildCardMetaLine(Icons.inventory_2_rounded, '${donation['quantity'] ?? ''}'),
                  const SizedBox(height: 4),
                  _buildCardMetaLine(Icons.person_rounded, donorName.isNotEmpty ? donorName : 'Donor'),
                  const SizedBox(height: 4),
                  // Distance & proximity match, or the pickup area when the
                  // distance is unknown
                  if (distKm != null)
                    Row(
                      children: [
                        Icon(Icons.near_me_rounded, size: 13, color: _role.mid),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            distKm < 1 ? '${(distKm * 1000).round()} m' : '${distKm.toStringAsFixed(1)} km',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.wheatPale,
                            borderRadius: BorderRadius.circular(AppDimensions.radiusXS),
                          ),
                          child: Text(
                            '${(100.0 * math.exp(-(distKm * distKm) / (2.0 * 6.0 * 6.0))).clamp(25.0, 99.0).toStringAsFixed(0)}% match',
                            style: GoogleFonts.inter(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.wheatDeep,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    _buildCardMetaLine(
                      Icons.location_on_rounded,
                      location.isNotEmpty ? location : 'Location not shared',
                    ),
                  const SizedBox(height: 9),
                  // Urgency for perishable food, otherwise availability
                  Align(
                    alignment: Alignment.centerLeft,
                    child: downTier
                        ? RescueTierPill(tier: rescueTier!, dense: true)
                        : isFood && pickupDeadline != null
                            ? PerishabilityBadge(pickupDeadline: pickupDeadline, compact: true)
                            : StatusPill.forStatus('available', dense: true),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardMetaLine(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 13, color: AppColors.mediumGray),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(fontSize: 12, color: AppColors.slate),
          ),
        ),
      ],
    );
  }

  // ─── DONATION DETAIL SHEET (UNCHANGED LOGIC) ─────────────────────────────

  void _showDonationDetails(Map<String, dynamic> donation, String donationId) {
    final category = (donation['category'] as String?) ?? 'Other';
    final imageUrls = donation['imageUrls'] != null ? List<String>.from(donation['imageUrls'] as List) : const <String>[];
    final donorName = (donation['donorName'] as String?)?.trim() ?? '';
    final hasCoords = donation['latitude'] != null && donation['longitude'] != null;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      clipBehavior: Clip.antiAlias,
      builder: (sheetContext) => DraggableScrollableSheet(
        initialChildSize: 0.8,
        maxChildSize: 0.95,
        minChildSize: 0.5,
        expand: false,
        builder: (_, scrollController) => Column(
          children: [
            const SheetHandle(),
            // Scrollable body
            Expanded(
              child: SingleChildScrollView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Image carousel
                    if (imageUrls.isNotEmpty) ...[
                      _ImageCarousel(
                        urls: imageUrls,
                        placeholderIcon: _getCategoryIcon(category),
                      ),
                      const SizedBox(height: 20),
                    ],

                    // Title
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        IconBadge(icon: _getCategoryIcon(category), color: _role.mid, size: 46),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${donation['title'] ?? 'Untitled'}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.outfit(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                  letterSpacing: -0.3,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                category,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(fontSize: 13, color: AppColors.slate),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: StatusPill.forStatus('available'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Description
                    Text(
                      '${donation['description'] ?? 'No description provided.'}',
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        color: AppColors.slate,
                        height: 1.55,
                      ),
                    ),

                    // Where this food is on its rescue path
                    if (RescueCascade.planOf(donation) != null) ...[
                      const SizedBox(height: 16),
                      RescuePathStrip(plan: RescueCascade.planOf(donation)!),
                    ],

                    // Food safety info block (food donations only)
                    if (RescueCascade.isFood(category)) _buildFoodSafetyDetailBlock(donation),

                    const SizedBox(height: 24),
                    _buildSheetEyebrow('Details'),
                    const SizedBox(height: 4),

                    // Detail rows
                    _buildDetailRow(Icons.category_rounded, 'Category', donation['category']),
                    const Divider(height: 1, color: AppColors.divider),
                    _buildDetailRow(Icons.inventory_2_rounded, 'Quantity', donation['quantity']),
                    const Divider(height: 1, color: AppColors.divider),
                    _buildDetailRow(Icons.star_rounded, 'Condition', donation['condition']),
                    const Divider(height: 1, color: AppColors.divider),
                    _buildDetailRow(Icons.location_on_rounded, 'Location', donation['location']),
                    if (donorName.isNotEmpty) ...[
                      const Divider(height: 1, color: AppColors.divider),
                      _buildDetailRow(Icons.person_rounded, 'Donor', donorName),
                    ],

                    // Get Directions button (only if donation has coordinates)
                    if (hasCoords) ...[
                      const SizedBox(height: 12),
                      Pressable(
                        onTap: () async {
                          final lat = (donation['latitude'] as num).toDouble();
                          final lng = (donation['longitude'] as num).toDouble();
                          await _mapService.openNavigationToCoords(lat, lng, label: donation['title']);
                        },
                        child: Container(
                          width: double.infinity,
                          height: 48,
                          decoration: BoxDecoration(
                            color: _role.pale,
                            borderRadius: BorderRadius.circular(AppDimensions.radiusM),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.directions_rounded, color: _role.mid, size: 19),
                              const SizedBox(width: 8),
                              Text(
                                'Get Directions',
                                style: GoogleFonts.inter(
                                  color: _role.mid,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Sticky actions
            Container(
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: AppColors.divider)),
              ),
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Row(
                  children: [
                    // Message Donor button
                    Expanded(
                      flex: 2,
                      child: Tooltip(
                        message: 'Message donor',
                        child: Pressable(
                          onTap: () {
                            Navigator.pop(sheetContext);
                            _openChatWithDonor(donationId, donation);
                          },
                          child: Container(
                            height: 54,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(AppDimensions.radiusM + 2),
                              border: Border.all(color: _role.mid, width: 1.5),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.chat_bubble_outline_rounded, color: _role.mid, size: 18),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Message',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.inter(
                                      color: _role.mid,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Request button
                    Expanded(
                      flex: 3,
                      child: GradientButton(
                        label: 'Request',
                        icon: Icons.send_rounded,
                        gradient: _requestGradient,
                        glowColor: AppColors.wave,
                        onPressed: () => _handleRequestDonation(donationId, donation),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSheetEyebrow(String text) {
    return Text(
      text.toUpperCase(),
      style: GoogleFonts.inter(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1,
        color: AppColors.mediumGray,
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String? value) {
    return InfoRow(icon: icon, label: label, value: value ?? 'N/A', color: _role.mid);
  }

  // ─── FOOD SAFETY DETAIL BLOCK ─────────────────────────────────────────────

  Widget _buildFoodSafetyDetailBlock(Map<String, dynamic> donation) {
    final pickupDeadlineTs = donation['pickupDeadline'];
    final DateTime? pickupDeadline = pickupDeadlineTs is Timestamp ? pickupDeadlineTs.toDate() : null;

    final cookedAtTs = donation['cookedAt'];
    final DateTime? cookedAt = cookedAtTs is Timestamp ? cookedAtTs.toDate() : null;

    final dietaryTags = List<String>.from(donation['dietaryTags'] ?? []);
    final allergenTags = List<String>.from(donation['allergenTags'] ?? []);

    if (pickupDeadline == null && cookedAt == null && dietaryTags.isEmpty && allergenTags.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _role.pale,
        borderRadius: BorderRadius.circular(AppDimensions.radiusM),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.health_and_safety_rounded, size: 18, color: _role.mid),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Food Safety Info',
                  style: GoogleFonts.outfit(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ],
          ),

          // Pickup countdown badge (prominent)
          if (pickupDeadline != null) ...[
            const SizedBox(height: 12),
            PerishabilityBadge(pickupDeadline: pickupDeadline),
          ],

          // Cooked at info
          if (cookedAt != null) ...[
            const SizedBox(height: 12),
            _buildFoodInfoRow(
              Icons.restaurant_rounded,
              'Prepared at',
              '${cookedAt.day}/${cookedAt.month}/${cookedAt.year}  '
                  '${cookedAt.hour}:${cookedAt.minute.toString().padLeft(2, '0')}',
            ),
          ],

          // Pickup deadline row
          if (pickupDeadline != null) ...[
            SizedBox(height: cookedAt != null ? 8 : 12),
            _buildFoodInfoRow(
              Icons.timer_rounded,
              'Pickup by',
              '${pickupDeadline.day}/${pickupDeadline.month}/${pickupDeadline.year}  '
                  '${pickupDeadline.hour}:${pickupDeadline.minute.toString().padLeft(2, '0')}',
            ),
          ],

          // Dietary tags
          if (dietaryTags.isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildSheetEyebrow('Dietary'),
            const SizedBox(height: 8),
            DietaryTagsRow(tags: dietaryTags),
          ],

          // Allergen tags
          if (allergenTags.isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildSheetEyebrow('Allergens'),
            const SizedBox(height: 8),
            AllergenTagsRow(tags: allergenTags),
          ],
        ],
      ),
    );
  }

  Widget _buildFoodInfoRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 15, color: _role.mid),
        ),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: GoogleFonts.inter(
            fontSize: 13.5,
            color: AppColors.slate,
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
        ),
      ],
    );
  }

  // ─── OPEN CHAT WITH DONOR ────────────────────────────────────────────────
  Future<void> _openChatWithDonor(String donationId, Map<String, dynamic> donation) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      AppSnack.info(context, 'Please log in to message donor');
      return;
    }
    final donorId = donation['donorId'] as String? ?? '';
    if (donorId.isEmpty) {
      AppSnack.warning(context, 'Donor information unavailable for this donation');
      return;
    }
    final donorName = donation['donorName'] as String? ?? 'Donor';
    final recipientName = user.displayName ?? (user.email?.split('@').first ?? 'Recipient');
    final title = donation['title'] as String? ?? 'Donation';

    try {
      final chatId = await _chatService.getOrCreateChat(
        donationId: donationId,
        donationTitle: title,
        donorId: donorId,
        donorName: donorName,
        recipientId: user.uid,
        recipientName: recipientName,
      );

      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            chatId: chatId,
            otherUserName: donorName,
            otherUserPhone: donation['donorPhone'] as String?,
            donationTitle: title,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().contains('permission-denied')
          ? 'Chat requires Firestore "chats" collection permissions in Firebase Console.'
          : 'Could not open chat: $e';
      AppSnack.error(context, msg);
    }
  }

  // ─── HANDLE REQUEST (UNCHANGED) ───────────────────────────────────────────

  Future<void> _handleRequestDonation(String donationId, Map<String, dynamic> donation) async {
    final currentUser = FirebaseAuth.instance.currentUser;

    if (currentUser == null) {
      Navigator.pop(context);
      AppSnack.error(context, 'Please login to request donations');
      return;
    }

    try {
      Navigator.pop(context);
      AppSnack.show(
        context,
        'Sending request...',
        duration: const Duration(seconds: 2),
      );

      await _firestoreService.createRequest(
        recipientId: currentUser.uid,
        donationId: donationId,
        message: 'I would like to request this donation: ${donation['title']}',
        recipientName: currentUser.displayName ?? 'Anonymous',
        recipientEmail: currentUser.email ?? '',
      );

      if (mounted) {
        AppSnack.success(context, 'Request sent successfully!');
      }
    } catch (e) {
      debugPrint('Error requesting donation: $e');
      if (mounted) {
        AppSnack.show(
          context,
          'Error: ${e.toString()}',
          type: AppSnackType.error,
          duration: const Duration(seconds: 4),
        );
      }
    }
  }

  // ─── BOTTOM NAV ───────────────────────────────────────────────────────────

  Widget _buildBottomNav() {
    const items = [
      AppNavItem(icon: Icons.explore_outlined, activeIcon: Icons.explore_rounded, label: 'Browse'),
      AppNavItem(icon: Icons.inbox_outlined, activeIcon: Icons.inbox_rounded, label: 'Requests'),
      AppNavItem(icon: Icons.map_outlined, activeIcon: Icons.map_rounded, label: 'Map'),
      AppNavItem(icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded, label: 'Profile'),
    ];
    const routes = [
      '',
      '/requests',
      '/map-view',
      '/profile'
    ];

    return AppBottomNav(
      items: items,
      currentIndex: _selectedIndex,
      color: _role.mid,
      onTap: (i) {
        if (_selectedIndex == i) return;
        setState(() => _selectedIndex = i);
        if (routes[i].isNotEmpty) {
          if (routes[i] == '/requests') {
            Navigator.pushNamed(context, routes[i], arguments: {'isDonorView': false});
          } else {
            Navigator.pushNamed(context, routes[i]);
          }
        }
      },
    );
  }
}

// ─── IMAGE OVERLAY PILL ───────────────────────────────────────────────────

/// Small white label that stays legible on top of a photo.
class _ImagePill extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;

  const _ImagePill({required this.icon, required this.iconColor, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(AppDimensions.radiusRound),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: iconColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── DONATION CARD SKELETON ───────────────────────────────────────────────

class _DonationCardSkeleton extends StatelessWidget {
  const _DonationCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return const AppCard(
      padding: EdgeInsets.zero,
      shadow: false,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Skeleton(height: _cardImageHeight, radius: 0),
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(12, 12, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Skeleton(height: 14),
                  SizedBox(height: 8),
                  Skeleton(width: 84, height: 14),
                  Spacer(),
                  Skeleton(width: 96, height: 11),
                  SizedBox(height: 8),
                  Skeleton(width: 70, height: 11),
                  SizedBox(height: 10),
                  Skeleton(width: 78, height: 20, radius: AppDimensions.radiusRound),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── DETAIL IMAGE CAROUSEL ────────────────────────────────────────────────

class _ImageCarousel extends StatefulWidget {
  final List<String> urls;
  final IconData placeholderIcon;

  const _ImageCarousel({required this.urls, required this.placeholderIcon});

  @override
  State<_ImageCarousel> createState() => _ImageCarouselState();
}

class _ImageCarouselState extends State<_ImageCarousel> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final count = widget.urls.length;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppDimensions.radiusL),
      child: SizedBox(
        height: 210,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PageView.builder(
              itemCount: count,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (context, index) => AppNetworkImage(
                url: widget.urls[index],
                height: 210,
                width: double.infinity,
                placeholderIcon: widget.placeholderIcon,
                placeholderColor: _role.mid,
              ),
            ),
            if (count > 1)
              Positioned(
                bottom: 10,
                left: 0,
                right: 0,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < count; i++)
                      AnimatedContainer(
                        duration: AppDurations.fast,
                        curve: Curves.easeOut,
                        width: i == _page ? 16 : 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 2.5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: i == _page ? 1 : 0.6),
                          borderRadius: BorderRadius.circular(3),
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
}
