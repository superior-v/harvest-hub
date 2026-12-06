import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:harvest/core/services/dispatch_engine.dart';
import 'package:harvest/core/services/proximity_matching_service.dart';

/// Result of answering a rescue offer.
enum OfferOutcome {
  accepted,
  passed,

  /// The offer had already moved on (timed out, taken, or withdrawn).
  noLongerYours,

  /// Firestore refused the write, most likely security rules.
  denied,
  failed,
}

/// Firestore side of priority dispatch: turning ranked matches into a queue,
/// answering offers, and recording every outcome.
///
/// Outcomes are written to `dispatch_events` with the exact model inputs, so
/// the dispatch model (currently trained on simulated scenarios) can be
/// retrained on what really happened.
class DispatchService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _donations => _db.collection('donations');
  CollectionReference<Map<String, dynamic>> get _users => _db.collection('users');
  CollectionReference<Map<String, dynamic>> get _events => _db.collection('dispatch_events');

  /// Ranked matches → queue of real NGOs that can get there in time.
  static List<DispatchCandidate> queueFrom(List<ProximityMatchResult> matches) {
    return matches
        .where((m) => !m.recipient.isBenchmark && m.reachesInTime)
        .map((m) => DispatchCandidate(
              recipientId: m.recipient.id,
              name: m.recipient.name,
              score: m.matchScore,
              etaMinutes: m.estimatedEtaMinutes,
              distanceKm: m.distanceKm,
              features: m.features,
            ))
        .toList();
  }

  /// Accepts the offer currently held by [recipientId]. Reserves the donation
  /// and creates an already-approved request so it shows up in both parties'
  /// request lists like any other pickup.
  Future<OfferOutcome> acceptOffer({
    required String donationId,
    required String recipientId,
    required String recipientName,
    String? recipientEmail,
  }) async {
    DispatchCandidate? mine;
    int respondedInSec = 0;

    try {
      final outcome = await _db.runTransaction<OfferOutcome>((tx) async {
        final ref = _donations.doc(donationId);
        final snap = await tx.get(ref);
        final data = snap.data();
        if (data == null) return OfferOutcome.noLongerYours;

        final now = DateTime.now();
        final state = DispatchEngine.stateOf(data, now: now);
        if (data['status'] != 'available' || !state.isOfferedTo(recipientId)) {
          return OfferOutcome.noLongerYours;
        }
        mine = state.current;
        respondedInSec =
            state.windowSeconds - state.remaining(now).inSeconds.clamp(0, state.windowSeconds);

        tx.update(ref, {
          'status': 'reserved',
          'dispatch.acceptedBy': recipientId,
          'dispatch.acceptedByName': recipientName,
          'dispatch.acceptedAt': FieldValue.serverTimestamp(),
          'requestCount': FieldValue.increment(1),
          'updatedAt': FieldValue.serverTimestamp(),
        });

        tx.set(_db.collection('requests').doc(), {
          'recipientId': recipientId,
          'recipientName': recipientName,
          'recipientEmail': recipientEmail ?? '',
          'donorId': data['donorId'] ?? '',
          'donorName': data['donorName'] ?? '',
          'donationId': donationId,
          'donationTitle': data['title'] ?? '',
          'donationCategory': data['category'] ?? 'Other',
          'pickupAddress': data['location'] ?? '',
          'message': 'Accepted via priority dispatch',
          'status': 'approved',
          'viaDispatch': true,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
          'responseDate': FieldValue.serverTimestamp(),
          'isActive': true,
        });

        return OfferOutcome.accepted;
      });

      if (outcome == OfferOutcome.accepted) {
        await _record(
          donationId: donationId,
          recipientId: recipientId,
          outcome: 'accepted',
          candidate: mine,
          respondedInSec: respondedInSec,
          accepted: true,
        );
      }
      return outcome;
    } on FirebaseException catch (e) {
      debugPrint('DispatchService.acceptOffer: ${e.code} ${e.message}');
      return e.code == 'permission-denied' ? OfferOutcome.denied : OfferOutcome.failed;
    } catch (e) {
      debugPrint('DispatchService.acceptOffer: $e');
      return OfferOutcome.failed;
    }
  }

  /// Passes on the offer, handing it straight to the next NGO in the queue
  /// instead of making the food wait out the timer.
  Future<OfferOutcome> passOffer({
    required String donationId,
    required String recipientId,
  }) async {
    DispatchCandidate? mine;
    int respondedInSec = 0;

    try {
      final outcome = await _db.runTransaction<OfferOutcome>((tx) async {
        final ref = _donations.doc(donationId);
        final snap = await tx.get(ref);
        final data = snap.data();
        if (data == null) return OfferOutcome.noLongerYours;

        final now = DateTime.now();
        final state = DispatchEngine.stateOf(data, now: now);
        if (!state.isOfferedTo(recipientId)) return OfferOutcome.noLongerYours;
        mine = state.current;
        respondedInSec =
            state.windowSeconds - state.remaining(now).inSeconds.clamp(0, state.windowSeconds);

        tx.update(ref, {
          'dispatch.offerIndex': state.index + 1,
          'dispatch.offerStartedAt': Timestamp.fromDate(now),
          'dispatch.declinedBy': FieldValue.arrayUnion([recipientId]),
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return OfferOutcome.passed;
      });

      if (outcome == OfferOutcome.passed) {
        await _record(
          donationId: donationId,
          recipientId: recipientId,
          outcome: 'passed',
          candidate: mine,
          respondedInSec: respondedInSec,
          accepted: false,
        );
      }
      return outcome;
    } on FirebaseException catch (e) {
      debugPrint('DispatchService.passOffer: ${e.code} ${e.message}');
      return e.code == 'permission-denied' ? OfferOutcome.denied : OfferOutcome.failed;
    } catch (e) {
      debugPrint('DispatchService.passOffer: $e');
      return OfferOutcome.failed;
    }
  }

  /// Called by an NGO's own app when an offer it was showing ran out
  /// unanswered. Only counted when the offer was actually on screen, so an
  /// NGO is not marked down for offers it never saw.
  Future<void> recordTimedOut({
    required String donationId,
    required String recipientId,
    DispatchCandidate? candidate,
  }) =>
      _record(
        donationId: donationId,
        recipientId: recipientId,
        outcome: 'timed_out',
        candidate: candidate,
        respondedInSec: null,
        accepted: false,
      );

  Future<void> _record({
    required String donationId,
    required String recipientId,
    required String outcome,
    required DispatchCandidate? candidate,
    required int? respondedInSec,
    required bool accepted,
  }) async {
    // Neither write may break the user-facing action, so both are best-effort.
    try {
      await _events.add({
        'donationId': donationId,
        'recipientId': recipientId,
        'outcome': outcome,
        'respondedInSec': respondedInSec,
        'score': candidate?.score,
        'features': candidate?.features ?? const {},
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('DispatchService: could not log event ($e)');
    }
    try {
      await _users.doc(recipientId).set({
        'dispatchOffers': FieldValue.increment(1),
        if (accepted) 'dispatchAccepts': FieldValue.increment(1),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('DispatchService: could not update reliability ($e)');
    }
  }

  /// Stores an NGO's position so the matcher can include it in dispatch.
  /// Without coordinates on the user document an NGO is never offered food.
  Future<void> saveRecipientLocation(String uid, double lat, double lng) async {
    try {
      await _users.doc(uid).set({
        'latitude': lat,
        'longitude': lng,
        'locationUpdatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('DispatchService: could not save location ($e)');
    }
  }
}
