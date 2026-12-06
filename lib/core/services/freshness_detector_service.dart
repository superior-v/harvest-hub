import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;

class FreshnessResult {
  final String rawLabel;
  final String fruitType;
  final bool isSpoiled;
  final double confidence;
  final String statusTitle;
  final String statusDescription;

  FreshnessResult({
    required this.rawLabel,
    required this.fruitType,
    required this.isSpoiled,
    required this.confidence,
    required this.statusTitle,
    required this.statusDescription,
  });

  bool get isHighConfidence => confidence >= 0.75;
}

/// Visual freshness check.
///
/// The model was trained on exactly three fruits (apples, bananas, oranges),
/// each as fresh or rotten. It has no "something else" class, so shown any
/// other photo it still answers with one of those six labels, often with
/// high confidence: a pizza scores about 84% "rotten apple".
///
/// A verdict is therefore only returned when there is independent evidence
/// that the photo really is one of the three fruits. For everything else the
/// service returns null and the app says freshness was not assessed.
class FreshnessDetectorService {
  static final FreshnessDetectorService _instance = FreshnessDetectorService._internal();
  factory FreshnessDetectorService() => _instance;
  FreshnessDetectorService._internal();

  Interpreter? _interpreter;
  List<String> _labels = [];
  bool _isInitialized = false;

  bool get isInitialized => _isInitialized;

  /// What the model can judge, for display.
  static const String supportedItems = 'apples, bananas and oranges';

  /// Item-classifier labels that confirm one of the supported fruits.
  static const Map<String, String> _fruitForItemLabel = {
    'granny smith': 'apple',
    'banana': 'banana',
    'orange': 'orange',
  };

  /// Confidence needed when the item classifier has confirmed the fruit.
  static const double confirmedThreshold = 0.60;

  /// Confidence needed when the item classifier could not identify the photo.
  static const double unconfirmedThreshold = 0.92;

  Future<bool> initialize() async {
    if (_isInitialized) return true;

    try {
      // 1. Load Labels
      final labelsRaw = await rootBundle.loadString('assets/ml/freshness_labels.txt');
      _labels = labelsRaw
          .split('\n')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();

      // 2. Load TFLite Model
      _interpreter = await Interpreter.fromAsset('assets/ml/harvest_hub_freshness_model.tflite');
      _isInitialized = true;
      debugPrint('FreshnessDetectorService loaded with ${_labels.length} classes.');
      return true;
    } catch (e) {
      debugPrint('Error initializing FreshnessDetectorService: $e');
      return false;
    }
  }

  /// Evaluates freshness for a produce image.
  ///
  /// [itemLabel] is the item classifier's raw label for the same photo and
  /// [itemIsConfident] whether it was sure. Pass them whenever available:
  /// they decide whether a verdict may be given at all.
  Future<FreshnessResult?> analyzeFreshness(
    File imageFile, {
    String? itemLabel,
    bool itemIsConfident = false,
  }) async {
    try {
      // A confident "this is a pizza / a shirt / broccoli" settles it before
      // the model even runs.
      if (itemIsConfident &&
          itemLabel != null &&
          !_fruitForItemLabel.containsKey(itemLabel.toLowerCase())) {
        debugPrint('FreshnessDetector: skipped, "$itemLabel" is not a supported fruit.');
        return null;
      }

      if (!_isInitialized) {
        final ok = await initialize();
        if (!ok || _interpreter == null) return null;
      }

      final bytes = await imageFile.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;

      final resized = img.copyResize(decoded, width: 224, height: 224);

      // Raw 0-255 float32 input (model has internal Rescaling layer)
      final input = List.generate(
        1,
        (b) => List.generate(
          224,
          (y) => List.generate(
            224,
            (x) {
              final pixel = resized.getPixel(x, y);
              return [
                pixel.r.toDouble(),
                pixel.g.toDouble(),
                pixel.b.toDouble(),
              ];
            },
          ),
        ),
      );

      final outShape = _interpreter!.getOutputTensor(0).shape;
      final outLength = outShape.last;
      final output = List.filled(1 * outLength, 0.0).reshape([1, outLength]);
      _interpreter!.run(input, output);

      return assess(
        List<double>.from(output[0]),
        _labels,
        itemLabel: itemLabel,
        itemIsConfident: itemIsConfident,
      );
    } catch (e) {
      debugPrint('Freshness analysis error: $e');
      return null;
    }
  }

  /// Decides whether the model's output may be trusted, and if so what it
  /// says. Pure function so it can be unit-tested without the model.
  @visibleForTesting
  static FreshnessResult? assess(
    List<double> probabilities,
    List<String> labels, {
    String? itemLabel,
    bool itemIsConfident = false,
  }) {
    // Fresh and rotten probability per fruit.
    final fresh = <String, double>{};
    final rotten = <String, double>{};
    for (var i = 0; i < probabilities.length && i < labels.length; i++) {
      final label = labels[i].toLowerCase();
      final fruit = label.contains('apple')
          ? 'apple'
          : label.contains('banana')
              ? 'banana'
              : label.contains('orange')
                  ? 'orange'
                  : null;
      if (fruit == null) continue;
      final bucket = label.startsWith('rotten') ? rotten : fresh;
      bucket[fruit] = (bucket[fruit] ?? 0) + probabilities[i];
    }

    String? topFruit;
    double topMass = 0;
    for (final fruit in {...fresh.keys, ...rotten.keys}) {
      final mass = (fresh[fruit] ?? 0) + (rotten[fruit] ?? 0);
      if (mass > topMass) {
        topMass = mass;
        topFruit = fruit;
      }
    }
    if (topFruit == null) return null;

    final freshP = fresh[topFruit] ?? 0;
    final rottenP = rotten[topFruit] ?? 0;
    final isSpoiled = rottenP > freshP;
    final confidence = isSpoiled ? rottenP : freshP;

    final confirmedFruit =
        itemIsConfident && itemLabel != null ? _fruitForItemLabel[itemLabel.toLowerCase()] : null;

    if (itemIsConfident && itemLabel != null && confirmedFruit == null) {
      return null; // the photo is confidently something else
    }
    if (confirmedFruit != null) {
      // Both models must agree on which fruit this is.
      if (confirmedFruit != topFruit || confidence < confirmedThreshold) return null;
    } else if (confidence < unconfirmedThreshold) {
      debugPrint('FreshnessDetector: not assessed '
          '(${(confidence * 100).toStringAsFixed(0)}% without a confirmed fruit).');
      return null;
    }

    final fruitName = '${topFruit[0].toUpperCase()}${topFruit.substring(1)}';
    final rawLabel = '${isSpoiled ? 'rotten' : 'fresh'}$topFruit';
    debugPrint('FreshnessDetector: $rawLabel ${(confidence * 100).toStringAsFixed(1)}%');

    return FreshnessResult(
      rawLabel: rawLabel,
      fruitType: fruitName,
      isSpoiled: isSpoiled,
      confidence: confidence,
      statusTitle: isSpoiled ? 'Spoilage detected' : 'Looks fresh',
      statusDescription: isSpoiled
          ? 'Visible decay detected ($fruitName). Not suitable for people; '
              'it will be offered for compost instead.'
          : '$fruitName looks fresh in this photo.',
    );
  }

  void dispose() {
    _interpreter?.close();
    _interpreter = null;
    _isInitialized = false;
  }
}
