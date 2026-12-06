import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:harvest/core/constants/app_constants.dart';
import 'package:harvest/core/services/image_picker_service.dart';
import 'package:harvest/core/services/storage_service.dart';
import 'package:harvest/core/services/firestore_service.dart';
import 'package:harvest/core/services/map_service.dart';
import 'package:harvest/core/services/item_classifier_service.dart';
import 'package:harvest/core/services/freshness_detector_service.dart';
import 'package:harvest/core/services/shelf_life_predictor_service.dart';
import 'package:harvest/core/widgets/app_ui.dart';
import 'package:harvest/core/widgets/shelf_life_countdown_widget.dart';
import 'package:harvest/core/services/proximity_matching_service.dart';
import 'package:harvest/core/services/dispatch_engine.dart';
import 'package:harvest/core/services/dispatch_service.dart';
import 'package:harvest/core/services/rescue_cascade.dart';
import 'package:harvest/core/widgets/proximity_matched_ngos_card.dart';
import 'package:firebase_auth/firebase_auth.dart';

class PostDonationScreen extends StatefulWidget {
  const PostDonationScreen({super.key});

  @override
  State<PostDonationScreen> createState() => _PostDonationScreenState();
}

class _StepInfo {
  final String title;
  final String short;
  final String hint;
  const _StepInfo(this.title, this.short, this.hint);
}

class _PostDonationScreenState extends State<PostDonationScreen> {
  static const RolePalette _role = RolePalette.donor;

  static const List<_StepInfo> _steps = [
    _StepInfo('Item details', 'Details', 'Tell recipients what you are giving.'),
    _StepInfo('Photos', 'Photos', 'Add up to 5 photos. We check them on your device.'),
    _StepInfo('Pickup', 'Pickup', 'Where and by when it can be collected.'),
  ];

  static const Map<String, IconData> _categoryIcons = {
    'Food': Icons.restaurant_rounded,
    'Raw Produce': Icons.eco_rounded,
    'Cooked Meals': Icons.soup_kitchen_rounded,
    'Clothes': Icons.checkroom_rounded,
    'Organic Waste': Icons.compost_rounded,
    'Manure': Icons.grass_rounded,
    'Seeds': Icons.spa_rounded,
    'Medicine': Icons.medication_rounded,
    'Books': Icons.menu_book_rounded,
    'Electronics': Icons.devices_rounded,
    'Furniture': Icons.chair_rounded,
    'Other': Icons.category_rounded,
  };

  static const Map<String, IconData> _conditionIcons = {
    'Fresh / New': Icons.auto_awesome_rounded,
    'Like New': Icons.thumb_up_alt_rounded,
    'Good': Icons.check_circle_outline_rounded,
    'Fair': Icons.remove_circle_outline_rounded,
  };

  int _currentStep = 0; // 0: Details, 1: Photos & Category, 2: Location & Time
  final PageController _pageController = PageController();
  bool _isUploading = false;
  bool _isGettingLocation = false;

  // Services
  final ImagePickerService _imagePickerService = ImagePickerService();
  final StorageService _storageService = StorageService();
  final FirestoreService _firestoreService = FirestoreService();
  final MapService _mapService = MapService();
  final ItemClassifierService _classifierService = ItemClassifierService();
  final FreshnessDetectorService _freshnessService = FreshnessDetectorService();
  final ShelfLifePredictorService _shelfLifeService = ShelfLifePredictorService();
  final ProximityMatchingService _proximityService = ProximityMatchingService();

  // AI Inference State
  bool _isAnalyzingImage = false;
  bool _photoAnalysed = false;
  ClassificationResult? _aiResult;
  FreshnessResult? _freshnessResult;
  StorageCondition _storageCondition = StorageCondition.roomTemperature;
  ShelfLifePrediction? _shelfLifePrediction;
  List<ProximityMatchResult> _nearbyMatches = [];

  // What happened to the last post, for the success dialog
  String? _firstOfferedTo;
  int _offerQueueLength = 0;
  RescueTier? _postedTier;

  // Controllers
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _quantityController = TextEditingController();
  final _locationController = TextEditingController();
  final _donorPhoneController = TextEditingController();

  // Data
  String _selectedCategory = 'Food';
  String _selectedCondition = 'Fresh / New';
  final List<File> _selectedImages = [];
  DateTime? _expiryDate;
  DateTime? _cookedAt;
  DateTime? _pickupDeadline;
  double? _latitude;
  double? _longitude;

  final Set<String> _selectedDietaryTags = {};
  final Set<String> _selectedAllergenTags = {};

  final List<String> _categories = [
    'Food',
    'Raw Produce',
    'Cooked Meals',
    'Clothes',
    'Organic Waste',
    'Manure',
    'Seeds',
    'Medicine',
    'Books',
    'Electronics',
    'Furniture',
    'Other',
  ];

  final List<String> _conditions = [
    'Fresh / New',
    'Like New',
    'Good',
    'Fair',
  ];

  final List<String> _dietaryOptions = [
    'Vegetarian',
    'Non-Veg',
    'Vegan',
    'Halal',
    'Gluten-Free',
    'Dairy-Free',
  ];

  final List<String> _allergenOptions = [
    'Contains Nuts',
    'Contains Dairy',
    'Contains Gluten',
    'Contains Soy',
    'Contains Seafood',
  ];

  @override
  void initState() {
    super.initState();
    _shelfLifeService.initialize().then((loaded) {
      if (mounted && loaded) {
        setState(() => _recalculateShelfLife());
      }
    });
    _proximityService.initialize().then((loaded) {
      if (mounted && loaded) {
        setState(() => _calculateProximityMatches());
      }
    });
    _recalculateShelfLife();
    _calculateProximityMatches();
  }

  Future<void> _calculateProximityMatches() async {
    final lat = _latitude ?? 12.9716;
    final lon = _longitude ?? 77.5946;
    final candidates = await _proximityService.getAvailableCandidates();
    final matches = _proximityService.rankNearbyRecipients(
      donorLat: lat,
      donorLon: lon,
      category: _selectedCategory,
      safeRemainingHours: _shelfLifePrediction?.estimatedHoursRemaining,
      estimatedPortions: DispatchEngine.parsePortions(_quantityController.text),
      customCandidates: candidates,
    );
    if (mounted) {
      setState(() => _nearbyMatches = matches);
    }
  }

  /// True when the freshness check is confident the food has gone off.
  bool get _isSpoiled =>
      _freshnessResult != null &&
      _freshnessResult!.isHighConfidence &&
      _freshnessResult!.isSpoiled;

  /// Timetable for the rescue cascade: people, then animal feed, then compost.
  RescuePlan? _buildRescuePlan(DateTime now) {
    final prediction = _shelfLifePrediction;
    if (prediction == null || !prediction.isPerishable) return null;
    return RescueCascade.plan(
      category: _selectedCategory,
      safeUntil: _expiryDate ?? prediction.safeConsumptionExpiry,
      dietaryTags: _selectedDietaryTags.toList(),
      allergenTags: _selectedAllergenTags.toList(),
      spoiled: _isSpoiled,
      now: now,
    );
  }

  /// Queue of nearby NGOs that get a timed, exclusive offer. Only built for
  /// food that is safe for people, short-lived, and posted with real GPS.
  Future<Map<String, dynamic>?> _buildDispatch(DateTime now) async {
    final prediction = _shelfLifePrediction;
    if (prediction == null || !prediction.isPerishable || _isSpoiled) return null;
    if (!RescueCascade.isFood(_selectedCategory)) return null;
    if (_latitude == null || _longitude == null) return null;

    final safeHours = (_expiryDate ?? prediction.safeConsumptionExpiry)
            .difference(now)
            .inMinutes /
        60.0;

    try {
      await _proximityService.initialize();
      final candidates = await _proximityService.getAvailableCandidates();
      final matches = _proximityService.rankNearbyRecipients(
        donorLat: _latitude!,
        donorLon: _longitude!,
        category: _selectedCategory,
        safeRemainingHours: safeHours,
        estimatedPortions: DispatchEngine.parsePortions(_quantityController.text),
        customCandidates: candidates,
      );
      final dispatch = DispatchEngine.build(
        ranked: DispatchService.queueFrom(matches),
        safeHours: safeHours,
        now: now,
      );
      final queue = (dispatch?['queue'] as List?) ?? const [];
      _firstOfferedTo = queue.isNotEmpty ? (queue.first as Map)['name'] as String? : null;
      _offerQueueLength = queue.length;
      return dispatch;
    } catch (e) {
      debugPrint('Dispatch queue could not be built, posting to open board: $e');
      return null;
    }
  }

  void _recalculateShelfLife() {
    final prediction = _shelfLifeService.predictShelfLife(
      category: _selectedCategory,
      specificItemName: _aiResult?.itemName,
      preparedAt: _cookedAt ?? DateTime.now(),
      storage: _storageCondition,
      isVisuallyFresh: _freshnessResult != null ? !_freshnessResult!.isSpoiled : null,
    );
    setState(() {
      _shelfLifePrediction = prediction;
      if (prediction.isPerishable) {
        _pickupDeadline = prediction.recommendedPickupDeadline;
        _expiryDate = prediction.safeConsumptionExpiry;
      }
    });
    _calculateProximityMatches();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _titleController.dispose();
    _descriptionController.dispose();
    _quantityController.dispose();
    _locationController.dispose();
    _donorPhoneController.dispose();
    super.dispose();
  }

  void _goToStep(int step) {
    if (step < 0 || step > 2) return;
    setState(() => _currentStep = step);
    _pageController.animateToPage(
      step,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOutCubic,
    );
  }

  bool _validateStep1() {
    if (_titleController.text.trim().isEmpty) {
      _showSnackbar('Please enter a donation title', isError: true);
      return false;
    }
    if (_descriptionController.text.trim().isEmpty) {
      _showSnackbar('Please enter a brief description', isError: true);
      return false;
    }
    if (_quantityController.text.trim().isEmpty) {
      _showSnackbar('Please specify the quantity', isError: true);
      return false;
    }
    return true;
  }

  bool _validateStep3() {
    if (_locationController.text.trim().isEmpty) {
      _showSnackbar('Please provide or detect a pickup address', isError: true);
      return false;
    }
    if (_donorPhoneController.text.trim().isEmpty) {
      _showSnackbar('Please enter your contact phone number', isError: true);
      return false;
    }
    return true;
  }

  Future<void> _autoDetectLocation() async {
    setState(() => _isGettingLocation = true);
    HapticFeedback.lightImpact();

    try {
      final hasPermission = await _mapService.requestLocationPermission();
      if (!hasPermission) {
        if (mounted) {
          _showSnackbar('Location permission is required. Please enable it in Settings.', isError: true);
        }
        setState(() => _isGettingLocation = false);
        return;
      }

      final position = await _mapService.getCurrentLocation();
      if (position == null) {
        if (mounted) {
          _showSnackbar('Unable to fetch GPS coordinates. Please ensure GPS is enabled.', isError: true);
        }
        setState(() => _isGettingLocation = false);
        return;
      }

      final address = await _mapService.getAddressFromCoordinates(
        position.latitude,
        position.longitude,
      );

      if (mounted) {
        setState(() {
          _latitude = position.latitude;
          _longitude = position.longitude;
          if (address != null && address.isNotEmpty) {
            _locationController.text = address;
          } else {
            _locationController.text = 'GPS: ${position.latitude.toStringAsFixed(5)}, ${position.longitude.toStringAsFixed(5)}';
          }
          _isGettingLocation = false;
        });

        _calculateProximityMatches();
        _showSnackbar('Location auto-filled: ${position.latitude.toStringAsFixed(4)}, ${position.longitude.toStringAsFixed(4)}');
      }
    } catch (e) {
      debugPrint('Error auto-detecting location: $e');
      if (mounted) {
        setState(() => _isGettingLocation = false);
        _showSnackbar('Error detecting location: $e', isError: true);
      }
    }
  }

  Future<void> _pickImages() async {
    if (_selectedImages.length >= 5) {
      _showSnackbar('Maximum 5 images allowed');
      return;
    }

    final File? image = await _imagePickerService.showImageSourceDialog(context);
    if (image != null && mounted) {
      setState(() {
        _selectedImages.add(image);
        _isAnalyzingImage = true;
      });
      HapticFeedback.selectionClick();

      // Trigger Dual-Model AI Pipeline
      try {
        final result = await _classifierService.classifyImage(image);
        // The freshness model only knows three fruits, so it is told what the
        // item classifier saw and stays silent for anything else.
        final freshness = await _freshnessService.analyzeFreshness(
          image,
          itemLabel: result?.rawLabel,
          itemIsConfident: result?.isConfident ?? false,
        );
        debugPrint('Dual-AI Pipeline: ItemResult=$result, Freshness=$freshness');

        if (mounted) {
          setState(() {
            _isAnalyzingImage = false;
            _photoAnalysed = true;
            _aiResult = result;
            _freshnessResult = freshness;

            // Only a confident prediction may change what the donor entered.
            if (result != null && result.isConfident) {
              if (_categories.contains(result.category)) {
                _selectedCategory = result.category;
              }
              if (_titleController.text.trim().isEmpty) {
                _titleController.text = '${result.itemName} Donation';
              }
            } else if (result == null && freshness != null) {
              _selectedCategory = 'Raw Produce';
              if (_titleController.text.trim().isEmpty) {
                _titleController.text = '${freshness.fruitType} Donation';
              }
            }

            // If produce and freshness check confirms status, adjust condition
            if (freshness != null && freshness.isHighConfidence) {
              if (freshness.isSpoiled) {
                _selectedCondition = 'Fair';
              } else {
                _selectedCondition = 'Fresh / New';
              }
            }

            // Sync dynamic shelf life
            _recalculateShelfLife();
          });

          if (freshness != null && freshness.isHighConfidence && freshness.isSpoiled) {
            _showSnackbar(
              'Safety alert: ${freshness.statusTitle}',
              isError: true,
            );
          } else if (result != null && result.isConfident) {
            _showSnackbar(
              'Detected ${result.itemName} (${result.category})',
            );
          } else if (result != null) {
            AppSnack.info(
              context,
              'Not sure what this is. Possibly ${result.itemName}; please check the category.',
            );
          } else if (freshness != null) {
            _showSnackbar(
              'Detected ${freshness.fruitType} (${freshness.statusTitle})',
            );
          }
        }
      } catch (e, stack) {
        debugPrint('Dual-AI Pipeline Error: $e\n$stack');
        if (mounted) {
          setState(() => _isAnalyzingImage = false);
          _showSnackbar('AI Detection Error: $e', isError: true);
        }
      }
    }
  }

  void _removeImage(int index) {
    if (index >= 0 && index < _selectedImages.length) {
      setState(() {
        _selectedImages.removeAt(index);
        if (_selectedImages.isEmpty) {
          // No photo left, so the analysis no longer describes anything.
          _photoAnalysed = false;
          _aiResult = null;
          _freshnessResult = null;
        }
      });
      if (_selectedImages.isEmpty) _recalculateShelfLife();
      HapticFeedback.lightImpact();
      _showSnackbar('Image removed');
    }
  }

  void _reorderImages(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) {
        newIndex -= 1;
      }
      final File item = _selectedImages.removeAt(oldIndex);
      _selectedImages.insert(newIndex, item);
    });
    HapticFeedback.selectionClick();
  }

  void _showSnackbar(String message, {bool isError = false}) {
    if (!mounted) return;
    if (isError) {
      AppSnack.error(context, message);
    } else {
      AppSnack.success(context, message);
    }
  }

  Future<void> _submitDonation() async {
    if (!_validateStep1() || !_validateStep3()) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showSnackbar('You must be logged in to post a donation', isError: true);
      return;
    }

    setState(() => _isUploading = true);

    try {
      String donorName = user.displayName ?? 'Community Donor';
      try {
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get()
            .timeout(const Duration(seconds: 4));
        donorName = userDoc.data()?['name'] ?? donorName;
      } catch (_) {}

      List<String> imageUrls = [];
      if (_selectedImages.isNotEmpty) {
        _showSnackbar('Compressing & uploading photos...');
        imageUrls = await _storageService.uploadMultipleImages(
          imageFiles: _selectedImages,
          folder: 'donations',
          userId: user.uid,
        );
      }

      final now = DateTime.now();
      _firstOfferedTo = null;
      _offerQueueLength = 0;
      final rescuePlan = _buildRescuePlan(now);
      final dispatch = await _buildDispatch(now);
      _postedTier = rescuePlan?.tierAt(now);

      await _firestoreService
          .createDonation(
            donorId: user.uid,
            title: _titleController.text.trim(),
            description: _descriptionController.text.trim(),
            category: _selectedCategory,
            condition: _selectedCondition,
            quantity: _quantityController.text.trim(),
            location: _locationController.text.trim(),
            latitude: _latitude,
            longitude: _longitude,
            imageUrls: imageUrls,
            expiryDate: _expiryDate,
            donorName: donorName,
            donorPhone: _donorPhoneController.text.trim(),
            cookedAt: _cookedAt,
            pickupDeadline: _pickupDeadline,
            dietaryTags: _selectedDietaryTags.toList(),
            allergenTags: _selectedAllergenTags.toList(),
            rescue: rescuePlan?.toFirestore(),
            dispatch: dispatch,
          )
          .timeout(const Duration(seconds: 10));

      if (mounted) {
        setState(() => _isUploading = false);
        _showSuccessDialog();
      }
    } catch (e) {
      debugPrint('Error creating donation: $e');
      if (mounted) {
        setState(() => _isUploading = false);
        _showSnackbar('Failed to post donation: $e', isError: true);
      }
    }
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        scrollable: true,
        contentPadding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 450),
              curve: AppMotion.spring,
              builder: (context, value, child) =>
                  Transform.scale(scale: value, child: child),
              child: Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: _role.pale,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.check_rounded, color: _role.mid, size: 40),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Donation live!',
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _postedTier == RescueTier.compost
                  ? 'This food is past the point where it is safe for people, so it has been offered to farmers for compost instead.'
                  : _firstOfferedTo != null
                      ? 'It has been offered to the best-matched NGO first. If they do not answer in time it passes to the next one, then opens to everyone nearby.'
                      : 'Your donation has been posted successfully and is now visible on the map and recipient dashboards.',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: 13.5,
                height: 1.5,
                color: AppColors.slate,
              ),
            ),
            const SizedBox(height: 18),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.mist,
                borderRadius: BorderRadius.circular(AppDimensions.radiusM),
              ),
              child: Column(
                children: [
                  _dialogFact(
                    Icons.photo_library_rounded,
                    '${_selectedImages.length} photo(s) uploaded',
                  ),
                  if (_latitude != null && _longitude != null) ...[
                    const SizedBox(height: 8),
                    _dialogFact(Icons.location_on_rounded, 'GPS coordinates saved'),
                  ],
                  if (_firstOfferedTo != null) ...[
                    const SizedBox(height: 8),
                    _dialogFact(
                      Icons.bolt_rounded,
                      _offerQueueLength > 1
                          ? 'Offered first to $_firstOfferedTo, then ${_offerQueueLength - 1} more'
                          : 'Offered first to $_firstOfferedTo',
                    ),
                  ],
                  if (_postedTier != null) ...[
                    const SizedBox(height: 8),
                    _dialogFact(
                      Icons.recycling_rounded,
                      _postedTier == RescueTier.compost
                          ? 'Rescue path: compost'
                          : 'Rescue path: people, then feed or compost',
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            GradientButton(
              label: 'Track donation',
              icon: Icons.route_rounded,
              gradient: AppColors.primaryGradient,
              glowColor: _role.mid,
              height: 50,
              onPressed: () {
                Navigator.pop(context);
                Navigator.pop(context);
                Navigator.pushNamed(context, '/donation-tracking');
              },
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.pop(context);
                },
                child: const Text('Back to dashboard'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dialogFact(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 17, color: _role.mid),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          // Visible Multi-Step Progress Indicator
          _buildStepHeader(),

          Expanded(
            child: Stack(
              children: [
                // Step Pages (kept mounted so the page position survives an
                // upload attempt)
                Positioned.fill(
                  child: IgnorePointer(
                    ignoring: _isUploading,
                    child: PageView(
                      controller: _pageController,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _buildStep1Details(),
                        _buildStep2PhotosAndCategory(),
                        _buildStep3LocationAndTime(),
                      ],
                    ),
                  ),
                ),
                Positioned.fill(
                  child: AnimatedSwitcher(
                    duration: AppDurations.medium,
                    child: _isUploading
                        ? KeyedSubtree(
                            key: const ValueKey('uploading'),
                            child: _buildUploadingScreen(),
                          )
                        : const SizedBox.shrink(key: ValueKey('form')),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: _isUploading ? null : _buildBottomNavigationBar(),
    );
  }

  // ─── STEP PROGRESS INDICATOR ────────────────────────────────────────────────
  Widget _buildStepHeader() {
    final step = _steps[_currentStep];
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return AppHeroHeader(
      gradient: _role.hero,
      showBack: true,
      eyebrow: 'Post donation · Step ${_currentStep + 1} of ${_steps.length}',
      title: step.title,
      subtitle: step.hint,
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
      bottom: AnimatedSize(
        duration: AppDurations.medium,
        curve: AppMotion.enter,
        alignment: Alignment.topCenter,
        child: keyboardOpen
            ? const SizedBox(width: double.infinity)
            : IgnorePointer(
                ignoring: _isUploading,
                child: _StepProgress(
                  current: _currentStep,
                  labels: [for (final s in _steps) s.short],
                  onTap: (stepIndex) {
                    if (stepIndex < _currentStep) {
                      _goToStep(stepIndex);
                    } else if (stepIndex == 1 && _validateStep1()) {
                      _goToStep(1);
                    } else if (stepIndex == 2 && _validateStep1()) {
                      _goToStep(2);
                    }
                  },
                ),
              ),
      ),
    );
  }

  // ─── STEP 1: DETAILS ────────────────────────────────────────────────────────
  Widget _buildStep1Details() {
    final isFoodCategory = _selectedCategory == 'Food' ||
        _selectedCategory == 'Raw Produce' ||
        _selectedCategory == 'Cooked Meals';

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FadeSlideIn(
            index: 0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(
                  title: 'Basic information',
                  subtitle: 'All three fields are required.',
                ),
                const SizedBox(height: 16),
                _buildTextField(
                  controller: _titleController,
                  label: 'Donation title *',
                  hint: 'e.g., 20 Packets Fresh Meals / 5kg Rice',
                  icon: Icons.title_rounded,
                ),
                const SizedBox(height: 16),
                _buildTextField(
                  controller: _descriptionController,
                  label: 'Description *',
                  hint: 'Provide details about the item condition, quantity, and packaging...',
                  icon: Icons.description_outlined,
                  maxLines: 3,
                ),
                const SizedBox(height: 16),
                _buildTextField(
                  controller: _quantityController,
                  label: 'Quantity *',
                  hint: 'e.g., 10 kg, 25 meals, 4 boxes',
                  icon: Icons.inventory_2_outlined,
                ),
              ],
            ),
          ),

          const SizedBox(height: 28),

          FadeSlideIn(
            index: 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(title: 'Category & condition'),
                const SizedBox(height: 14),
                _groupLabel('Category'),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _categories.map((cat) {
                    return AppFilterChip(
                      label: cat,
                      icon: _categoryIcons[cat],
                      color: _role.mid,
                      selected: _selectedCategory == cat,
                      onTap: () {
                        setState(() => _selectedCategory = cat);
                        _recalculateShelfLife();
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                _groupLabel('Condition'),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _conditions.map((cond) {
                    return AppFilterChip(
                      label: cond,
                      icon: _conditionIcons[cond],
                      color: _role.deep,
                      selected: _selectedCondition == cond,
                      onTap: () => setState(() => _selectedCondition = cond),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),

          // Dynamic AI Shelf-Life & Expiry Prediction Card
          AnimatedSize(
            duration: AppDurations.medium,
            curve: AppMotion.enter,
            alignment: Alignment.topCenter,
            child: (_shelfLifePrediction != null && isFoodCategory)
                ? Padding(
                    padding: const EdgeInsets.only(top: 28),
                    child: FadeSlideIn(
                      index: 2,
                      child: ShelfLifeForecastCard(
                        prediction: _shelfLifePrediction!,
                        selectedStorage: _storageCondition,
                        onStorageChanged: (newStorage) {
                          setState(() => _storageCondition = newStorage);
                          _recalculateShelfLife();
                        },
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),

          AnimatedSize(
            duration: AppDurations.medium,
            curve: AppMotion.enter,
            alignment: Alignment.topCenter,
            child: isFoodCategory
                ? Padding(
                    padding: const EdgeInsets.only(top: 28),
                    child: FadeSlideIn(
                      index: 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SectionHeader(
                            title: 'Food safety & dietary tags',
                            subtitle: 'Optional. Helps recipients serve it safely.',
                          ),
                          const SizedBox(height: 14),
                          _groupLabel('Dietary preference'),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _dietaryOptions.map((tag) {
                              final isSelected = _selectedDietaryTags.contains(tag);
                              return AppFilterChip(
                                label: tag,
                                icon: isSelected ? Icons.check_rounded : null,
                                color: _role.mid,
                                selected: isSelected,
                                onTap: () {
                                  final selected = !isSelected;
                                  setState(() {
                                    if (selected) {
                                      _selectedDietaryTags.add(tag);
                                    } else {
                                      _selectedDietaryTags.remove(tag);
                                    }
                                  });
                                },
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 20),
                          _groupLabel('Allergen warnings'),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _allergenOptions.map((tag) {
                              final isSelected = _selectedAllergenTags.contains(tag);
                              return AppFilterChip(
                                label: tag,
                                icon: isSelected ? Icons.warning_amber_rounded : null,
                                color: AppColors.warning,
                                selected: isSelected,
                                onTap: () {
                                  final selected = !isSelected;
                                  setState(() {
                                    if (selected) {
                                      _selectedAllergenTags.add(tag);
                                    } else {
                                      _selectedAllergenTags.remove(tag);
                                    }
                                  });
                                },
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  // ─── STEP 2: PHOTOS & MEDIA (DRAG-TO-REORDER & 1-TAP DELETE) ────────────────
  Widget _buildStep2PhotosAndCategory() {
    final canAdd = _selectedImages.length < 5 && !_isAnalyzingImage;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FadeSlideIn(
            index: 0,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const Expanded(
                  child: SectionHeader(
                    title: 'Donation photos',
                    subtitle: 'The first photo is your cover image.',
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${_selectedImages.length} / 5 photos',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.slate,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          FadeSlideIn(
            index: 1,
            child: AnimatedSize(
              duration: AppDurations.medium,
              curve: AppMotion.enter,
              alignment: Alignment.topCenter,
              child: _selectedImages.isEmpty
                  ? _buildPhotoDropZone()
                  : _buildPhotoStrip(canAdd),
            ),
          ),

          // AI Detection Result Panel
          AnimatedSize(
            duration: AppDurations.medium,
            curve: AppMotion.enter,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: AppDurations.medium,
              switchInCurve: AppMotion.enter,
              switchOutCurve: AppMotion.exit,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, if (current != null) current],
              ),
              child: _buildAnalysisPanel(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoDropZone() {
    return Pressable(
      onTap: _isAnalyzingImage ? null : _pickImages,
      pressedScale: 0.98,
      child: CustomPaint(
        foregroundPainter: _DashedBorderPainter(
          color: _role.mid.withValues(alpha: 0.55),
          radius: AppDimensions.radiusL,
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
          decoration: BoxDecoration(
            color: _role.pale.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(AppDimensions.radiusL),
          ),
          child: Column(
            children: [
              IconBadge(
                icon: Icons.add_a_photo_rounded,
                color: _role.mid,
                size: 56,
                background: Colors.white,
              ),
              const SizedBox(height: 16),
              Text(
                'Add photos',
                style: GoogleFonts.outfit(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Tap to use the camera or pick from your gallery',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  color: AppColors.slate,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Photos make your donation 4x more likely to be claimed!',
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.deepGreen,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPhotoStrip(bool canAdd) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Interactive Reorderable Strip of Photos
        SizedBox(
          height: 108,
          child: ReorderableListView.builder(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: _selectedImages.length,
            onReorder: _reorderImages,
            proxyDecorator: (child, index, animation) => Material(
              color: Colors.transparent,
              child: ScaleTransition(
                scale: Tween<double>(begin: 1, end: 1.05).animate(animation),
                child: child,
              ),
            ),
            itemBuilder: (context, index) {
              final imageFile = _selectedImages[index];
              final isCover = index == 0;

              return Padding(
                key: ValueKey(imageFile.path),
                padding: const EdgeInsets.only(right: 12),
                child: SizedBox(
                  width: 108,
                  height: 108,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Container(
                          foregroundDecoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(AppDimensions.radiusM),
                            border: Border.all(
                              color: isCover ? _role.mid : AppColors.border,
                              width: isCover ? 2 : 1,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(AppDimensions.radiusM),
                            child: Image.file(imageFile, fit: BoxFit.cover),
                          ),
                        ),
                      ),
                      if (isCover)
                        Positioned(
                          left: 7,
                          bottom: 7,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: AppColors.wheat,
                              borderRadius: BorderRadius.circular(AppDimensions.radiusRound),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.star_rounded, size: 12, color: AppColors.ink),
                                const SizedBox(width: 3),
                                Text(
                                  'Cover',
                                  style: GoogleFonts.inter(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink,
                                    height: 1.1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      // 1-Tap Delete Button
                      Positioned(
                        top: 0,
                        right: 0,
                        child: IconButton(
                          onPressed: () => _removeImage(index),
                          tooltip: 'Remove photo',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                          icon: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: AppColors.ink.withValues(alpha: 0.7),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.close_rounded, color: Colors.white, size: 16),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Hold and drag a photo to reorder.',
          style: GoogleFonts.inter(fontSize: 12, color: AppColors.slate),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: canAdd ? _pickImages : null,
            icon: const Icon(Icons.add_a_photo_rounded, size: 19),
            label: Text(
              _isAnalyzingImage
                  ? 'Analysing photo…'
                  : (_selectedImages.length >= 5 ? 'Maximum 5 photos added' : 'Add another photo'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAnalysisPanel() {
    if (_isAnalyzingImage) {
      return Padding(
        key: const ValueKey('analysing'),
        padding: const EdgeInsets.only(top: 20),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.mist,
            borderRadius: BorderRadius.circular(AppDimensions.radiusL),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: _role.mid),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Analysing photo on your device…',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Skeleton(width: 170, height: 16),
              const SizedBox(height: 12),
              const Skeleton(height: 12),
              const SizedBox(height: 8),
              const Skeleton(width: 120, height: 12),
            ],
          ),
        ),
      );
    }

    if (_aiResult == null && _freshnessResult == null) {
      if (!_photoAnalysed) {
        return const SizedBox(key: ValueKey('none'), width: double.infinity);
      }
      // The model looked and did not recognise anything: say so plainly
      // rather than leave the donor wondering whether it ran.
      return Padding(
        key: const ValueKey('unrecognised'),
        padding: const EdgeInsets.only(top: 20),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.mist,
            borderRadius: BorderRadius.circular(AppDimensions.radiusL),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.help_outline_rounded, size: 20, color: AppColors.slate),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Could not recognise this photo, so nothing was filled in. '
                  'Choose the category yourself.',
                  style: GoogleFonts.inter(
                    fontSize: 12.5,
                    color: AppColors.slate,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final confidence = (_aiResult?.confidence ?? _freshnessResult?.confidence ?? 0.0) * 100;
    final perishable = _aiResult?.isPerishable ?? true;
    final showFreshness = _freshnessResult != null && _freshnessResult!.isHighConfidence;
    final unsure = _aiResult != null && !_aiResult!.isConfident;
    // Food the freshness model cannot judge gets an explicit "not assessed".
    final freshnessNotAssessed = !showFreshness && perishable;

    return Padding(
      key: const ValueKey('results'),
      padding: const EdgeInsets.only(top: 20),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _role.pale,
          borderRadius: BorderRadius.circular(AppDimensions.radiusL),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconBadge(
                  icon: Icons.auto_awesome_rounded,
                  color: _role.mid,
                  size: 38,
                  background: Colors.white,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Photo analysis',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.outfit(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        'AI classification, on-device',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(fontSize: 11.5, color: AppColors.slate),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusPill(
                  label: unsure
                      ? 'Unsure · ${confidence.toStringAsFixed(0)}%'
                      : '${confidence.toStringAsFixed(0)}% confidence',
                  color: unsure ? AppColors.warning : _role.mid,
                  icon: unsure ? Icons.help_outline_rounded : Icons.insights_rounded,
                  dense: true,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              unsure ? 'POSSIBLY' : 'DETECTED ITEM',
              style: GoogleFonts.inter(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
                color: AppColors.mediumGray,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              _aiResult?.itemName ?? _freshnessResult?.fruitType ?? 'Food Item',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.outfit(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 12),
            _analysisFact(
              Icons.category_rounded,
              'Category',
              _aiResult?.category ?? 'Raw Produce',
            ),
            const SizedBox(height: 8),
            _analysisFact(
              perishable ? Icons.kitchen_rounded : Icons.inventory_2_rounded,
              'Type',
              perishable ? 'Perishable' : 'Non-perishable',
            ),
            const SizedBox(height: 8),
            _analysisFact(
              Icons.timer_outlined,
              'Est. shelf-life',
              _aiResult?.estimatedShelfLife ?? '3 - 5 days',
            ),

            // Model 2: Freshness / Spoilage Inspector
            if (showFreshness) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _freshnessResult!.isSpoiled
                      ? AppColors.errorPale
                      : Colors.white,
                  borderRadius: BorderRadius.circular(AppDimensions.radiusM),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _freshnessResult!.isSpoiled
                          ? Icons.warning_amber_rounded
                          : Icons.verified_rounded,
                      color: _freshnessResult!.isSpoiled
                          ? AppColors.error
                          : AppColors.success,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _freshnessResult!.statusTitle,
                            style: GoogleFonts.inter(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_freshnessResult!.statusDescription} (${(_freshnessResult!.confidence * 100).toStringAsFixed(1)}% confidence)',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: AppColors.slate,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (freshnessNotAssessed) ...[
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline_rounded, size: 16, color: AppColors.mediumGray),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Freshness not assessed. The visual check only covers '
                      '${FreshnessDetectorService.supportedItems}.',
                      style: GoogleFonts.inter(
                        fontSize: 12,
                        color: AppColors.slate,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (unsure) ...[
              const SizedBox(height: 10),
              Text(
                'This is a suggestion only. Your category was not changed.',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.warning,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _analysisFact(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.mediumGray),
        const SizedBox(width: 8),
        Text(label, style: GoogleFonts.inter(fontSize: 12.5, color: AppColors.slate)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
        ),
      ],
    );
  }

  // ─── STEP 3: PICKUP LOCATION & TIME ─────────────────────────────────────────
  Widget _buildStep3LocationAndTime() {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FadeSlideIn(
            index: 0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(
                  title: 'Pickup address & GPS',
                  subtitle: 'Auto-detect using GPS or type your full address with landmark.',
                ),
                const SizedBox(height: 16),

                // GPS Auto-detect
                AppCard(
                  shadow: false,
                  padding: const EdgeInsets.all(14),
                  onTap: _isGettingLocation ? null : _autoDetectLocation,
                  child: Row(
                    children: [
                      IconBadge(icon: Icons.my_location_rounded, color: _role.mid),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _isGettingLocation
                                  ? 'Detecting GPS location…'
                                  : 'Auto-detect current location',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Fills in the address from GPS',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.inter(fontSize: 12, color: AppColors.slate),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      AnimatedSwitcher(
                        duration: AppDurations.fast,
                        child: _isGettingLocation
                            ? SizedBox(
                                key: const ValueKey('busy'),
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: _role.mid,
                                ),
                              )
                            : const Icon(
                                Icons.chevron_right_rounded,
                                key: ValueKey('idle'),
                                color: AppColors.mediumGray,
                              ),
                      ),
                    ],
                  ),
                ),

                AnimatedSize(
                  duration: AppDurations.medium,
                  curve: AppMotion.enter,
                  alignment: Alignment.topLeft,
                  child: (_latitude != null && _longitude != null)
                      ? Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: StatusPill(
                              label:
                                  'GPS captured: ${_latitude!.toStringAsFixed(5)}, ${_longitude!.toStringAsFixed(5)}',
                              color: AppColors.success,
                              icon: Icons.check_circle_rounded,
                            ),
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),

                const SizedBox(height: 20),
                _buildTextField(
                  controller: _locationController,
                  label: 'Full address / landmark *',
                  hint: 'Street, Building, Flat / Unit, City, Pincode',
                  icon: Icons.map_outlined,
                  maxLines: 2,
                ),
                const SizedBox(height: 16),
                _buildTextField(
                  controller: _donorPhoneController,
                  label: 'Contact phone number *',
                  hint: '+91 98765 43210',
                  icon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                ),
              ],
            ),
          ),

          // Model 4: AI Proximity Match Engine
          AnimatedSize(
            duration: AppDurations.medium,
            curve: AppMotion.enter,
            alignment: Alignment.topCenter,
            child: _nearbyMatches.isNotEmpty
                ? Padding(
                    padding: const EdgeInsets.only(top: 28),
                    child: FadeSlideIn(
                      index: 1,
                      child: ProximityMatchedNgosCard(
                        matches: _nearbyMatches,
                        onSelectRecipient: (candidate) {
                          _showSnackbar('Selected ${candidate.name} for priority dispatch');
                        },
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),

          const SizedBox(height: 28),

          FadeSlideIn(
            index: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(title: 'Pickup timings & expiry'),
                const SizedBox(height: 16),

                // Expiry Date
                _buildDateTile(
                  label: 'Best before / expiry deadline',
                  value: _expiryDate == null
                      ? null
                      : 'Expires: ${_expiryDate!.day}/${_expiryDate!.month}/${_expiryDate!.year} ${_formatTime(_expiryDate!)}',
                  icon: Icons.timer_outlined,
                  onTap: () => _pickDateTime((val) => setState(() => _expiryDate = val)),
                  onClear: _expiryDate != null ? () => setState(() => _expiryDate = null) : null,
                ),

                // Prepared At (Optional for food)
                if (_selectedCategory == 'Food' || _selectedCategory == 'Cooked Meals') ...[
                  const SizedBox(height: 12),
                  _buildDateTile(
                    label: 'When was it prepared / cooked?',
                    value: _cookedAt == null
                        ? null
                        : 'Prepared: ${_cookedAt!.day}/${_cookedAt!.month} ${_formatTime(_cookedAt!)}',
                    icon: Icons.restaurant_outlined,
                    onTap: () => _pickDateTime((val) => setState(() => _cookedAt = val)),
                    onClear: _cookedAt != null ? () => setState(() => _cookedAt = null) : null,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── BOTTOM NAVIGATION BAR ──────────────────────────────────────────────────
  Widget _buildBottomNavigationBar() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.divider)),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: Row(
          children: [
            AnimatedSize(
              duration: AppDurations.medium,
              curve: AppMotion.enter,
              alignment: Alignment.centerLeft,
              child: _currentStep > 0
                  ? Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: OutlinedButton.icon(
                        onPressed: () => _goToStep(_currentStep - 1),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: const Text('Back'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 54),
                        ),
                      ),
                    )
                  : const SizedBox(height: 54),
            ),
            Expanded(
              child: GradientButton(
                label: _currentStep == 0
                    ? 'Next: Photos'
                    : _currentStep == 1
                        ? 'Next: Location'
                        : 'Post donation now',
                icon: _currentStep == 2
                    ? Icons.rocket_launch_rounded
                    : Icons.arrow_forward_rounded,
                trailingIcon: _currentStep != 2,
                loading: _isUploading,
                gradient: AppColors.primaryGradient,
                glowColor: _role.mid,
                onPressed: () {
                  if (_currentStep == 0) {
                    if (_validateStep1()) _goToStep(1);
                  } else if (_currentStep == 1) {
                    _goToStep(2);
                  } else {
                    _submitDonation();
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── HELPERS ────────────────────────────────────────────────────────────────
  Widget _groupLabel(String text) {
    return Text(
      text,
      style: GoogleFonts.inter(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.slate,
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          style: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: AppColors.ink,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintMaxLines: maxLines,
            prefixIcon: Icon(icon, size: 20),
          ),
        ),
      ],
    );
  }

  Widget _buildDateTile({
    required String label,
    required String? value,
    required IconData icon,
    required VoidCallback onTap,
    VoidCallback? onClear,
  }) {
    return AppCard(
      shadow: false,
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      onTap: onTap,
      child: Row(
        children: [
          IconBadge(icon: icon, color: _role.mid, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(fontSize: 12, color: AppColors.slate),
                ),
                const SizedBox(height: 2),
                Text(
                  value ?? 'Tap to set date and time',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    fontWeight: value == null ? FontWeight.w500 : FontWeight.w600,
                    color: value == null ? AppColors.faint : AppColors.ink,
                  ),
                ),
              ],
            ),
          ),
          if (onClear != null)
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.mediumGray),
              onPressed: onClear,
              tooltip: 'Clear',
              constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            )
          else
            const SizedBox(
              width: 44,
              height: 44,
              child: Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.mediumGray),
            ),
        ],
      ),
    );
  }

  Future<void> _pickDateTime(Function(DateTime) onPicked) async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date != null && mounted) {
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 4))),
      );
      if (time != null) {
        final combined = DateTime(date.year, date.month, date.day, time.hour, time.minute);
        onPicked(combined);
      }
    }
  }

  String _formatTime(DateTime dt) {
    final hour = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$hour:$min';
  }

  Widget _buildUploadingScreen() {
    return SizedBox.expand(
      child: ColoredBox(
        color: AppColors.background,
        child: Center(
          child: FadeSlideIn(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 88,
                    height: 88,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned.fill(
                          child: CircularProgressIndicator(
                            strokeWidth: 4,
                            strokeCap: StrokeCap.round,
                            color: _role.mid,
                            backgroundColor: _role.pale,
                          ),
                        ),
                        Icon(Icons.cloud_upload_rounded, color: _role.mid, size: 32),
                      ],
                    ),
                  ),
                  const SizedBox(height: 26),
                  Text(
                    'Posting your donation…',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.outfit(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Uploading photos and saving to live map...',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 13.5,
                      color: AppColors.slate,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── STEP PROGRESS (numbered nodes joined by an animated fill) ───────────────
class _StepProgress extends StatelessWidget {
  final int current;
  final List<String> labels;
  final ValueChanged<int> onTap;

  const _StepProgress({
    required this.current,
    required this.labels,
    required this.onTap,
  });

  static const double _nodeWidth = 64;
  static const double _dot = 32;
  static const RolePalette _role = RolePalette.donor;

  @override
  Widget build(BuildContext context) {
    final idle = Color.alphaBlend(Colors.white.withValues(alpha: 0.14), _role.deep);

    return SizedBox(
      height: 54,
      child: Stack(
        children: [
          // Connecting track, filled up to the current step.
          Positioned(
            left: _nodeWidth / 2,
            right: _nodeWidth / 2,
            top: _dot / 2 - 1.5,
            child: Row(
              children: [
                for (var i = 0; i < labels.length - 1; i++)
                  Expanded(child: _buildSegment(current > i)),
              ],
            ),
          ),
          Positioned.fill(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < labels.length; i++) _buildNode(i, idle),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSegment(bool filled) {
    return SizedBox(
      height: 3,
      child: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(color: Colors.white.withValues(alpha: 0.2)),
          ),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: filled ? 1 : 0),
            duration: const Duration(milliseconds: 350),
            curve: AppMotion.enter,
            builder: (context, value, _) => FractionallySizedBox(
              widthFactor: value,
              heightFactor: 1,
              child: ColoredBox(color: _role.bright),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNode(int index, Color idle) {
    final isCurrent = current == index;
    final isCompleted = current > index;

    return Semantics(
      button: true,
      selected: isCurrent,
      label: 'Step ${index + 1}: ${labels[index]}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(index),
        child: SizedBox(
          width: _nodeWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: AppDurations.medium,
                curve: AppMotion.enter,
                width: _dot,
                height: _dot,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isCompleted
                      ? _role.bright
                      : isCurrent
                          ? Colors.white
                          : idle,
                  border: Border.all(
                    color: isCompleted
                        ? _role.bright
                        : isCurrent
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.3),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.white.withValues(alpha: isCurrent ? 0.22 : 0),
                      spreadRadius: isCurrent ? 4 : 0,
                    ),
                  ],
                ),
                child: AnimatedSwitcher(
                  duration: AppDurations.fast,
                  transitionBuilder: (child, animation) =>
                      ScaleTransition(scale: animation, child: child),
                  child: isCompleted
                      ? Icon(
                          Icons.check_rounded,
                          key: const ValueKey('done'),
                          color: _role.deep,
                          size: 18,
                        )
                      : Text(
                          '${index + 1}',
                          key: const ValueKey('number'),
                          style: GoogleFonts.outfit(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            height: 1,
                            color: isCurrent
                                ? _role.deep
                                : Colors.white.withValues(alpha: 0.75),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                labels[index],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: GoogleFonts.inter(
                  fontSize: 11.5,
                  fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                  height: 1.2,
                  color: Colors.white.withValues(alpha: isCurrent ? 1 : 0.7),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dashed rounded outline for the empty photo drop zone.
class _DashedBorderPainter extends CustomPainter {
  final Color color;
  final double radius;

  const _DashedBorderPainter({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.75),
          Radius.circular(radius),
        ),
      );
    const dash = 7.0;
    const gap = 6.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + dash), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
