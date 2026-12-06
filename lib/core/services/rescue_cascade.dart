import 'package:cloud_firestore/cloud_firestore.dart';

/// Who a food donation is currently meant for.
///
/// Food moves down these tiers on its own as time passes, so nothing that is
/// posted simply "expires":
///
///   people  →  animal feed  →  compost  →  closed
enum RescueTier { people, animalFeed, compost, closed }

extension RescueTierText on RescueTier {
  String get label {
    switch (this) {
      case RescueTier.people:
        return 'For people';
      case RescueTier.animalFeed:
        return 'Animal feed';
      case RescueTier.compost:
        return 'Compost';
      case RescueTier.closed:
        return 'Closed';
    }
  }

  /// Stored in Firestore.
  String get key {
    switch (this) {
      case RescueTier.people:
        return 'people';
      case RescueTier.animalFeed:
        return 'animal_feed';
      case RescueTier.compost:
        return 'compost';
      case RescueTier.closed:
        return 'closed';
    }
  }

  static RescueTier fromKey(String? key) {
    switch (key) {
      case 'animal_feed':
        return RescueTier.animalFeed;
      case 'compost':
        return RescueTier.compost;
      case 'closed':
        return RescueTier.closed;
      default:
        return RescueTier.people;
    }
  }
}

/// The timetable for one donation: when each tier ends.
class RescuePlan {
  /// Safe for people until this moment.
  final DateTime safeUntil;

  /// Offered as animal feed until this moment. Null when the item skips the
  /// feed tier (cooked food with meat or seafood, or anything visibly spoiled).
  final DateTime? feedUntil;

  /// Offered for composting until this moment; after that the listing closes.
  final DateTime compostUntil;

  const RescuePlan({
    required this.safeUntil,
    required this.feedUntil,
    required this.compostUntil,
  });

  RescueTier tierAt(DateTime now) {
    if (now.isBefore(safeUntil)) return RescueTier.people;
    if (feedUntil != null && now.isBefore(feedUntil!)) return RescueTier.animalFeed;
    if (now.isBefore(compostUntil)) return RescueTier.compost;
    return RescueTier.closed;
  }

  /// When the tier that is active at [now] hands over to the next one.
  DateTime? currentTierEndsAt(DateTime now) {
    switch (tierAt(now)) {
      case RescueTier.people:
        return safeUntil;
      case RescueTier.animalFeed:
        return feedUntil;
      case RescueTier.compost:
        return compostUntil;
      case RescueTier.closed:
        return null;
    }
  }

  /// The tiers this item will pass through, in order.
  List<RescueTier> get path => [
        RescueTier.people,
        if (feedUntil != null) RescueTier.animalFeed,
        RescueTier.compost,
      ];

  Map<String, dynamic> toFirestore() => {
        'safeUntil': Timestamp.fromDate(safeUntil),
        'feedUntil': feedUntil != null ? Timestamp.fromDate(feedUntil!) : null,
        'compostUntil': Timestamp.fromDate(compostUntil),
      };
}

/// Rules for the rescue cascade. Everything here is derived from timestamps
/// stored on the donation, so tiers change on every device at the same moment
/// without a server job having to rewrite the document.
class RescueCascade {
  RescueCascade._();

  /// Categories the cascade applies to.
  static const Set<String> foodCategories = {'food', 'raw produce', 'cooked meals'};

  /// Categories that were always meant for farmers.
  static const Set<String> farmerCategories = {'organic waste', 'manure', 'seeds'};

  static bool isFood(String? category) =>
      foodCategories.contains((category ?? '').toLowerCase().trim());

  static bool isFarmerCategory(String? category) =>
      farmerCategories.contains((category ?? '').toLowerCase().trim());

  /// Builds the timetable for a new food donation.
  ///
  /// * Raw produce: 48 h as feed, then 72 h for compost.
  /// * Cooked or general food: 6 h as feed, then 48 h for compost.
  /// * Cooked food containing meat or seafood skips the feed tier.
  /// * Visibly spoiled food skips people and feed entirely.
  static RescuePlan? plan({
    required String category,
    required DateTime safeUntil,
    List<String> dietaryTags = const [],
    List<String> allergenTags = const [],
    bool spoiled = false,
    DateTime? now,
  }) {
    if (!isFood(category)) return null;
    final start = now ?? DateTime.now();
    final cat = category.toLowerCase().trim();
    final isProduce = cat == 'raw produce';

    // Spoiled food is never offered to people: its people-window is empty.
    final peopleEnd = spoiled ? start : safeUntil;

    final tags = [...dietaryTags, ...allergenTags].map((t) => t.toLowerCase());
    final hasAnimalProduct =
        tags.any((t) => t.contains('non-veg') || t.contains('seafood'));
    final feedAllowed = !spoiled && (isProduce || !hasAnimalProduct);

    final feedWindow = isProduce ? const Duration(hours: 48) : const Duration(hours: 6);
    final compostWindow = isProduce ? const Duration(hours: 72) : const Duration(hours: 48);

    final feedEnd = feedAllowed ? peopleEnd.add(feedWindow) : null;
    final compostEnd = (feedEnd ?? peopleEnd).add(compostWindow);

    return RescuePlan(
      safeUntil: peopleEnd,
      feedUntil: feedEnd,
      compostUntil: compostEnd,
    );
  }

  static DateTime? _date(dynamic v) {
    if (v is Timestamp) return v.toDate();
    if (v is DateTime) return v;
    return null;
  }

  /// Reads the timetable from a donation document. Donations posted before
  /// the cascade existed have no `rescue` map; for those the plan is rebuilt
  /// from their expiry / pickup deadline so they join the cascade too.
  static RescuePlan? planOf(Map<String, dynamic> donation) {
    final category = donation['category'] as String?;
    if (!isFood(category)) return null;

    final rescue = donation['rescue'];
    if (rescue is Map) {
      final safe = _date(rescue['safeUntil']);
      final compost = _date(rescue['compostUntil']);
      if (safe != null && compost != null) {
        return RescuePlan(
          safeUntil: safe,
          feedUntil: _date(rescue['feedUntil']),
          compostUntil: compost,
        );
      }
    }

    final legacySafe = _date(donation['expiryDate']) ?? _date(donation['pickupDeadline']);
    if (legacySafe == null) return null;
    return plan(
      category: category!,
      safeUntil: legacySafe,
      dietaryTags: List<String>.from(donation['dietaryTags'] ?? const []),
      allergenTags: List<String>.from(donation['allergenTags'] ?? const []),
      now: legacySafe,
    );
  }

  /// Current tier of a donation, or null when the cascade does not apply
  /// (non-food items, or food with no deadline recorded).
  static RescueTier? tierOf(Map<String, dynamic> donation, {DateTime? now}) =>
      planOf(donation)?.tierAt(now ?? DateTime.now());

  /// Whether a browsing user should see this donation.
  ///
  /// NGOs see non-food items and food that is still safe for people.
  /// Farmers see the farmer categories plus food that has moved on to the
  /// animal-feed or compost tier.
  static bool visibleTo(
    Map<String, dynamic> donation, {
    required bool isFarmer,
    DateTime? now,
  }) {
    final category = donation['category'] as String?;
    final tier = tierOf(donation, now: now);

    if (isFarmer) {
      if (isFarmerCategory(category)) return true;
      return tier == RescueTier.animalFeed || tier == RescueTier.compost;
    }

    if (isFarmerCategory(category)) return false;
    if (tier == null) return true; // not part of the cascade
    return tier == RescueTier.people;
  }
}
