import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;

class ClassificationResult {
  final String itemName;
  final String category;
  final bool isPerishable;

  /// Share of the model's probability that falls in [category] (0–1).
  final double confidence;
  final String estimatedShelfLife;
  final String rawLabel;

  /// True when the model is sure enough for the app to fill in the form.
  /// When false the result is only a suggestion and must not override what
  /// the donor has chosen.
  final bool isConfident;

  ClassificationResult({
    required this.itemName,
    required this.category,
    required this.isPerishable,
    required this.confidence,
    required this.estimatedShelfLife,
    required this.rawLabel,
    this.isConfident = true,
  });

  @override
  String toString() =>
      '$itemName ($category, ${(confidence * 100).toStringAsFixed(1)}%'
      '${isConfident ? '' : ', unsure'}) - Perishable: $isPerishable';
}

/// On-device item recognition.
///
/// The model is a general ImageNet classifier (1,000 everyday object classes),
/// not a food model. Three things make it usable for donations:
///
///  1. Labels are aligned to the model's output. The label file carries an
///     extra leading "background" line; without correcting for it every
///     prediction is read one label off (a banana comes out as "pineapple").
///  2. Each ImageNet class is mapped to a donation category through an exact
///     table instead of substring matching, which used to match "can" inside
///     "pelican" and "cap" inside "capuchin".
///  3. Probability is summed per category over all classes, so "pizza 40%,
///     burrito 25%, potpie 10%" is a confident "Cooked Meals" even though no
///     single class dominates. Below the threshold the service says it is
///     unsure rather than guess.
class ItemClassifierService {
  static final ItemClassifierService _instance = ItemClassifierService._internal();
  factory ItemClassifierService() => _instance;
  ItemClassifierService._internal();

  Interpreter? _interpreter;
  List<String> _labels = [];
  bool _isInitialized = false;

  /// Added to an output index to get its line in the label file.
  int _labelOffset = 0;

  bool get isInitialized => _isInitialized;

  /// Category share needed before the app acts on a prediction.
  static const double confidentThreshold = 0.45;

  /// Below this the prediction is noise and nothing is returned.
  static const double minimumThreshold = 0.20;

  static const String _produce = 'Raw Produce';
  static const String _cooked = 'Cooked Meals';
  static const String _food = 'Food';
  static const String _clothes = 'Clothes';
  static const String _books = 'Books';
  static const String _electronics = 'Electronics';
  static const String _furniture = 'Furniture';

  /// ImageNet class name (lower-case, exactly as in labels.txt) → category.
  static const Map<String, String> _categoryOf = {
    // ── Raw produce ──
    'head cabbage': _produce, 'broccoli': _produce, 'cauliflower': _produce,
    'zucchini': _produce, 'spaghetti squash': _produce, 'acorn squash': _produce,
    'butternut squash': _produce, 'cucumber': _produce, 'artichoke': _produce,
    'bell pepper': _produce, 'cardoon': _produce, 'mushroom': _produce,
    'granny smith': _produce, 'strawberry': _produce, 'orange': _produce,
    'lemon': _produce, 'fig': _produce, 'pineapple': _produce, 'banana': _produce,
    'jackfruit': _produce, 'custard apple': _produce, 'pomegranate': _produce,
    'corn': _produce, 'ear': _produce,

    // ── Cooked meals (dishes, and the vessels cooked food is served in) ──
    'guacamole': _cooked, 'consomme': _cooked, 'hot pot': _cooked,
    'cheeseburger': _cooked, 'hotdog': _cooked, 'mashed potato': _cooked,
    'carbonara': _cooked, 'meat loaf': _cooked, 'pizza': _cooked,
    'potpie': _cooked, 'burrito': _cooked, 'plate': _cooked,
    'soup bowl': _cooked, 'wok': _cooked, 'frying pan': _cooked,
    'dutch oven': _cooked, 'caldron': _cooked, 'crock pot': _cooked,

    // ── Bakery, desserts, drinks and packaged food ──
    'french loaf': _food, 'bagel': _food, 'pretzel': _food, 'trifle': _food,
    'ice cream': _food, 'ice lolly': _food, 'chocolate sauce': _food,
    'dough': _food, 'eggnog': _food, 'espresso': _food, 'bakery': _food,
    'confectionery': _food, 'grocery store': _food, 'milk can': _food,
    'pop bottle': _food, 'water bottle': _food,

    // ── Clothes ──
    'jersey': _clothes, 'jean': _clothes, 'sweatshirt': _clothes,
    'cardigan': _clothes, 'fur coat': _clothes, 'trench coat': _clothes,
    'lab coat': _clothes, 'suit': _clothes, 'gown': _clothes, 'kimono': _clothes,
    'sarong': _clothes, 'poncho': _clothes, 'miniskirt': _clothes,
    'abaya': _clothes, 'cloak': _clothes, 'pajama': _clothes, 'stole': _clothes,
    'sock': _clothes, 'mitten': _clothes, 'bonnet': _clothes, 'bib': _clothes,
    'running shoe': _clothes, 'sandal': _clothes, 'loafer': _clothes,
    'bow tie': _clothes, 'windsor tie': _clothes, 'swimming trunks': _clothes,
    'overskirt': _clothes, 'hoopskirt': _clothes, 'vestment': _clothes,
    'apron': _clothes, 'cowboy boot': _clothes, 'clog': _clothes,
    'sombrero': _clothes, 'cowboy hat': _clothes, 'wool': _clothes,
    'academic gown': _clothes, 'military uniform': _clothes, 'maillot': _clothes,
    'bikini': _clothes, 'brassiere': _clothes, 'diaper': _clothes,

    // ── Books ──
    'comic book': _books, 'book jacket': _books, 'bookshop': _books,
    'library': _books, 'binder': _books,

    // ── Electronics ("notebook" is ImageNet's notebook computer) ──
    'laptop': _electronics, 'notebook': _electronics,
    'desktop computer': _electronics, 'cellular telephone': _electronics,
    'monitor': _electronics, 'television': _electronics, 'radio': _electronics,
    'computer keyboard': _electronics, 'mouse': _electronics,
    'printer': _electronics, 'ipod': _electronics,
    'hand-held computer': _electronics, 'dial telephone': _electronics,
    'remote control': _electronics, 'loudspeaker': _electronics,
    'joystick': _electronics, 'modem': _electronics, 'hard disc': _electronics,
    'cd player': _electronics, 'cassette player': _electronics,
    'tape player': _electronics, 'projector': _electronics, 'screen': _electronics,

    // ── Furniture ──
    'bookcase': _furniture, 'chiffonier': _furniture, 'china cabinet': _furniture,
    'wardrobe': _furniture, 'studio couch': _furniture, 'dining table': _furniture,
    'desk': _furniture, 'folding chair': _furniture, 'rocking chair': _furniture,
    'barber chair': _furniture, 'crib': _furniture, 'cradle': _furniture,
    'four-poster': _furniture, 'chest': _furniture, 'file': _furniture,
    'table lamp': _furniture,
  };

  /// Friendlier names for classes whose ImageNet name would confuse a donor.
  static const Map<String, String> _displayName = {
    'plate': 'Plated meal',
    'soup bowl': 'Bowl of food',
    'wok': 'Cooked dish',
    'frying pan': 'Cooked dish',
    'dutch oven': 'Cooked dish',
    'caldron': 'Cooked dish',
    'crock pot': 'Cooked dish',
    'hot pot': 'Cooked dish',
    'consomme': 'Soup',
    'granny smith': 'Apple',
    'head cabbage': 'Cabbage',
    'ear': 'Corn',
    'french loaf': 'Bread',
    'bakery': 'Baked goods',
    'confectionery': 'Sweets',
    'grocery store': 'Groceries',
    'pop bottle': 'Bottled drink',
    'milk can': 'Milk',
    'jean': 'Jeans',
    'jersey': 'T-shirt',
    'cellular telephone': 'Mobile phone',
    'notebook': 'Laptop',
    'comic book': 'Books',
    'book jacket': 'Books',
    'bookshop': 'Books',
    'library': 'Books',
    'studio couch': 'Sofa',
    'four-poster': 'Bed',
    'file': 'Filing cabinet',
  };

  /// Load TFLite model and labels from assets
  Future<bool> initialize() async {
    if (_isInitialized) return true;

    try {
      // 1. Load Labels
      final labelData = await rootBundle.loadString('assets/ml/labels.txt');
      _labels = labelData
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toList();

      // 2. Load Interpreter
      _interpreter = await Interpreter.fromAsset('assets/ml/donation_classifier.tflite');

      // 3. Align labels with the model's output. A label file with one more
      //    line than the model has outputs carries a leading "background"
      //    entry the model does not predict, so every index is shifted by one.
      final outLength = _interpreter!.getOutputTensor(0).shape.last;
      _labelOffset = labelOffsetFor(_labels, outLength);

      _isInitialized = true;
      debugPrint('ItemClassifierService initialized with ${_labels.length} labels '
          'for $outLength outputs (offset $_labelOffset).');
      return true;
    } catch (e) {
      debugPrint('ItemClassifierService init error: $e');
      return false;
    }
  }

  /// How far the label list is shifted relative to the model's outputs.
  @visibleForTesting
  static int labelOffsetFor(List<String> labels, int outputLength) {
    if (labels.length == outputLength + 1 &&
        labels.isNotEmpty &&
        labels.first.toLowerCase() == 'background') {
      return 1;
    }
    return 0;
  }

  /// Classifies a picked image file
  Future<ClassificationResult?> classifyImage(File imageFile) async {
    try {
      if (!_isInitialized) {
        final success = await initialize();
        if (!success || _interpreter == null) return null;
      }

      // 1. Read & decode image
      final bytes = await imageFile.readAsBytes();
      final decodedImage = img.decodeImage(bytes);
      if (decodedImage == null) return null;

      // 2. Two views of the photo: the whole frame, and a centre crop. The
      //    subject is usually centred, so averaging the two steadies the
      //    prediction when there is a lot of table or background in shot.
      final views = <img.Image>[
        img.copyResize(decodedImage, width: 224, height: 224),
        img.copyResize(_centerCrop(decodedImage, 0.75), width: 224, height: 224),
      ];

      List<double>? summed;
      for (final view in views) {
        final probs = _run(view);
        if (summed == null) {
          summed = probs;
        } else {
          for (var i = 0; i < summed.length; i++) {
            summed[i] += probs[i];
          }
        }
      }
      final probabilities = summed!.map((p) => p / views.length).toList();

      return interpret(probabilities, _labels, _labelOffset);
    } catch (e) {
      debugPrint('Error during classification: $e');
      return null;
    }
  }

  img.Image _centerCrop(img.Image src, double fraction) {
    final side = (math.min(src.width, src.height) * fraction).round();
    return img.copyCrop(
      src,
      x: (src.width - side) ~/ 2,
      y: (src.height - side) ~/ 2,
      width: side,
      height: side,
    );
  }

  List<double> _run(img.Image image224) {
    // Normalize input to float32 [-1, 1] for MobileNetV2
    final input = List.generate(
      1,
      (b) => List.generate(
        224,
        (y) => List.generate(
          224,
          (x) {
            final pixel = image224.getPixel(x, y);
            return [
              (pixel.r / 127.5) - 1.0,
              (pixel.g / 127.5) - 1.0,
              (pixel.b / 127.5) - 1.0,
            ];
          },
        ),
      ),
    );

    final outLength = _interpreter!.getOutputTensor(0).shape.last;
    final output = List.filled(1 * outLength, 0.0).reshape([1, outLength]);
    _interpreter!.run(input, output);
    return _toProbabilities(List<double>.from(output[0]));
  }

  /// Leaves a softmax output alone; converts raw logits if that is what the
  /// model emits.
  static List<double> _toProbabilities(List<double> out) {
    final sum = out.fold<double>(0, (a, b) => a + b);
    final looksLikeProbs = out.every((v) => v >= 0) && (sum - 1).abs() < 0.05;
    if (looksLikeProbs) return out;
    final maxV = out.reduce(math.max);
    final exps = out.map((v) => math.exp(v - maxV)).toList();
    final z = exps.fold<double>(0, (a, b) => a + b);
    return exps.map((e) => e / z).toList();
  }

  /// Turns the model's class probabilities into a donation category.
  /// Pure function so it can be unit-tested without the model.
  @visibleForTesting
  static ClassificationResult? interpret(
    List<double> probabilities,
    List<String> labels,
    int labelOffset,
  ) {
    final categoryMass = <String, double>{};
    final bestInCategory = <String, int>{};

    for (var i = 0; i < probabilities.length; i++) {
      final li = i + labelOffset;
      if (li >= labels.length) continue;
      final category = _categoryOf[labels[li].toLowerCase()];
      if (category == null) continue;
      final p = probabilities[i];
      categoryMass[category] = (categoryMass[category] ?? 0) + p;
      final best = bestInCategory[category];
      if (best == null || p > probabilities[best]) bestInCategory[category] = i;
    }

    if (categoryMass.isEmpty) return null;
    final winner = categoryMass.entries.reduce((a, b) => a.value >= b.value ? a : b);
    if (winner.value < minimumThreshold) {
      debugPrint('ItemClassifier: nothing recognisable '
          '(best ${winner.key} ${(winner.value * 100).toStringAsFixed(0)}%).');
      return null;
    }

    final rawLabel = labels[bestInCategory[winner.key]! + labelOffset];
    debugPrint('ItemClassifier: "$rawLabel" → ${winner.key} '
        '${(winner.value * 100).toStringAsFixed(1)}%');

    return _resultFor(
      category: winner.key,
      rawLabel: rawLabel,
      confidence: winner.value.clamp(0.0, 1.0),
    );
  }

  static ClassificationResult _resultFor({
    required String category,
    required String rawLabel,
    required double confidence,
  }) {
    late final bool perishable;
    late final String shelfLife;
    switch (category) {
      case _produce:
        perishable = true;
        shelfLife = '3 - 5 days';
        break;
      case _cooked:
        perishable = true;
        shelfLife = '12 - 24 hours';
        break;
      case _food:
        perishable = true;
        shelfLife = '2 - 4 days';
        break;
      default:
        perishable = false;
        shelfLife = 'Non-Perishable';
    }

    return ClassificationResult(
      itemName: _cleanItemName(rawLabel),
      category: category,
      isPerishable: perishable,
      confidence: confidence,
      estimatedShelfLife: shelfLife,
      rawLabel: rawLabel,
      isConfident: confidence >= confidentThreshold,
    );
  }

  static String _cleanItemName(String raw) {
    final friendly = _displayName[raw.toLowerCase()];
    if (friendly != null) return friendly;
    if (raw.isEmpty || raw.toLowerCase() == 'background') return 'Item';
    // Format "bell pepper" -> "Bell Pepper"
    final words = raw.split(' ');
    return words
        .map((w) => w.isNotEmpty ? '${w[0].toUpperCase()}${w.substring(1)}' : '')
        .join(' ');
  }

  void dispose() {
    _interpreter?.close();
    _interpreter = null;
    _isInitialized = false;
  }
}
