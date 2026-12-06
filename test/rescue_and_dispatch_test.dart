import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harvest/core/services/dispatch_engine.dart';
import 'package:harvest/core/services/rescue_cascade.dart';

void main() {
  final t0 = DateTime(2026, 1, 10, 12, 0);

  group('RescueCascade', () {
    test('cooked vegetarian food goes people -> feed -> compost -> closed', () {
      final plan = RescueCascade.plan(
        category: 'Cooked Meals',
        safeUntil: t0.add(const Duration(hours: 2)),
        dietaryTags: const ['Vegetarian'],
        now: t0,
      )!;

      expect(plan.tierAt(t0), RescueTier.people);
      expect(plan.tierAt(t0.add(const Duration(hours: 2))), RescueTier.animalFeed);
      expect(plan.tierAt(t0.add(const Duration(hours: 7, minutes: 59))), RescueTier.animalFeed);
      expect(plan.tierAt(t0.add(const Duration(hours: 8))), RescueTier.compost);
      expect(plan.tierAt(t0.add(const Duration(hours: 56))), RescueTier.closed);
      expect(plan.path, [RescueTier.people, RescueTier.animalFeed, RescueTier.compost]);
    });

    test('cooked food with meat skips the animal-feed tier', () {
      final plan = RescueCascade.plan(
        category: 'Cooked Meals',
        safeUntil: t0.add(const Duration(hours: 2)),
        dietaryTags: const ['Non-Veg'],
        now: t0,
      )!;

      expect(plan.feedUntil, isNull);
      expect(plan.tierAt(t0.add(const Duration(hours: 3))), RescueTier.compost);
      expect(plan.path, [RescueTier.people, RescueTier.compost]);
    });

    test('seafood allergen tag also skips feed', () {
      final plan = RescueCascade.plan(
        category: 'Food',
        safeUntil: t0.add(const Duration(hours: 1)),
        allergenTags: const ['Contains Seafood'],
        now: t0,
      )!;
      expect(plan.feedUntil, isNull);
    });

    test('raw produce with a Non-Veg tag is still allowed as feed', () {
      final plan = RescueCascade.plan(
        category: 'Raw Produce',
        safeUntil: t0.add(const Duration(hours: 24)),
        dietaryTags: const ['Non-Veg'],
        now: t0,
      )!;
      expect(plan.feedUntil, t0.add(const Duration(hours: 72)));
    });

    test('spoiled food is never offered to people or as feed', () {
      final plan = RescueCascade.plan(
        category: 'Raw Produce',
        safeUntil: t0.add(const Duration(hours: 24)),
        spoiled: true,
        now: t0,
      )!;

      expect(plan.tierAt(t0), RescueTier.compost);
      expect(plan.feedUntil, isNull);
    });

    test('non-food items are not part of the cascade', () {
      expect(
        RescueCascade.plan(category: 'Clothes', safeUntil: t0, now: t0),
        isNull,
      );
      expect(RescueCascade.tierOf({'category': 'Books'}, now: t0), isNull);
    });

    test('plan round-trips through Firestore fields', () {
      final plan = RescueCascade.plan(
        category: 'Raw Produce',
        safeUntil: t0.add(const Duration(hours: 10)),
        now: t0,
      )!;
      final doc = {'category': 'Raw Produce', 'rescue': plan.toFirestore()};
      final read = RescueCascade.planOf(doc)!;

      expect(read.safeUntil, plan.safeUntil);
      expect(read.feedUntil, plan.feedUntil);
      expect(read.compostUntil, plan.compostUntil);
    });

    test('donations posted before the cascade use their expiry date', () {
      final legacy = {
        'category': 'Food',
        'expiryDate': Timestamp.fromDate(t0.add(const Duration(hours: 1))),
      };
      expect(RescueCascade.tierOf(legacy, now: t0), RescueTier.people);
      expect(
        RescueCascade.tierOf(legacy, now: t0.add(const Duration(hours: 2))),
        RescueTier.animalFeed,
      );
    });

    test('food with no deadline at all stays outside the cascade', () {
      expect(RescueCascade.tierOf({'category': 'Food'}, now: t0), isNull);
    });

    group('visibility', () {
      Map<String, dynamic> food(Duration safeFor) => {
            'category': 'Cooked Meals',
            'rescue': RescueCascade.plan(
              category: 'Cooked Meals',
              safeUntil: t0.add(safeFor),
              now: t0,
            )!
                .toFirestore(),
          };

      test('NGOs see food that is safe for people, farmers do not', () {
        final d = food(const Duration(hours: 2));
        expect(RescueCascade.visibleTo(d, isFarmer: false, now: t0), isTrue);
        expect(RescueCascade.visibleTo(d, isFarmer: true, now: t0), isFalse);
      });

      test('once past the safe window it flips to farmers', () {
        final d = food(const Duration(hours: 2));
        final later = t0.add(const Duration(hours: 3));
        expect(RescueCascade.visibleTo(d, isFarmer: false, now: later), isFalse);
        expect(RescueCascade.visibleTo(d, isFarmer: true, now: later), isTrue);
      });

      test('closed listings are hidden from everyone', () {
        final d = food(const Duration(hours: 2));
        final muchLater = t0.add(const Duration(days: 10));
        expect(RescueCascade.visibleTo(d, isFarmer: false, now: muchLater), isFalse);
        expect(RescueCascade.visibleTo(d, isFarmer: true, now: muchLater), isFalse);
      });

      test('farmer categories and ordinary goods keep their audiences', () {
        expect(RescueCascade.visibleTo({'category': 'Manure'}, isFarmer: true, now: t0), isTrue);
        expect(RescueCascade.visibleTo({'category': 'Manure'}, isFarmer: false, now: t0), isFalse);
        expect(RescueCascade.visibleTo({'category': 'Clothes'}, isFarmer: false, now: t0), isTrue);
        expect(RescueCascade.visibleTo({'category': 'Clothes'}, isFarmer: true, now: t0), isFalse);
      });
    });
  });

  group('DispatchEngine', () {
    List<DispatchCandidate> ngos(int n) => [
          for (var i = 0; i < n; i++)
            DispatchCandidate(
              recipientId: 'ngo$i',
              name: 'NGO $i',
              score: 90.0 - i,
              etaMinutes: 10 + i,
              distanceKm: 1.0 + i,
            ),
        ];

    Map<String, dynamic> donation({double safeHours = 1.5, int count = 3}) => {
          'status': 'available',
          'dispatch': DispatchEngine.build(ranked: ngos(count), safeHours: safeHours, now: t0),
        };

    test('answer window tightens as the food gets closer to unsafe', () {
      expect(DispatchEngine.windowSecondsFor(1.0), 120);
      expect(DispatchEngine.windowSecondsFor(2.5), 180);
      expect(DispatchEngine.windowSecondsFor(6.0), 300);
    });

    test('long-lived food and empty queues are not dispatched', () {
      expect(DispatchEngine.build(ranked: ngos(3), safeHours: 40, now: t0), isNull);
      expect(DispatchEngine.build(ranked: const [], safeHours: 1, now: t0), isNull);
      expect(DispatchEngine.build(ranked: ngos(3), safeHours: 0, now: t0), isNull);
    });

    test('queue is capped at three NGOs', () {
      final d = DispatchEngine.build(ranked: ngos(6), safeHours: 1, now: t0)!;
      expect((d['queue'] as List).length, 3);
      expect(d['queueIds'], ['ngo0', 'ngo1', 'ngo2']);
    });

    test('the best match holds the offer first', () {
      final s = DispatchEngine.stateOf(donation(), now: t0.add(const Duration(seconds: 5)));
      expect(s.phase, DispatchPhase.offering);
      expect(s.current!.recipientId, 'ngo0');
      expect(s.isOfferedTo('ngo0'), isTrue);
      expect(s.isOfferedTo('ngo1'), isFalse);
      expect(s.remaining(t0.add(const Duration(seconds: 5))).inSeconds, 115);
    });

    test('an unanswered offer passes to the next NGO on the clock alone', () {
      final d = donation(); // 120 s windows
      final second = DispatchEngine.stateOf(d, now: t0.add(const Duration(seconds: 121)));
      expect(second.current!.recipientId, 'ngo1');
      expect(second.index, 1);

      final third = DispatchEngine.stateOf(d, now: t0.add(const Duration(seconds: 250)));
      expect(third.current!.recipientId, 'ngo2');
    });

    test('after every NGO times out the donation opens to all', () {
      final s = DispatchEngine.stateOf(donation(), now: t0.add(const Duration(seconds: 361)));
      expect(s.phase, DispatchPhase.open);
      expect(s.current, isNull);
    });

    test('a pass hands over immediately and restarts the timer', () {
      final d = donation();
      final passedAt = t0.add(const Duration(seconds: 20));
      // What DispatchService.passOffer writes:
      (d['dispatch'] as Map)['offerIndex'] = 1;
      (d['dispatch'] as Map)['offerStartedAt'] = Timestamp.fromDate(passedAt);

      final s = DispatchEngine.stateOf(d, now: passedAt.add(const Duration(seconds: 1)));
      expect(s.current!.recipientId, 'ngo1');
      expect(s.remaining(passedAt.add(const Duration(seconds: 1))).inSeconds, 119);
    });

    test('an accepted offer stays accepted whatever the clock says', () {
      final d = donation();
      (d['dispatch'] as Map)['acceptedBy'] = 'ngo1';
      (d['dispatch'] as Map)['acceptedByName'] = 'NGO 1';
      d['status'] = 'reserved';

      final s = DispatchEngine.stateOf(d, now: t0.add(const Duration(hours: 5)));
      expect(s.phase, DispatchPhase.accepted);
      expect(s.acceptedByName, 'NGO 1');
    });

    test('only the NGO holding the offer sees it on the board', () {
      final d = donation();
      final now = t0.add(const Duration(seconds: 10));
      expect(DispatchEngine.onOpenBoardFor(d, 'ngo0', now: now), isTrue);
      expect(DispatchEngine.onOpenBoardFor(d, 'ngo2', now: now), isFalse);
      expect(DispatchEngine.onOpenBoardFor(d, 'someone-else', now: now), isFalse);

      final open = t0.add(const Duration(minutes: 10));
      expect(DispatchEngine.onOpenBoardFor(d, 'someone-else', now: open), isTrue);
    });

    test('donations without a queue are always on the board', () {
      expect(DispatchEngine.stateOf({'status': 'available'}).phase, DispatchPhase.none);
      expect(DispatchEngine.onOpenBoardFor({'status': 'available'}, 'x'), isTrue);
    });

    test('portions are read from free-text quantities', () {
      expect(DispatchEngine.parsePortions('20 packets'), 20);
      expect(DispatchEngine.parsePortions('about 5kg rice'), 5);
      expect(DispatchEngine.parsePortions('a few boxes'), isNull);
      expect(DispatchEngine.parsePortions(null), isNull);
    });
  });
}
