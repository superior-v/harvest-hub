import 'package:flutter_test/flutter_test.dart';
import 'package:harvest/core/services/freshness_detector_service.dart';
import 'package:harvest/core/services/item_classifier_service.dart';
import 'package:harvest/core/services/proximity_matching_service.dart';

/// A tiny stand-in for the real label file: "background" first, as in
/// assets/ml/labels.txt, then a handful of ImageNet classes.
const _labels = [
  'background',
  'tench',
  'pineapple',
  'banana',
  'meat loaf',
  'pizza',
  'burrito',
  'potpie',
  'jersey',
  'pelican',
];

/// Probabilities for a model with one output fewer than there are labels,
/// i.e. output i corresponds to _labels[i + 1].
List<double> _probs(Map<String, double> byLabel) {
  final out = List<double>.filled(_labels.length - 1, 0);
  byLabel.forEach((label, p) => out[_labels.indexOf(label) - 1] = p);
  return out;
}

void main() {
  group('ItemClassifierService label alignment', () {
    test('a leading "background" line shifts labels by one', () {
      expect(ItemClassifierService.labelOffsetFor(_labels, _labels.length - 1), 1);
    });

    test('a label file that already matches is left alone', () {
      expect(ItemClassifierService.labelOffsetFor(_labels.sublist(1), _labels.length - 1), 0);
    });

    test('a banana is reported as a banana, not the label before it', () {
      final offset = ItemClassifierService.labelOffsetFor(_labels, _labels.length - 1);
      final r = ItemClassifierService.interpret(_probs({'banana': 0.97}), _labels, offset)!;

      expect(r.rawLabel, 'banana');
      expect(r.itemName, 'Banana');
      expect(r.category, 'Raw Produce');
      expect(r.isConfident, isTrue);
    });

    test('without the fix the same output reads as pineapple', () {
      // Documents the original bug: offset 0 reads one label too early.
      final r = ItemClassifierService.interpret(_probs({'banana': 0.97}), _labels, 0)!;
      expect(r.rawLabel, 'pineapple');
    });
  });

  group('ItemClassifierService interpretation', () {
    const offset = 1;

    test('probability spread over several dishes still makes a confident category', () {
      final r = ItemClassifierService.interpret(
        _probs({'pizza': 0.30, 'burrito': 0.22, 'potpie': 0.12}),
        _labels,
        offset,
      )!;

      expect(r.category, 'Cooked Meals');
      expect(r.confidence, closeTo(0.64, 1e-9));
      expect(r.isConfident, isTrue);
      expect(r.rawLabel, 'pizza'); // the most likely single dish names it
    });

    test('a weak prediction is returned as a suggestion only', () {
      final r = ItemClassifierService.interpret(_probs({'jersey': 0.30}), _labels, offset)!;
      expect(r.category, 'Clothes');
      expect(r.isConfident, isFalse);
    });

    test('noise returns nothing', () {
      expect(ItemClassifierService.interpret(_probs({'pizza': 0.10}), _labels, offset), isNull);
    });

    test('classes outside the donation categories are ignored', () {
      // "pelican" used to match the food keyword "can".
      expect(ItemClassifierService.interpret(_probs({'pelican': 0.95}), _labels, offset), isNull);
      expect(ItemClassifierService.interpret(_probs({'tench': 0.95}), _labels, offset), isNull);
    });
  });

  group('FreshnessDetectorService gating', () {
    const labels = [
      'freshapples',
      'freshbanana',
      'freshoranges',
      'rottenapples',
      'rottenbanana',
      'rottenoranges',
    ];

    test('a confirmed banana gets a fresh verdict', () {
      final r = FreshnessDetectorService.assess(
        [0.0, 0.99, 0.0, 0.0, 0.01, 0.0],
        labels,
        itemLabel: 'banana',
        itemIsConfident: true,
      )!;
      expect(r.isSpoiled, isFalse);
      expect(r.fruitType, 'Banana');
    });

    test('a confirmed banana that looks rotten is flagged', () {
      final r = FreshnessDetectorService.assess(
        [0.0, 0.05, 0.0, 0.0, 0.95, 0.0],
        labels,
        itemLabel: 'banana',
        itemIsConfident: true,
      )!;
      expect(r.isSpoiled, isTrue);
      expect(r.isHighConfidence, isTrue);
    });

    test('a pizza is not judged, however sure the model sounds', () {
      // Measured output of the real model on a pizza photo.
      final r = FreshnessDetectorService.assess(
        [0.001, 0.0, 0.0, 0.835, 0.013, 0.151],
        labels,
        itemLabel: 'pizza',
        itemIsConfident: true,
      );
      expect(r, isNull);
    });

    test('the same pizza output is rejected even with no item label', () {
      final r = FreshnessDetectorService.assess(
        [0.001, 0.0, 0.0, 0.835, 0.013, 0.151],
        labels,
      );
      expect(r, isNull);
    });

    test('broccoli split between two fruits is not judged', () {
      final r = FreshnessDetectorService.assess(
        [0.449, 0.539, 0.0, 0.0, 0.006, 0.006],
        labels,
        itemLabel: 'broccoli',
        itemIsConfident: true,
      );
      expect(r, isNull);
    });

    test('the two models must agree on which fruit it is', () {
      final r = FreshnessDetectorService.assess(
        [0.0, 0.0, 0.0, 0.97, 0.0, 0.03], // says rotten apple
        labels,
        itemLabel: 'banana', // classifier says banana
        itemIsConfident: true,
      );
      expect(r, isNull);
    });

    test('an unidentified photo needs a very high score', () {
      expect(
        FreshnessDetectorService.assess([0.0, 0.0, 0.97, 0.0, 0.0, 0.03], labels),
        isNotNull,
      );
      expect(
        FreshnessDetectorService.assess([0.0, 0.0, 0.85, 0.0, 0.0, 0.15], labels),
        isNull,
      );
    });
  });

  group('RecipientCandidate reliability', () {
    RecipientCandidate ngo({int offers = 0, int accepts = 0, String id = 'u1'}) =>
        RecipientCandidate(
          id: id,
          name: 'NGO',
          organizationType: 'Shelter',
          latitude: 0,
          longitude: 0,
          address: '',
          phone: '',
          beneficiaryCapacity: 80,
          acceptedCategories: const ['Food'],
          dispatchOffers: offers,
          dispatchAccepts: accepts,
        );

    test('a new NGO starts from a neutral prior', () {
      expect(ngo().reliability, closeTo(0.667, 0.001));
    });

    test('accepting offers raises it, ignoring them lowers it', () {
      expect(ngo(offers: 10, accepts: 10).reliability, greaterThan(0.9));
      expect(ngo(offers: 10, accepts: 0).reliability, lessThan(0.2));
    });

    test('one missed offer does not sink a new NGO', () {
      expect(ngo(offers: 1, accepts: 0).reliability, 0.5);
    });

    test('built-in demo hubs are recognised', () {
      expect(ngo(id: 'hub_01').isBenchmark, isTrue);
      expect(ngo(id: 'realUid').isBenchmark, isFalse);
    });
  });
}
