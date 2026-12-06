import 'package:cloud_firestore/cloud_firestore.dart';

/// One NGO in a donation's dispatch queue.
class DispatchCandidate {
  final String recipientId;
  final String name;
  final double score; // 0–100 priority from the matching model
  final int etaMinutes;
  final double distanceKm;

  /// Model inputs/outputs kept with the offer so every accept, pass or
  /// time-out can be logged as a training example for the dispatch model.
  final Map<String, dynamic> features;

  const DispatchCandidate({
    required this.recipientId,
    required this.name,
    required this.score,
    required this.etaMinutes,
    required this.distanceKm,
    this.features = const {},
  });

  Map<String, dynamic> toMap() => {
        'recipientId': recipientId,
        'name': name,
        'score': score,
        'etaMinutes': etaMinutes,
        'distanceKm': double.parse(distanceKm.toStringAsFixed(2)),
        'features': features,
      };

  factory DispatchCandidate.fromMap(Map<dynamic, dynamic> m) => DispatchCandidate(
        recipientId: (m['recipientId'] ?? '').toString(),
        name: (m['name'] ?? 'Recipient').toString(),
        score: (m['score'] as num?)?.toDouble() ?? 0,
        etaMinutes: (m['etaMinutes'] as num?)?.toInt() ?? 0,
        distanceKm: (m['distanceKm'] as num?)?.toDouble() ?? 0,
        features: Map<String, dynamic>.from((m['features'] as Map?) ?? const {}),
      );
}

enum DispatchPhase {
  /// The donation has no dispatch queue (non-urgent, or no NGO in range).
  none,

  /// One NGO holds an exclusive, timed offer.
  offering,

  /// Every NGO in the queue passed or timed out; anyone may request it.
  open,

  /// An NGO accepted the offer.
  accepted,
}

/// Where a donation's dispatch stands at a given moment.
class DispatchState {
  final DispatchPhase phase;

  /// Position in the queue of the NGO currently holding the offer.
  final int index;
  final DispatchCandidate? current;
  final DateTime? offerEndsAt;
  final int windowSeconds;
  final List<DispatchCandidate> queue;
  final String? acceptedByName;

  const DispatchState({
    required this.phase,
    this.index = 0,
    this.current,
    this.offerEndsAt,
    this.windowSeconds = 0,
    this.queue = const [],
    this.acceptedByName,
  });

  static const DispatchState none = DispatchState(phase: DispatchPhase.none);

  bool isOfferedTo(String? uid) =>
      phase == DispatchPhase.offering && uid != null && current?.recipientId == uid;

  Duration remaining(DateTime now) {
    if (offerEndsAt == null) return Duration.zero;
    final d = offerEndsAt!.difference(now);
    return d.isNegative ? Duration.zero : d;
  }
}

/// The dispatch state machine.
///
/// The queue and the moment the current offer started are stored on the
/// donation. Which NGO holds the offer *right now* is then pure arithmetic on
/// the clock, so the offer passes to the next NGO on every device at the same
/// moment with no server timer. A pass or an accept is the only write.
class DispatchEngine {
  DispatchEngine._();

  /// How many NGOs get an exclusive offer before the donation opens to all.
  static const int maxQueue = 3;

  /// Food with less than this many safe hours left is dispatched.
  /// Longer-lived items go straight to the open board.
  static const double dispatchBelowHours = 12;

  /// Seconds an NGO has to answer. Shorter when the clock is tighter, using
  /// the urgency tiers from the dispatch model's metadata.
  static int windowSecondsFor(double safeHours) {
    if (safeHours < 2) return 120; // CRITICAL
    if (safeHours < 3) return 180; // URGENT
    return 300; // STANDARD
  }

  /// Builds the `dispatch` map stored on a new donation, or null when the
  /// donation should not be dispatched.
  static Map<String, dynamic>? build({
    required List<DispatchCandidate> ranked,
    required double safeHours,
    required DateTime now,
  }) {
    if (safeHours <= 0 || safeHours >= dispatchBelowHours) return null;
    final queue = ranked.take(maxQueue).toList();
    if (queue.isEmpty) return null;
    return {
      'queue': queue.map((c) => c.toMap()).toList(),
      'queueIds': queue.map((c) => c.recipientId).toList(),
      'windowSec': windowSecondsFor(safeHours),
      'offerIndex': 0,
      'offerStartedAt': Timestamp.fromDate(now),
      'declinedBy': <String>[],
      'acceptedBy': null,
      'acceptedByName': null,
    };
  }

  static DispatchState stateOf(Map<String, dynamic> donation, {DateTime? now}) {
    final raw = donation['dispatch'];
    if (raw is! Map) return DispatchState.none;

    final queue = ((raw['queue'] as List?) ?? const [])
        .whereType<Map>()
        .map(DispatchCandidate.fromMap)
        .toList();
    if (queue.isEmpty) return DispatchState.none;

    final windowSec = (raw['windowSec'] as num?)?.toInt() ?? 300;

    final acceptedBy = raw['acceptedBy'];
    if (acceptedBy is String && acceptedBy.isNotEmpty) {
      final i = queue.indexWhere((c) => c.recipientId == acceptedBy);
      return DispatchState(
        phase: DispatchPhase.accepted,
        index: i < 0 ? 0 : i,
        current: i < 0 ? null : queue[i],
        windowSeconds: windowSec,
        queue: queue,
        acceptedByName: raw['acceptedByName'] as String?,
      );
    }

    // Once the donation is no longer available there is nothing to offer.
    final status = donation['status'];
    if (status != null && status != 'available') {
      return DispatchState(phase: DispatchPhase.open, queue: queue, windowSeconds: windowSec);
    }

    final startedRaw = raw['offerStartedAt'];
    final started = startedRaw is Timestamp
        ? startedRaw.toDate()
        : (startedRaw is DateTime ? startedRaw : null);
    if (started == null) {
      return DispatchState(phase: DispatchPhase.open, queue: queue, windowSeconds: windowSec);
    }

    final t = now ?? DateTime.now();
    final baseIndex = (raw['offerIndex'] as num?)?.toInt() ?? 0;
    final elapsedSec = t.difference(started).inSeconds;
    final passedWindows = elapsedSec <= 0 ? 0 : elapsedSec ~/ windowSec;
    final index = baseIndex + passedWindows;

    if (index >= queue.length) {
      return DispatchState(
        phase: DispatchPhase.open,
        index: queue.length,
        queue: queue,
        windowSeconds: windowSec,
      );
    }

    return DispatchState(
      phase: DispatchPhase.offering,
      index: index,
      current: queue[index],
      offerEndsAt: started.add(Duration(seconds: windowSec * (passedWindows + 1))),
      windowSeconds: windowSec,
      queue: queue,
    );
  }

  /// Whether a browsing NGO may see and request this donation on the board.
  /// While an exclusive offer is running, only the NGO holding it can.
  static bool onOpenBoardFor(Map<String, dynamic> donation, String? uid, {DateTime? now}) {
    final s = stateOf(donation, now: now);
    if (s.phase != DispatchPhase.offering) return true;
    return s.isOfferedTo(uid);
  }

  /// First whole number in a free-text quantity ("20 packets" → 20).
  static int? parsePortions(String? quantity) {
    final m = RegExp(r'\d+').firstMatch(quantity ?? '');
    if (m == null) return null;
    final n = int.tryParse(m.group(0)!);
    return (n == null || n <= 0) ? null : n;
  }
}
