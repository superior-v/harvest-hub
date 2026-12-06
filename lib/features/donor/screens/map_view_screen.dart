import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:harvest/core/constants/app_constants.dart';
import 'package:harvest/core/widgets/app_ui.dart';
import 'package:harvest/core/services/map_service.dart';
import 'package:harvest/core/services/firestore_service.dart';
import 'package:harvest/core/services/dispatch_engine.dart';
import 'package:harvest/core/services/rescue_cascade.dart';
import 'package:geolocator/geolocator.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';

class CategoryConfig {
  final String emoji;
  final Color color;
  final String label;

  const CategoryConfig({
    required this.emoji,
    required this.color,
    required this.label,
  });
}

class MapViewScreen extends StatefulWidget {
  const MapViewScreen({super.key});

  @override
  State<MapViewScreen> createState() => _MapViewScreenState();
}

class _MapViewScreenState extends State<MapViewScreen> {
  static const RolePalette _role = RolePalette.donor;

  GoogleMapController? _mapController;
  final MapService _mapService = MapService();
  final FirestoreService _firestoreService = FirestoreService();

  Position? _currentPosition;
  final Set<Marker> _markers = {};
  final List<Map<String, dynamic>> _rawDonations = [];
  final Map<String, BitmapDescriptor> _markerIconCache = {};
  Set<String> _userRequestedDonationIds = {};

  bool _isLoading = true;
  bool _isFarmer = false;
  String _selectedFilter = 'All';

  // UI only: true while a manual "my location" lookup is in flight.
  bool _locating = false;

  // Selected donation for the interactive bottom sheet preview card
  Map<String, dynamic>? _selectedDonation;
  String? _selectedDonationId;

  // Default fallback center location (India center)
  static const LatLng _defaultLocation = LatLng(20.5937, 78.9629);

  final List<String> _filterCategories = [
    'All',
    'Food',
    'Raw Produce',
    'Cooked Meals',
    'Clothes',
    'Organic Waste',
    'Medicine',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    _initializeMap();
  }

  Future<void> _initializeMap() async {
    await _checkUserRole();
    await _getCurrentLocation();
    await _loadUserRequests();
    await _loadDonations();
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadUserRequests() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final requestsSnap = await FirebaseFirestore.instance
            .collection('requests')
            .where('recipientId', isEqualTo: user.uid)
            .where('status', whereIn: ['pending', 'approved', 'accepted'])
            .get();

        _userRequestedDonationIds = requestsSnap.docs
            .map((d) => (d.data()['donationId'] as String? ?? ''))
            .where((id) => id.isNotEmpty)
            .toSet();
      } catch (e) {
        debugPrint('Error loading user requests: $e');
      }
    }
  }

  Future<void> _checkUserRole() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
        if (doc.exists && mounted) {
          final data = doc.data() as Map<String, dynamic>;
          if (data['role'] == 'farmer') {
            _isFarmer = true;
          }
        }
      } catch (e) {
        debugPrint('Error checking user role: $e');
      }
    }
  }

  Future<void> _getCurrentLocation() async {
    final position = await _mapService.getCurrentLocation();
    if (position != null && mounted) {
      setState(() {
        _currentPosition = position;
      });
      _mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(
          LatLng(position.latitude, position.longitude),
          14.0,
        ),
      );
    }
  }

  /// Runs the existing location lookup and shows the floating "locating" pill
  /// while it is in flight.
  Future<void> _recenter() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      await _getCurrentLocation();
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  static CategoryConfig getCategoryConfig(String category) {
    final lower = category.toLowerCase().trim();
    if (lower.contains('raw') ||
        lower.contains('produce') ||
        lower.contains('vegetable') ||
        lower.contains('fruit') ||
        lower.contains('fresh')) {
      return const CategoryConfig(
        emoji: '🥦',
        color: AppColors.primaryGreen,
        label: 'Raw Produce',
      );
    } else if (lower.contains('cooked') ||
        lower.contains('meal') ||
        lower.contains('curry') ||
        lower.contains('rice') ||
        lower.contains('hot') ||
        lower.contains('prepared')) {
      return const CategoryConfig(
        emoji: '🍲',
        color: Color(0xFFC8553D),
        label: 'Cooked Meals',
      );
    } else if (lower.contains('food') ||
        lower.contains('bakery') ||
        lower.contains('bread') ||
        lower.contains('canned') ||
        lower.contains('grocery') ||
        lower.contains('grain')) {
      return const CategoryConfig(
        emoji: '🥖',
        color: AppColors.wheatDeep,
        label: 'Food & Bakery',
      );
    } else if (lower.contains('cloth') ||
        lower.contains('wear') ||
        lower.contains('apparel') ||
        lower.contains('shirt') ||
        lower.contains('dress')) {
      return const CategoryConfig(
        emoji: '👕',
        color: AppColors.wave,
        label: 'Clothing',
      );
    } else if (lower.contains('waste') ||
        lower.contains('manure') ||
        lower.contains('seed') ||
        lower.contains('farm') ||
        lower.contains('organic')) {
      return const CategoryConfig(
        emoji: '🌾',
        color: AppColors.earth,
        label: 'Farm & Organic',
      );
    } else if (lower.contains('med') ||
        lower.contains('health') ||
        lower.contains('pharma') ||
        lower.contains('tablet')) {
      return const CategoryConfig(
        emoji: '💊',
        color: Color(0xFFB03060),
        label: 'Medicine',
      );
    } else {
      return const CategoryConfig(
        emoji: '📦',
        color: Color(0xFF5E5A8C),
        label: 'Other',
      );
    }
  }

  /// Material icon used for a category in the UI chrome (the map pins keep
  /// drawing the emoji from [CategoryConfig]).
  static IconData _categoryIcon(String category) {
    if (category == 'All') return Icons.apps_rounded;
    switch (getCategoryConfig(category).label) {
      case 'Raw Produce':
        return Icons.eco_rounded;
      case 'Cooked Meals':
        return Icons.ramen_dining_rounded;
      case 'Food & Bakery':
        return Icons.bakery_dining_rounded;
      case 'Clothing':
        return Icons.checkroom_rounded;
      case 'Farm & Organic':
        return Icons.grass_rounded;
      case 'Medicine':
        return Icons.medication_rounded;
      default:
        return Icons.inventory_2_rounded;
    }
  }

  Future<BitmapDescriptor> _getCategoryMarker(String category, {bool isSelected = false}) async {
    final cacheKey = '${category}_$isSelected';
    if (_markerIconCache.containsKey(cacheKey)) {
      return _markerIconCache[cacheKey]!;
    }

    final config = getCategoryConfig(category);
    final descriptor = await _createCustomPinBitmap(
      emoji: config.emoji,
      bgColor: config.color,
      isSelected: isSelected,
    );
    _markerIconCache[cacheKey] = descriptor;
    return descriptor;
  }

  Future<BitmapDescriptor> _createCustomPinBitmap({
    required String emoji,
    required Color bgColor,
    bool isSelected = false,
  }) async {
    final ui.PictureRecorder pictureRecorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(pictureRecorder);
    const double width = 110.0;
    const double height = 135.0;
    final double radius = isSelected ? 42.0 : 36.0;

    // Draw soft drop shadow under the pin
    final Paint shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.25)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawCircle(const Offset(width / 2, 44), radius + 2, shadowPaint);

    // Draw Pin pointer (triangle pointing to coordinates)
    final Path pinPath = Path();
    pinPath.moveTo((width / 2) - 14, 60);
    pinPath.lineTo(width / 2, height - 10);
    pinPath.lineTo((width / 2) + 14, 60);
    pinPath.close();

    final Paint pointerPaint = Paint()
      ..color = isSelected ? AppColors.ink : bgColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(pinPath, pointerPaint);

    // Draw outer circle
    final Paint outerPaint = Paint()
      ..color = isSelected ? AppColors.ink : bgColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(const Offset(width / 2, 44), radius, outerPaint);

    // Draw outer white ring border
    final Paint borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = isSelected ? 4.0 : 3.0;
    canvas.drawCircle(const Offset(width / 2, 44), radius - 1, borderPaint);

    // Draw inner white disc for emoji clarity
    final Paint innerCirclePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.95)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(
      const Offset(width / 2, 44),
      radius - (isSelected ? 7 : 6),
      innerCirclePaint,
    );

    // Draw Emoji in the center
    final TextPainter textPainter = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    );
    textPainter.text = TextSpan(
      text: emoji,
      style: TextStyle(
        fontSize: isSelected ? 32.0 : 26.0,
      ),
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset(
        (width - textPainter.width) / 2,
        44 - (textPainter.height / 2),
      ),
    );

    final ui.Image image = await pictureRecorder.endRecording().toImage(
          width.toInt(),
          height.toInt(),
        );
    final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen);
    }
    return BitmapDescriptor.bytes(byteData.buffer.asUint8List());
  }

  Future<void> _loadDonations() async {
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('donations')
          .where('status', isEqualTo: 'available')
          .get();

      _rawDonations.clear();
      for (var doc in snapshot.docs) {
        final data = doc.data();
        data['id'] = doc.id;
        _rawDonations.add(data);
      }

      await _rebuildMarkers();
    } catch (e) {
      debugPrint('Error loading donations for map: $e');
    }
  }

  Future<void> _rebuildMarkers() async {
    final Set<Marker> newMarkers = {};

    // Current location marker
    if (_currentPosition != null) {
      newMarkers.add(
        Marker(
          markerId: const MarkerId('current_user_location'),
          position: LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
          infoWindow: const InfoWindow(title: '📍 Your Location'),
        ),
      );
    }

    final now = DateTime.now();
    final uid = FirebaseAuth.instance.currentUser?.uid;

    for (var data in _rawDonations) {
      final lat = (data['latitude'] as num?)?.toDouble();
      final lon = (data['longitude'] as num?)?.toDouble();
      final category = data['category'] as String? ?? 'Other';
      final donationId = data['id'] as String;

      // Role and rescue tier: NGOs see food still safe for people, farmers
      // see what has moved on to animal feed or compost.
      if (!RescueCascade.visibleTo(data, isFarmer: _isFarmer, now: now)) continue;
      // An exclusive dispatch offer is hidden from everyone but its holder.
      if (!_isFarmer && !DispatchEngine.onOpenBoardFor(data, uid, now: now)) continue;

      if (_selectedFilter != 'All') {
        final config = getCategoryConfig(category);
        if (_selectedFilter != config.label && _selectedFilter != category) {
          continue;
        }
      }

      if (lat != null && lon != null) {
        final isSelected = _selectedDonationId == donationId;
        final icon = await _getCategoryMarker(category, isSelected: isSelected);

        newMarkers.add(
          Marker(
            markerId: MarkerId(donationId),
            position: LatLng(lat, lon),
            icon: icon,
            zIndexInt: isSelected ? 2 : 1,
            onTap: () {
              _onMarkerTapped(donationId, data, lat, lon);
            },
          ),
        );
      }
    }

    if (mounted) {
      setState(() {
        _markers
          ..clear()
          ..addAll(newMarkers);
      });
    }
  }

  void _onMarkerTapped(String donationId, Map<String, dynamic> data, double lat, double lon) {
    setState(() {
      _selectedDonationId = donationId;
      _selectedDonation = data;
    });

    // Rebuild markers to highlight the selected pin
    _rebuildMarkers();

    // Pan camera slightly lower so bottom preview card doesn't obscure the marker pin
    _mapController?.animateCamera(
      CameraUpdate.newLatLng(LatLng(lat - 0.003, lon)),
    );
  }

  void _closePreviewCard() {
    setState(() {
      _selectedDonationId = null;
      _selectedDonation = null;
    });
    _rebuildMarkers();
  }

  double? _calculateDistance(double? targetLat, double? targetLon) {
    if (_currentPosition == null || targetLat == null || targetLon == null) {
      return null;
    }
    return Geolocator.distanceBetween(
          _currentPosition!.latitude,
          _currentPosition!.longitude,
          targetLat,
          targetLon,
        ) /
        1000;
  }

  String _formatUrgency(dynamic expiryDateRaw) {
    if (expiryDateRaw == null) return 'Fresh / Available';
    DateTime? expiry;
    if (expiryDateRaw is Timestamp) {
      expiry = expiryDateRaw.toDate();
    } else if (expiryDateRaw is DateTime) {
      expiry = expiryDateRaw;
    } else if (expiryDateRaw is String) {
      expiry = DateTime.tryParse(expiryDateRaw);
    }
    if (expiry == null) return 'Fresh / Available';

    final now = DateTime.now();
    final diff = expiry.difference(now);

    if (diff.isNegative) {
      return 'Expired';
    } else if (diff.inMinutes < 60) {
      return 'Urgent: ${diff.inMinutes}m left!';
    } else if (diff.inHours < 24) {
      return '${diff.inHours}h ${diff.inMinutes % 60}m left';
    } else if (diff.inDays == 1) {
      return 'Expires tomorrow';
    } else {
      return 'Expires in ${diff.inDays} days';
    }
  }

  Color _formatUrgencyColor(dynamic expiryDateRaw) {
    if (expiryDateRaw == null) return AppColors.success;
    DateTime? expiry;
    if (expiryDateRaw is Timestamp) {
      expiry = expiryDateRaw.toDate();
    } else if (expiryDateRaw is DateTime) {
      expiry = expiryDateRaw;
    } else if (expiryDateRaw is String) {
      expiry = DateTime.tryParse(expiryDateRaw);
    }
    if (expiry == null) return AppColors.success;

    final diff = expiry.difference(DateTime.now());
    if (diff.isNegative || diff.inHours <= 3) {
      return AppColors.error;
    } else if (diff.inHours <= 12) {
      return AppColors.warning;
    } else {
      return AppColors.success;
    }
  }

  Future<void> _launchDirections(double lat, double lon) async {
    final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lon');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(uri);
      }
    } catch (e) {
      if (mounted) {
        AppSnack.error(context, 'Could not open map navigation: $e');
      }
    }
  }

  // ── Shared text styles ─────────────────────────────────────────────────────

  TextStyle get _sheetTitleStyle => GoogleFonts.outfit(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: AppColors.ink,
        height: 1.2,
      );

  TextStyle get _sectionLabelStyle => GoogleFonts.inter(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 1,
        color: AppColors.mediumGray,
      );

  Widget _infoGroup(List<Widget> rows) {
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) {
        children.add(const Divider(height: 1, thickness: 1, color: AppColors.border));
      }
      children.add(rows[i]);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.mist,
        borderRadius: BorderRadius.circular(AppDimensions.radiusL),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    );
  }

  // ── Quick request sheet ────────────────────────────────────────────────────

  void _showQuickRequestModal(Map<String, dynamic> donation) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      AppSnack.info(context, 'Please log in to make a request');
      return;
    }

    if (user.uid == donation['donorId']) {
      AppSnack.warning(context, 'You cannot request your own donation listing.');
      return;
    }

    final messageController = TextEditingController(
      text: 'Hello, I would like to request this surplus food for our community. I can pick it up promptly.',
    );
    bool isSubmitting = false;

    final donationTitle = (donation['title'] ?? 'Food Donation').toString();
    final donationLocation = (donation['location'] ?? 'Nearby pickup point').toString();
    final donationQuantity = (donation['quantity'] ?? '').toString();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      clipBehavior: Clip.antiAlias,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetContext, setModalState) {
          final mq = MediaQuery.of(sheetContext);
          final keyboard = mq.viewInsets.bottom;
          final maxHeight = (mq.size.height - keyboard - mq.viewPadding.top - 24)
              .clamp(220.0, double.infinity)
              .toDouble();

          Future<void> submit() async {
            setModalState(() => isSubmitting = true);
            try {
              await _firestoreService.createRequest(
                recipientId: user.uid,
                donationId: donation['id'],
                message: messageController.text.trim(),
                recipientName: user.displayName ?? 'Recipient',
                recipientEmail: user.email ?? '',
              );

              if (mounted && sheetContext.mounted) {
                setState(() {
                  _userRequestedDonationIds.add(donation['id']);
                });
                Navigator.pop(sheetContext);
                _closePreviewCard();
                AppSnack.success(context, 'Request sent! Donor will be notified.');
              }
            } catch (e) {
              setModalState(() => isSubmitting = false);
              final errorMsg = e.toString().replaceAll('Exception:', '').trim();
              final isAlreadyRequested = errorMsg.toLowerCase().contains('already requested');

              if (!mounted) return;

              if (isAlreadyRequested) {
                setState(() {
                  _userRequestedDonationIds.add(donation['id']);
                });
              }

              if (sheetContext.mounted) {
                Navigator.pop(sheetContext);
                if (isAlreadyRequested) {
                  AppSnack.warning(context, 'You have already requested this donation.');
                } else {
                  AppSnack.error(context, errorMsg);
                }
              }
            }
          }

          return Padding(
            padding: EdgeInsets.only(bottom: keyboard),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SheetHandle(),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              IconBadge(
                                icon: Icons.handshake_rounded,
                                color: _role.mid,
                                size: 46,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Quick Request', style: _sheetTitleStyle),
                                    const SizedBox(height: 2),
                                    Text(
                                      donationTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.inter(
                                        fontSize: 13.5,
                                        color: AppColors.slate,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          _infoGroup([
                            InfoRow(
                              icon: Icons.location_on_rounded,
                              label: 'Pickup location',
                              value: donationLocation,
                              color: _role.mid,
                            ),
                            if (donationQuantity.trim().isNotEmpty)
                              InfoRow(
                                icon: Icons.inventory_2_rounded,
                                label: 'Quantity',
                                value: donationQuantity,
                                color: _role.mid,
                              ),
                          ]),
                          const SizedBox(height: 20),
                          Text('PICKUP MESSAGE FOR DONOR', style: _sectionLabelStyle),
                          const SizedBox(height: 8),
                          TextField(
                            controller: messageController,
                            maxLines: 3,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: const InputDecoration(
                              hintText:
                                  'Add an optional note about pickup timing or quantity needed...',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      12,
                      20,
                      12 + (keyboard > 0 ? 0 : mq.viewPadding.bottom),
                    ),
                    decoration: const BoxDecoration(
                      color: AppColors.surface,
                      border: Border(top: BorderSide(color: AppColors.divider)),
                    ),
                    child: GradientButton(
                      label: 'Send Request Now',
                      icon: Icons.send_rounded,
                      loading: isSubmitting,
                      gradient: AppColors.primaryGradient,
                      glowColor: _role.mid,
                      onPressed: submit,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ── Filter sheet ───────────────────────────────────────────────────────────

  void _showFilterSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      clipBehavior: Clip.antiAlias,
      builder: (sheetContext) {
        final mq = MediaQuery.of(sheetContext);
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: mq.size.height * 0.8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SheetHandle(),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(20, 6, 20, 20 + mq.viewPadding.bottom),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Filter Map by Category', style: _sheetTitleStyle),
                      const SizedBox(height: 4),
                      Text(
                        'Choose what the pins on the map should show.',
                        style: GoogleFonts.inter(fontSize: 13.5, color: AppColors.slate),
                      ),
                      const SizedBox(height: 18),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          const gap = 10.0;
                          final tileWidth = (constraints.maxWidth - gap) / 2;
                          return Wrap(
                            spacing: gap,
                            runSpacing: gap,
                            children: _filterCategories.map((cat) {
                              final isSelected = _selectedFilter == cat;
                              final config = cat == 'All' ? null : getCategoryConfig(cat);
                              return SizedBox(
                                width: tileWidth,
                                child: _CategoryTile(
                                  label: cat,
                                  icon: _categoryIcon(cat),
                                  iconColor: config?.color ?? _role.mid,
                                  accent: _role.mid,
                                  selected: isSelected,
                                  onTap: () {
                                    setState(() {
                                      _selectedFilter = cat;
                                    });
                                    _rebuildMarkers();
                                    Navigator.pop(sheetContext);
                                  },
                                ),
                              );
                            }).toList(),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ── Screen ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final donationCount =
        _markers.where((m) => m.markerId.value != 'current_user_location').length;
    final hasSelection = _selectedDonation != null;
    final bottomGap = mq.padding.bottom + 12;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppOverlays.onLight,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Stack(
          children: [
            // 1. Full interactive Google Map
            if (!_isLoading)
              Positioned.fill(
                child: GoogleMap(
                  initialCameraPosition: CameraPosition(
                    target: _currentPosition != null
                        ? LatLng(_currentPosition!.latitude, _currentPosition!.longitude)
                        : _defaultLocation,
                    zoom: 14.0,
                  ),
                  markers: _markers,
                  myLocationEnabled: true,
                  myLocationButtonEnabled: false,
                  zoomControlsEnabled: false,
                  mapToolbarEnabled: false,
                  onMapCreated: (controller) {
                    _mapController = controller;
                  },
                  onTap: (_) {
                    if (_selectedDonation != null) {
                      _closePreviewCard();
                    }
                  },
                ),
              ),

            // 2. Branded loader until the map can render
            Positioned.fill(
              child: IgnorePointer(
                ignoring: !_isLoading,
                child: AnimatedSwitcher(
                  duration: AppDurations.medium,
                  child: _isLoading
                      ? _buildLoader()
                      : const SizedBox.shrink(key: ValueKey('map-ready')),
                ),
              ),
            ),

            // 3. Floating top chrome: pill bar, category chips, status pill
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                      child: FadeSlideIn(
                        offset: const Offset(0, -14),
                        child: _buildTopBar(donationCount),
                      ),
                    ),
                    if (!_isLoading)
                      FadeSlideIn(
                        index: 1,
                        offset: const Offset(0, -10),
                        child: _buildFilterChips(),
                      ),
                    AnimatedSwitcher(
                      duration: AppDurations.medium,
                      switchInCurve: AppMotion.enter,
                      switchOutCurve: AppMotion.exit,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: Tween<double>(begin: 0.94, end: 1).animate(animation),
                          child: child,
                        ),
                      ),
                      child: _buildStatusPill(donationCount),
                    ),
                  ],
                ),
              ),
            ),

            // 4. Zoom / recenter controls
            if (!_isLoading)
              AnimatedPositioned(
                duration: AppDurations.medium,
                curve: AppMotion.enter,
                right: 14,
                bottom: hasSelection ? bottomGap + 232 : bottomGap + 8,
                child: FadeSlideIn(
                  index: 2,
                  offset: const Offset(18, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _CircleButton(
                        icon: Icons.add_rounded,
                        tooltip: 'Zoom in',
                        elevated: true,
                        onTap: () => _mapController?.animateCamera(CameraUpdate.zoomIn()),
                      ),
                      const SizedBox(height: 10),
                      _CircleButton(
                        icon: Icons.remove_rounded,
                        tooltip: 'Zoom out',
                        elevated: true,
                        onTap: () => _mapController?.animateCamera(CameraUpdate.zoomOut()),
                      ),
                      const SizedBox(height: 10),
                      _CircleButton(
                        icon: Icons.my_location_rounded,
                        tooltip: 'My Location',
                        elevated: true,
                        background: _role.mid,
                        foreground: Colors.white,
                        onTap: _recenter,
                      ),
                    ],
                  ),
                ),
              ),

            // 5. Bottom preview card (slides up on marker tap, down on close)
            Positioned(
              left: 14,
              right: 14,
              bottom: bottomGap,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 320),
                reverseDuration: const Duration(milliseconds: 220),
                switchInCurve: AppMotion.enter,
                switchOutCurve: AppMotion.exit,
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    ...previousChildren,
                    if (currentChild != null) currentChild,
                  ],
                ),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.35),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: _selectedDonation == null
                    ? const SizedBox.shrink(key: ValueKey('no-preview'))
                    : KeyedSubtree(
                        key: ValueKey('preview-$_selectedDonationId'),
                        child: _buildBottomPreviewCard(_selectedDonation!),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoader() {
    return SizedBox.expand(
      key: const ValueKey('map-loader'),
      child: ColoredBox(
        color: AppColors.background,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BrandLogo(size: 64),
                const SizedBox(height: 24),
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    valueColor: AlwaysStoppedAnimation<Color>(_role.mid),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Finding donations near you…',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Loading the donation map and live pins',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(fontSize: 13.5, color: AppColors.slate),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(int donationCount) {
    final canPop = Navigator.canPop(context);
    final filtered = _selectedFilter != 'All';

    String subtitle;
    if (_isLoading) {
      subtitle = 'Live pins & nearby surplus food';
    } else if (donationCount == 0) {
      subtitle = filtered ? 'No pins · $_selectedFilter' : 'No donations on the map yet';
    } else {
      final noun = donationCount == 1 ? 'donation' : 'donations';
      subtitle = filtered
          ? '$donationCount $noun · $_selectedFilter'
          : '$donationCount $noun on the map';
    }

    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusRound),
        border: Border.all(color: AppColors.border),
        boxShadow: AppColors.floatingShadow,
      ),
      child: Row(
        children: [
          if (canPop)
            _CircleButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Back',
              size: 44,
              onTap: () => Navigator.maybePop(context),
            )
          else
            const SizedBox(width: 10),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Donation Map',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.outfit(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: AppColors.ink,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 1),
                AnimatedSwitcher(
                  duration: AppDurations.fast,
                  layoutBuilder: (currentChild, previousChildren) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      ...previousChildren,
                      if (currentChild != null) currentChild,
                    ],
                  ),
                  child: Text(
                    subtitle,
                    key: ValueKey(subtitle),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.slate,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _CircleButton(
            icon: Icons.tune_rounded,
            tooltip: 'Filter Category',
            size: 44,
            background: filtered ? _role.mid : AppColors.mist,
            foreground: filtered ? Colors.white : AppColors.ink,
            onTap: _showFilterSheet,
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 8),
      child: Row(
        children: _filterCategories.map((cat) {
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: AppFilterChip(
              label: cat,
              icon: _categoryIcon(cat),
              color: _role.mid,
              selected: _selectedFilter == cat,
              onTap: () {
                setState(() {
                  _selectedFilter = cat;
                });
                _rebuildMarkers();
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildStatusPill(int donationCount) {
    if (_isLoading) return const SizedBox.shrink(key: ValueKey('pill-none'));
    if (_locating) {
      return _FloatingPill(
        key: const ValueKey('pill-locating'),
        label: 'Finding your location…',
        leading: SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(_role.mid),
          ),
        ),
      );
    }
    if (donationCount == 0) {
      return _FloatingPill(
        key: const ValueKey('pill-empty'),
        label: _selectedFilter == 'All'
            ? 'No donations available right now'
            : 'No "$_selectedFilter" donations right now',
        leading: const Icon(Icons.search_off_rounded, size: 16, color: AppColors.slate),
      );
    }
    return const SizedBox.shrink(key: ValueKey('pill-none'));
  }

  // ── Preview card ───────────────────────────────────────────────────────────

  Widget _buildBottomPreviewCard(Map<String, dynamic> data) {
    final title = (data['title'] ?? 'Food Donation').toString();
    final category = (data['category'] ?? 'Food').toString();
    final quantity = (data['quantity'] ?? '').toString();
    final location = (data['location'] ?? 'Nearby pickup point').toString();
    final lat = (data['latitude'] as num?)?.toDouble();
    final lon = (data['longitude'] as num?)?.toDouble();
    final imageUrls = List<String>.from(data['imageUrls'] ?? []);
    final config = getCategoryConfig(category);
    final categoryIcon = _categoryIcon(category);
    final distanceKm = _calculateDistance(lat, lon);
    final urgencyText = _formatUrgency(data['expiryDate']);
    final urgencyColor = _formatUrgencyColor(data['expiryDate']);
    final isAlreadyRequested = _userRequestedDonationIds.contains(data['id']);

    final metaStyle = GoogleFonts.inter(
      fontSize: 12.5,
      fontWeight: FontWeight.w500,
      color: AppColors.slate,
      height: 1.25,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppDimensions.radiusXL),
        border: Border.all(color: AppColors.border),
        boxShadow: AppColors.floatingShadow,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Summary: thumbnail, title, category + distance, pickup point
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Pressable(
                  onTap: () => _showFullDetailsModal(data),
                  pressedScale: 0.98,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      AppNetworkImage(
                        url: imageUrls.isNotEmpty ? imageUrls.first : null,
                        width: 72,
                        height: 72,
                        borderRadius: BorderRadius.circular(16),
                        placeholderIcon: categoryIcon,
                        placeholderColor: config.color,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                color: AppColors.ink,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(categoryIcon, size: 14, color: config.color),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    distanceKm != null
                                        ? '${config.label} · ${distanceKm.toStringAsFixed(1)} km away'
                                        : config.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: metaStyle,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(
                                  Icons.location_on_rounded,
                                  size: 14,
                                  color: AppColors.mediumGray,
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    location,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: metaStyle,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),
              _CircleButton(
                icon: Icons.close_rounded,
                tooltip: 'Close',
                size: 44,
                visualSize: 32,
                iconSize: 18,
                background: AppColors.mist,
                foreground: AppColors.slate,
                onTap: _closePreviewCard,
              ),
            ],
          ),

          const SizedBox(height: 12),

          // State: urgency, quantity
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              StatusPill(
                label: urgencyText,
                color: urgencyColor,
                icon: Icons.schedule_rounded,
              ),
              _NeutralPill(label: 'Quantity: $quantity'),
            ],
          ),

          const SizedBox(height: 14),

          // Actions: request, directions, details
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 336;
              return Row(
                children: [
                  Expanded(
                    child: isAlreadyRequested
                        ? _OutlineAction(
                            icon: Icons.check_circle_rounded,
                            label: 'Requested',
                            tooltip: 'Already requested',
                            color: _role.mid,
                            borderColor: _role.mid,
                            onTap: () {
                              AppSnack.warning(
                                this.context,
                                'You already have an active request for this donation.',
                              );
                            },
                          )
                        : GradientButton(
                            label: 'Request',
                            icon: Icons.handshake_rounded,
                            height: 48,
                            gradient: AppColors.primaryGradient,
                            glowColor: _role.mid,
                            onPressed: () => _showQuickRequestModal(data),
                          ),
                  ),
                  if (lat != null && lon != null) ...[
                    const SizedBox(width: 8),
                    _OutlineAction(
                      icon: Icons.directions_rounded,
                      label: compact ? null : 'Directions',
                      tooltip: 'Directions',
                      onTap: () => _launchDirections(lat, lon),
                    ),
                  ],
                  const SizedBox(width: 8),
                  _OutlineAction(
                    icon: Icons.info_outline_rounded,
                    tooltip: 'Details',
                    onTap: () => _showFullDetailsModal(data),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // ── Full details sheet ─────────────────────────────────────────────────────

  void _showFullDetailsModal(Map<String, dynamic> data) {
    final title = (data['title'] ?? 'Food Donation').toString();
    final description = (data['description'] != null && data['description'].toString().trim().isNotEmpty)
        ? data['description'].toString()
        : 'No extra description provided by donor.';
    final category = (data['category'] ?? 'Other').toString();
    final condition = (data['condition'] ?? 'Fresh').toString();
    final quantity = (data['quantity'] ?? '1').toString();
    final location = (data['location'] ?? 'Pickup location not specified').toString();
    final donorName = data['donorName']?.toString() ?? 'Community Donor';
    final donorPhone = data['donorPhone']?.toString() ?? '';
    final lat = (data['latitude'] as num?)?.toDouble();
    final lon = (data['longitude'] as num?)?.toDouble();
    final imageUrls = List<String>.from(data['imageUrls'] ?? []);
    final config = getCategoryConfig(category);
    final categoryIcon = _categoryIcon(category);
    final distanceKm = _calculateDistance(lat, lon);
    final urgencyText = _formatUrgency(data['expiryDate']);
    final urgencyColor = _formatUrgencyColor(data['expiryDate']);
    final isAlreadyRequested = _userRequestedDonationIds.contains(data['id']);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      clipBehavior: Clip.antiAlias,
      builder: (sheetContext) => DraggableScrollableSheet(
        initialChildSize: 0.78,
        maxChildSize: 0.95,
        minChildSize: 0.5,
        expand: false,
        builder: (context, scrollController) => Column(
          children: [
            const SheetHandle(),
            Expanded(
              child: SingleChildScrollView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Photo / category header
                    if (imageUrls.isNotEmpty)
                      AppNetworkImage(
                        url: imageUrls.first,
                        height: 200,
                        width: double.infinity,
                        borderRadius: BorderRadius.circular(AppDimensions.radiusL),
                        placeholderIcon: categoryIcon,
                        placeholderColor: config.color,
                      )
                    else
                      Container(
                        height: 120,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: config.color.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(AppDimensions.radiusL),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              categoryIcon,
                              size: 40,
                              color: config.color.withValues(alpha: 0.7),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              config.label,
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.slate,
                              ),
                            ),
                          ],
                        ),
                      ),

                    const SizedBox(height: 16),

                    // Summary
                    Text(
                      title,
                      style: _sheetTitleStyle,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        StatusPill(
                          label: urgencyText,
                          color: urgencyColor,
                          icon: Icons.schedule_rounded,
                        ),
                        _NeutralPill(label: config.label, icon: categoryIcon, iconColor: config.color),
                        if (condition.isNotEmpty) _NeutralPill(label: condition),
                        if (isAlreadyRequested)
                          StatusPill(
                            label: 'Requested',
                            color: AppColors.success,
                            icon: Icons.check_circle_rounded,
                          ),
                      ],
                    ),

                    const SizedBox(height: 24),
                    Text('DESCRIPTION', style: _sectionLabelStyle),
                    const SizedBox(height: 8),
                    Text(
                      description,
                      style: GoogleFonts.inter(
                        fontSize: 13.5,
                        height: 1.55,
                        color: AppColors.slate,
                      ),
                    ),

                    const SizedBox(height: 24),
                    Text('PICKUP DETAILS', style: _sectionLabelStyle),
                    const SizedBox(height: 8),
                    _infoGroup([
                      InfoRow(
                        icon: Icons.inventory_2_rounded,
                        label: 'Quantity',
                        value: quantity,
                        color: _role.mid,
                      ),
                      InfoRow(
                        icon: Icons.location_on_rounded,
                        label: 'Pickup location',
                        value: location,
                        color: _role.mid,
                      ),
                      if (distanceKm != null)
                        InfoRow(
                          icon: Icons.near_me_rounded,
                          label: 'Distance',
                          value: '${distanceKm.toStringAsFixed(1)} km away from your location',
                          color: _role.mid,
                        ),
                    ]),

                    const SizedBox(height: 24),
                    Text('DONOR CONTACT', style: _sectionLabelStyle),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                      decoration: BoxDecoration(
                        color: AppColors.mist,
                        borderRadius: BorderRadius.circular(AppDimensions.radiusL),
                      ),
                      child: Row(
                        children: [
                          AppAvatar(name: donorName, size: 42, color: _role.mid),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  donorName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.inter(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  donorPhone.isNotEmpty
                                      ? donorPhone
                                      : 'Phone available upon acceptance',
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
                          if (donorPhone.isNotEmpty)
                            _CircleButton(
                              icon: Icons.phone_rounded,
                              tooltip: 'Call donor',
                              size: 44,
                              visualSize: 40,
                              iconSize: 19,
                              background: AppColors.surface,
                              foreground: _role.mid,
                              onTap: () async {
                                final uri = Uri.parse('tel:$donorPhone');
                                if (await canLaunchUrl(uri)) launchUrl(uri);
                              },
                            )
                          else
                            const SizedBox(width: 6),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Sticky action dock
            Container(
              padding: EdgeInsets.fromLTRB(
                20,
                12,
                20,
                12 + MediaQuery.of(context).viewPadding.bottom,
              ),
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: AppColors.divider)),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 360;
                  return Row(
                    children: [
                      if (lat != null && lon != null) ...[
                        _OutlineAction(
                          icon: Icons.directions_rounded,
                          label: compact ? null : 'Directions',
                          tooltip: 'Directions',
                          height: 54,
                          onTap: () => _launchDirections(lat, lon),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: isAlreadyRequested
                            ? _OutlineAction(
                                icon: Icons.check_circle_rounded,
                                label: 'Requested',
                                tooltip: 'Already requested',
                                height: 54,
                                color: _role.mid,
                                borderColor: _role.mid,
                                onTap: () {
                                  AppSnack.warning(
                                    this.context,
                                    'You already have an active request for this donation.',
                                  );
                                },
                              )
                            : GradientButton(
                                label: 'Request Donation',
                                icon: Icons.handshake_rounded,
                                gradient: AppColors.primaryGradient,
                                glowColor: _role.mid,
                                onPressed: () {
                                  Navigator.pop(sheetContext);
                                  _showQuickRequestModal(data);
                                },
                              ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// PRIVATE CHROME
// ═════════════════════════════════════════════════════════════════════════════

/// Round floating control. [size] is the touch target, [visualSize] the
/// painted circle (defaults to the full target).
class _CircleButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final double size;
  final double? visualSize;
  final double iconSize;
  final Color background;
  final Color foreground;
  final bool elevated;

  const _CircleButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.size = 46,
    this.visualSize,
    this.iconSize = 21,
    this.background = AppColors.surface,
    this.foreground = AppColors.ink,
    this.elevated = false,
  });

  @override
  Widget build(BuildContext context) {
    final d = visualSize ?? size;
    return Tooltip(
      message: tooltip,
      child: Pressable(
        onTap: onTap,
        pressedScale: 0.9,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: AnimatedContainer(
              duration: AppDurations.fast,
              width: d,
              height: d,
              decoration: BoxDecoration(
                color: background,
                shape: BoxShape.circle,
                border: elevated && background == AppColors.surface
                    ? Border.all(color: AppColors.border)
                    : null,
                boxShadow: elevated ? AppColors.cardShadow : null,
              ),
              child: Icon(icon, size: iconSize, color: foreground),
            ),
          ),
        ),
      ),
    );
  }
}

/// Small white status pill that floats over the map.
class _FloatingPill extends StatelessWidget {
  final String label;
  final Widget leading;

  const _FloatingPill({super.key, required this.label, required this.leading});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppDimensions.radiusRound),
          border: Border.all(color: AppColors.border),
          boxShadow: AppColors.cardShadow,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            leading,
            const SizedBox(width: 9),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Quiet, non-status pill (quantity, category, condition).
class _NeutralPill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color? iconColor;

  const _NeutralPill({required this.label, this.icon, this.iconColor});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.mist,
        borderRadius: BorderRadius.circular(AppDimensions.radiusRound),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: iconColor ?? AppColors.slate),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.1,
                color: AppColors.slate,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Outlined secondary action. Without a [label] it is a square icon button.
class _OutlineAction extends StatelessWidget {
  final IconData icon;
  final String? label;
  final String tooltip;
  final VoidCallback onTap;
  final double height;
  final Color color;
  final Color borderColor;

  const _OutlineAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.label,
    this.height = 48,
    this.color = AppColors.deepGreen,
    this.borderColor = AppColors.border,
  });

  @override
  Widget build(BuildContext context) {
    final button = Pressable(
      onTap: onTap,
      child: Container(
        height: height,
        width: label == null ? height : null,
        padding: EdgeInsets.symmetric(horizontal: label == null ? 0 : 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppDimensions.radiusM + 2),
          border: Border.all(color: borderColor, width: 1.2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 19, color: color),
            if (label != null) ...[
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return label == null ? Tooltip(message: tooltip, child: button) : button;
  }
}

/// Selectable category tile for the filter sheet.
class _CategoryTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color iconColor;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryTile({
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      haptic: true,
      child: AnimatedContainer(
        duration: AppDurations.fast,
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.10) : AppColors.mist,
          borderRadius: BorderRadius.circular(AppDimensions.radiusM),
          border: Border.all(
            color: selected ? accent : Colors.transparent,
            width: 1.4,
          ),
        ),
        child: Row(
          children: [
            IconBadge(
              icon: icon,
              color: iconColor,
              size: 32,
              background: AppColors.surface,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: AppColors.ink,
                  height: 1.2,
                ),
              ),
            ),
            if (selected) Icon(Icons.check_circle_rounded, size: 17, color: accent),
          ],
        ),
      ),
    );
  }
}
