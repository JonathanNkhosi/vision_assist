import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:camera/camera.dart';
import '../utils/constants.dart';
import 'dart:developer' as developer;

class MLService {
  static const List<_CropSpec> _photoCropSpecs = [
    _CropSpec(scale: 1.0, centerX: 0.5, centerY: 0.5),
    _CropSpec(scale: 0.82, centerX: 0.5, centerY: 0.5),
    _CropSpec(scale: 0.66, centerX: 0.5, centerY: 0.5),
    _CropSpec(scale: 0.72, centerX: 0.38, centerY: 0.5),
    _CropSpec(scale: 0.72, centerX: 0.62, centerY: 0.5),
    _CropSpec(scale: 0.72, centerX: 0.5, centerY: 0.38),
    _CropSpec(scale: 0.72, centerX: 0.5, centerY: 0.62),
  ];
  static const List<_CropSpec> _liveCropSpecs = [
    _CropSpec(scale: 1.0, centerX: 0.5, centerY: 0.5),
    _CropSpec(scale: 0.78, centerX: 0.5, centerY: 0.5),
    _CropSpec(scale: 0.58, centerX: 0.5, centerY: 0.5),
    _CropSpec(
      scale: 0.58,
      centerX: 0.35,
      centerY: 0.5,
    ),
    _CropSpec(
      scale: 0.58,
      centerX: 0.65,
      centerY: 0.5,
    ),
    _CropSpec(
      scale: 0.58,
      centerX: 0.5,
      centerY: 0.35,
    ),
    _CropSpec(
      scale: 0.58,
      centerX: 0.5,
      centerY: 0.65,
    ),
  ];
  static const double _photoVoteThreshold = 0.45;

  Interpreter? _interpreter;
  List<String>? _labels;
  bool _isInitialized = false;
  TensorType? _inputType;
  TensorType? _outputType;
  double _inputScale = 1.0;
  int _inputZeroPoint = 0;
  double _outputScale = 1.0;
  int _outputZeroPoint = 0;
  int _inputHeight = AppConstants.inputSize;
  int _inputWidth = AppConstants.inputSize;
  int _liveCropCursor = 0;

  String? _lastDetectedObject;
  double _lastConfidence = 0.0;

  String? get lastDetectedObject => _lastDetectedObject;
  double get lastConfidence => _lastConfidence;

  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      _interpreter = await Interpreter.fromAsset(AppConstants.modelPath);
      final inputTensor = _interpreter!.getInputTensor(0);
      final outputTensor = _interpreter!.getOutputTensor(0);
      _inputType = inputTensor.type;
      _outputType = outputTensor.type;
      _inputHeight = inputTensor.shape[1];
      _inputWidth = inputTensor.shape[2];
      final inputQuantization = inputTensor.params;
      final outputQuantization = outputTensor.params;
      _inputScale = inputQuantization.scale;
      _inputZeroPoint = inputQuantization.zeroPoint;
      _outputScale = outputQuantization.scale;
      _outputZeroPoint = outputQuantization.zeroPoint;
      final labelsRaw = await rootBundle.loadString(AppConstants.labelsPath);
      _labels = labelsRaw
          .split('\n')
          .map(_cleanLabel)
          .where((label) => label.isNotEmpty)
          .toList();
      _isInitialized = true;
      developer.log('ML Service initialized with ${_labels!.length} classes. '
          'Input: $_inputType ${_inputWidth}x$_inputHeight, output: $_outputType');
    } catch (e, stackTrace) {
      developer.log(
        'Error initializing ML: $e',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  // For SINGLE photo identification (double tap)
  Future<RecognitionResult> identifyPhoto(
    CameraImage cameraImage, {
    int rotationDegrees = 0,
  }) async {
    if (!_isInitialized) await initialize();

    try {
      final output = _runInference(
        cameraImage,
        rotationDegrees: rotationDegrees,
      );
      if (output == null) {
        return RecognitionResult(
          object: null,
          confidence: 0,
          status: RecognitionStatus.uncertain,
        );
      }

      final result = _bestResult(output);

      if (result.isDetected && result.object != null) {
        final object = result.object!;
        _lastDetectedObject = object;
        _lastConfidence = result.confidence;
        return result;
      }

      return result;
    } catch (e, stackTrace) {
      developer.log(
        'Error identifying photo: $e',
        error: e,
        stackTrace: stackTrace,
      );
      return RecognitionResult(
        object: null,
        confidence: 0.0,
        status: RecognitionStatus.uncertain,
      );
    }
  }

  Future<RecognitionResult> identifyPhotos(
    List<CameraImage> cameraImages, {
    int rotationDegrees = 0,
  }) async {
    if (!_isInitialized) await initialize();

    try {
      final outputs = <List<double>>[];

      for (final cameraImage in cameraImages) {
        final output = _runInference(
          cameraImage,
          rotationDegrees: rotationDegrees,
        );
        if (output != null) outputs.add(output);
      }

      if (outputs.isEmpty) {
        return RecognitionResult(
          object: null,
          confidence: 0.0,
          status: RecognitionStatus.uncertain,
        );
      }

      final averagedOutput = List<double>.filled(_labels!.length, 0.0);
      for (final output in outputs) {
        for (int i = 0; i < averagedOutput.length && i < output.length; i++) {
          averagedOutput[i] += output[i] / outputs.length;
        }
      }

      final result = _bestResult(averagedOutput);
      _logTopPredictions(averagedOutput);
      if (result.isDetected && result.object != null) {
        _lastDetectedObject = result.object;
        _lastConfidence = result.confidence;
      }

      return result;
    } catch (e, stackTrace) {
      developer.log(
        'Error identifying photos: $e',
        error: e,
        stackTrace: stackTrace,
      );
      return RecognitionResult(
        object: null,
        confidence: 0.0,
        status: RecognitionStatus.uncertain,
      );
    }
  }

  Future<RecognitionResult> identifyImageFile(String imagePath) async {
    if (!_isInitialized) await initialize();

    try {
      final file = File(imagePath);
      debugPrint(
          'ML identifyImageFile path=$imagePath exists=${file.existsSync()} size=${file.existsSync() ? file.lengthSync() : 0}');
      final output = _runInferenceOnImageFile(imagePath);
      if (output == null) {
        return RecognitionResult(
          object: null,
          confidence: 0,
          status: RecognitionStatus.uncertain,
        );
      }

      _logTopPredictions(output);
      final result = _bestResult(output);
      if (result.isDetected && result.object != null) {
        _lastDetectedObject = result.object;
        _lastConfidence = result.confidence;
      }

      return result;
    } catch (e, stackTrace) {
      debugPrint('ML identifyImageFile error: $e');
      developer.log(
        'Error identifying image file: $e',
        error: e,
        stackTrace: stackTrace,
      );
      return RecognitionResult(
        object: null,
        confidence: 0.0,
        status: RecognitionStatus.uncertain,
      );
    }
  }

  // For CONTINUOUS scanning in FIND MODE
  Future<RecognitionResult> scanFrame(
    CameraImage cameraImage, {
    int rotationDegrees = 0,
  }) async {
    if (!_isInitialized) await initialize();

    try {
      final liveInference = _runInferenceOnLiveCrops(
        cameraImage,
        rotationDegrees: rotationDegrees,
      );
      if (liveInference == null) {
        return RecognitionResult(
          object: null,
          confidence: 0,
          status: RecognitionStatus.uncertain,
        );
      }

      return _bestResult(liveInference.output);
    } catch (e, stackTrace) {
      developer.log('Error scanning frame: $e',
          error: e, stackTrace: stackTrace);
      return RecognitionResult(
        object: null,
        confidence: 0.0,
        status: RecognitionStatus.uncertain,
      );
    }
  }

  List<double>? _runInference(
    CameraImage cameraImage, {
    required int rotationDegrees,
  }) {
    final preprocessedImage = _preprocessCameraImage(
      cameraImage,
      rotationDegrees: rotationDegrees,
    );
    if (preprocessedImage == null) {
      developer.log(
          'Camera image preprocessing failed. Format: ${cameraImage.format.group}, '
          'planes: ${cameraImage.planes.length}, '
          'size: ${cameraImage.width}x${cameraImage.height}');
      return null;
    }

    final input = _formatInput(preprocessedImage);
    final output = _createOutputBuffer();
    _interpreter!.run(input, output);
    return _decodeOutput(output);
  }

  _LiveInference? _runInferenceOnLiveCrops(
    CameraImage cameraImage, {
    required int rotationDegrees,
  }) {
    final image = _convertYUV420ToImage(cameraImage);
    if (image == null) return null;

    final rotated = _rotateImage(image, rotationDegrees);
    List<double>? bestOutput;
    _CropSpec? bestCropSpec;
    double bestScore = -1;

    final cropSpecs = _nextLiveCropBatch();
    for (final cropSpec in cropSpecs) {
      final croppedImage = _cropSquareAt(
        rotated,
        scale: cropSpec.scale,
        centerXRatio: cropSpec.centerX,
        centerYRatio: cropSpec.centerY,
      );
      final input = _formatInput(_preprocessImage(croppedImage));
      final output = _createOutputBuffer();
      _interpreter!.run(input, output);
      final decodedOutput = _decodeOutput(output);
      final score = _bestNonBackgroundConfidence(decodedOutput);

      if (score > bestScore) {
        bestScore = score;
        bestOutput = decodedOutput;
        bestCropSpec = cropSpec;
      }
    }

    if (bestOutput == null || bestCropSpec == null) return null;
    return _LiveInference(bestOutput, bestCropSpec);
  }

  List<_CropSpec> _nextLiveCropBatch() {
    final rotatingCrop =
        _liveCropSpecs[_liveCropCursor % _liveCropSpecs.length];
    _liveCropCursor = (_liveCropCursor + 1) % _liveCropSpecs.length;

    const primaryCrop = _CropSpec(scale: 0.78, centerX: 0.5, centerY: 0.5);
    if (rotatingCrop.scale == primaryCrop.scale &&
        rotatingCrop.centerX == primaryCrop.centerX &&
        rotatingCrop.centerY == primaryCrop.centerY) {
      return [primaryCrop];
    }

    return [primaryCrop, rotatingCrop];
  }

  List<double>? _runInferenceOnImageFile(String imagePath) {
    final fileBytes = File(imagePath).readAsBytesSync();
    final image = img.decodeImage(fileBytes);
    if (image == null) {
      debugPrint('ML failed to decode captured image file: $imagePath');
      developer.log('Failed to decode captured image file: $imagePath');
      return null;
    }

    final orientedImage = img.bakeOrientation(image);
    debugPrint(
        'ML decoded captured image: ${image.width}x${image.height}, oriented: ${orientedImage.width}x${orientedImage.height}');
    return _runInferenceOnPhotoCrops(orientedImage);
  }

  List<double>? _runInferenceOnImage(img.Image image) {
    final preprocessedImage = _preprocessImage(image);
    final input = _formatInput(preprocessedImage);
    final output = _createOutputBuffer();
    _interpreter!.run(input, output);
    return _decodeOutput(output);
  }

  List<double>? _runInferenceOnPhotoCrops(img.Image image) {
    final outputs = <List<double>>[];

    for (final cropSpec in _photoCropSpecs) {
      final croppedImage = _cropSquareAt(
        image,
        scale: cropSpec.scale,
        centerXRatio: cropSpec.centerX,
        centerYRatio: cropSpec.centerY,
      );
      final output = _runInferenceOnImage(croppedImage);
      if (output != null) outputs.add(output);
    }

    if (outputs.isEmpty) return null;

    final averagedOutput = List<double>.filled(outputs.first.length, 0.0);
    final voteCounts = List<int>.filled(outputs.first.length, 0);
    final voteSums = List<double>.filled(outputs.first.length, 0.0);

    for (final output in outputs) {
      for (int i = 0; i < averagedOutput.length && i < output.length; i++) {
        averagedOutput[i] += output[i] / outputs.length;
      }

      final topIndex = _topPredictionIndex(output);
      if (topIndex < 0 || _labels == null || topIndex >= _labels!.length) {
        continue;
      }

      final topLabel = _labels![topIndex];
      final confidence = output[topIndex];
      if (!Labels.isBackground(topLabel) && confidence >= _photoVoteThreshold) {
        voteCounts[topIndex] += 1;
        voteSums[topIndex] += confidence;
      }
    }

    var votedIndex = -1;
    for (int i = 0; i < voteCounts.length; i++) {
      if (votedIndex < 0 ||
          voteCounts[i] > voteCounts[votedIndex] ||
          (voteCounts[i] == voteCounts[votedIndex] &&
              voteSums[i] > voteSums[votedIndex])) {
        votedIndex = i;
      }
    }

    if (votedIndex >= 0 && voteCounts[votedIndex] > 0) {
      final votedConfidence = (voteSums[votedIndex] / voteCounts[votedIndex]) +
          (0.04 * (voteCounts[votedIndex] - 1));
      averagedOutput[votedIndex] =
          votedConfidence.clamp(averagedOutput[votedIndex], 0.99);
      debugPrint(
          'ML photo crop vote: ${_labels?[votedIndex]} votes=${voteCounts[votedIndex]} '
          'confidence=${(averagedOutput[votedIndex] * 100).toStringAsFixed(1)}%');
    } else {
      debugPrint('ML photo crop vote: no confident object crop');
    }

    return averagedOutput;
  }

  int _topPredictionIndex(List<double> output) {
    var bestIndex = -1;
    var bestConfidence = 0.0;

    for (int i = 0; i < output.length; i++) {
      if (output[i] > bestConfidence) {
        bestConfidence = output[i];
        bestIndex = i;
      }
    }

    return bestIndex;
  }

  double _bestNonBackgroundConfidence(List<double> output) {
    var bestConfidence = 0.0;
    final labelCount = _labels?.length ?? 0;
    final resultCount = output.length < labelCount ? output.length : labelCount;

    for (int i = 0; i < resultCount; i++) {
      final label = _labels?[i];
      if (label == null || Labels.isBackground(label)) continue;
      if (output[i] > bestConfidence) {
        bestConfidence = output[i];
      }
    }

    return bestConfidence;
  }

  Object _formatInput(Float32List normalizedImage) {
    if (_inputType == TensorType.uint8) {
      final quantized = Uint8List(normalizedImage.length);
      for (int i = 0; i < normalizedImage.length; i++) {
        final quantizedValue =
            ((normalizedImage[i] / _inputScale) + _inputZeroPoint).round();
        quantized[i] = quantizedValue.clamp(0, 255);
      }
      return quantized.reshape([1, _inputHeight, _inputWidth, 3]);
    }

    return normalizedImage.reshape([1, _inputHeight, _inputWidth, 3]);
  }

  Object _createOutputBuffer() {
    final classCount = _labels?.length ?? 0;
    if (_outputType == TensorType.uint8) {
      return List<int>.filled(classCount, 0).reshape([1, classCount]);
    }
    return [List<double>.filled(classCount, 0.0)];
  }

  List<double> _decodeOutput(Object output) {
    final rawOutput = (output as List).first;
    if (rawOutput is List<int>) {
      return rawOutput
          .map((value) => (value - _outputZeroPoint) * _outputScale)
          .toList();
    }
    if (rawOutput is List<double>) {
      return rawOutput;
    }
    return List<double>.from(rawOutput as List);
  }

  String _cleanLabel(String rawLabel) {
    return rawLabel.trim().replaceFirst(RegExp(r'^\d+\s+'), '');
  }

  RecognitionResult _bestResult(List<double> output) {
    double maxConfidence = 0.0;
    double secondConfidence = 0.0;
    int maxIndex = -1;
    double bestFallbackConfidence = 0.0;
    double secondFallbackConfidence = 0.0;
    int fallbackIndex = -1;
    final labelCount = _labels?.length ?? 0;
    final resultCount = output.length < labelCount ? output.length : labelCount;

    for (int i = 0; i < resultCount; i++) {
      final label = _labels?[i];

      if (output[i] > maxConfidence) {
        secondConfidence = maxConfidence;
        maxConfidence = output[i];
        maxIndex = i;
      } else if (output[i] > secondConfidence) {
        secondConfidence = output[i];
      }

      if (label != null &&
          !Labels.isBackground(label) &&
          AppConstants.classConfidenceThresholds.containsKey(label)) {
        if (output[i] > bestFallbackConfidence) {
          secondFallbackConfidence = bestFallbackConfidence;
          bestFallbackConfidence = output[i];
          fallbackIndex = i;
        } else if (output[i] > secondFallbackConfidence) {
          secondFallbackConfidence = output[i];
        }
      }
    }

    final margin = maxConfidence - secondConfidence;

    if (maxIndex < 0 || _labels == null) {
      return RecognitionResult(
        object: null,
        confidence: maxConfidence,
        margin: margin,
        status: RecognitionStatus.uncertain,
      );
    }

    final object = _labels![maxIndex];
    debugPrint(
        'ML best result: $object confidence=${(maxConfidence * 100).toStringAsFixed(1)}% margin=${(margin * 100).toStringAsFixed(1)}%');
    developer.log(
        'Best ML result: $object, confidence: ${(maxConfidence * 100).toStringAsFixed(1)}%, '
        'margin: ${(margin * 100).toStringAsFixed(1)}%');

    if (maxConfidence < AppConstants.noObjectConfidenceThreshold) {
      return RecognitionResult(
        object: null,
        confidence: maxConfidence,
        margin: margin,
        status: RecognitionStatus.background,
      );
    }

    if (Labels.isBackground(object)) {
      if (fallbackIndex >= 0) {
        final fallbackObject = _labels![fallbackIndex];
        final fallbackMargin =
            bestFallbackConfidence - secondFallbackConfidence;
        final fallbackResult = RecognitionResult(
          object: fallbackObject,
          confidence: bestFallbackConfidence,
          margin: fallbackMargin,
        );

        if (fallbackResult.isDetected) {
          debugPrint(
              'ML using class-specific background fallback: $fallbackObject '
              'confidence=${(bestFallbackConfidence * 100).toStringAsFixed(1)}% '
              'margin=${(fallbackMargin * 100).toStringAsFixed(1)}%');
          return fallbackResult;
        }
      }

      return RecognitionResult(
        object: object,
        confidence: maxConfidence,
        margin: margin,
        status: RecognitionStatus.background,
      );
    }

    final result = RecognitionResult(
      object: object,
      confidence: maxConfidence,
      margin: margin,
    );
    return result.isDetected
        ? result
        : result.copyWith(status: RecognitionStatus.uncertain);
  }

  void _logTopPredictions(List<double> output) {
    if (_labels == null || output.isEmpty) return;

    final predictions = <_Prediction>[];
    final resultCount =
        output.length < _labels!.length ? output.length : _labels!.length;

    for (int i = 0; i < resultCount; i++) {
      predictions.add(_Prediction(_labels![i], output[i]));
    }

    predictions.sort((a, b) => b.confidence.compareTo(a.confidence));
    final topPredictions = predictions
        .take(3)
        .map((prediction) =>
            '${prediction.label}: ${(prediction.confidence * 100).toStringAsFixed(1)}%')
        .join(', ');

    debugPrint('ML top predictions: $topPredictions');
    developer.log('Top ML predictions: $topPredictions');
  }

  Float32List? _preprocessCameraImage(
    CameraImage cameraImage, {
    required int rotationDegrees,
  }) {
    try {
      final image = _convertYUV420ToImage(cameraImage);
      if (image == null) return null;

      final rotated = _rotateImage(image, rotationDegrees);
      final cropped = _centerSquareCrop(rotated);
      return _preprocessImage(cropped);
    } catch (e) {
      developer.log('Error preprocessing camera image: $e', error: e);
      return null;
    }
  }

  Float32List _preprocessImage(img.Image image) {
    final resized =
        img.copyResize(image, width: _inputWidth, height: _inputHeight);

    final input = Float32List(1 * _inputHeight * _inputWidth * 3);
    int index = 0;

    for (int y = 0; y < _inputHeight; y++) {
      for (int x = 0; x < _inputWidth; x++) {
        final pixel = resized.getPixel(x, y);
        input[index] = pixel.r.toDouble();
        input[index + 1] = pixel.g.toDouble();
        input[index + 2] = pixel.b.toDouble();
        index += 3;
      }
    }
    return input;
  }

  img.Image _centerSquareCrop(img.Image image, {double scale = 1.0}) {
    final shortestSide =
        image.width < image.height ? image.width : image.height;
    final cropSize = (shortestSide * scale).round().clamp(1, shortestSide);
    final cropX = ((image.width - cropSize) / 2).round();
    final cropY = ((image.height - cropSize) / 2).round();

    return img.copyCrop(
      image,
      x: cropX,
      y: cropY,
      width: cropSize,
      height: cropSize,
    );
  }

  img.Image _cropSquareAt(
    img.Image image, {
    required double scale,
    required double centerXRatio,
    required double centerYRatio,
  }) {
    final shortestSide =
        image.width < image.height ? image.width : image.height;
    final cropSize = (shortestSide * scale).round().clamp(1, shortestSide);
    final centerX = (image.width * centerXRatio).round();
    final centerY = (image.height * centerYRatio).round();
    final cropX =
        (centerX - cropSize / 2).round().clamp(0, image.width - cropSize);
    final cropY =
        (centerY - cropSize / 2).round().clamp(0, image.height - cropSize);

    return img.copyCrop(
      image,
      x: cropX,
      y: cropY,
      width: cropSize,
      height: cropSize,
    );
  }

  img.Image _rotateImage(img.Image image, int rotationDegrees) {
    final normalizedRotation = rotationDegrees % 360;
    if (normalizedRotation == 0) return image;
    return img.copyRotate(image, angle: normalizedRotation);
  }

  img.Image? _convertYUV420ToImage(CameraImage cameraImage) {
    try {
      final width = cameraImage.width;
      final height = cameraImage.height;
      final yPlane = cameraImage.planes[0].bytes;
      final uPlane = cameraImage.planes[1].bytes;
      final vPlane = cameraImage.planes[2].bytes;
      final yRowStride = cameraImage.planes[0].bytesPerRow;
      final uvRowStride = cameraImage.planes[1].bytesPerRow;
      final uvPixelStride = cameraImage.planes[1].bytesPerPixel ?? 1;
      final image = img.Image(width: width, height: height);

      for (int y = 0; y < height; y++) {
        for (int x = 0; x < width; x++) {
          final yIndex = y * yRowStride + x;
          final uvIndex = (y ~/ 2) * uvRowStride + (x ~/ 2) * uvPixelStride;
          final yValue = yPlane[yIndex] & 0xFF;
          final uValue = uPlane[uvIndex] & 0xFF;
          final vValue = vPlane[uvIndex] & 0xFF;

          int r = (yValue + 1.402 * (vValue - 128)).toInt();
          int g = (yValue - 0.344 * (uValue - 128) - 0.714 * (vValue - 128))
              .toInt();
          int b = (yValue + 1.772 * (uValue - 128)).toInt();

          image.setPixelRgba(
              x, y, r.clamp(0, 255), g.clamp(0, 255), b.clamp(0, 255), 255);
        }
      }
      return image;
    } catch (e) {
      developer.log('Error converting camera image: $e', error: e);
      return null;
    }
  }

  void dispose() {
    _interpreter?.close();
  }
}

class _Prediction {
  final String label;
  final double confidence;

  _Prediction(this.label, this.confidence);
}

class _CropSpec {
  final double scale;
  final double centerX;
  final double centerY;

  const _CropSpec({
    required this.scale,
    required this.centerX,
    required this.centerY,
  });
}

class _LiveInference {
  final List<double> output;
  final _CropSpec cropSpec;

  _LiveInference(this.output, this.cropSpec);
}

enum RecognitionStatus {
  detected,
  uncertain,
  background,
}

class RecognitionResult {
  final String? object;
  final double confidence;
  final double margin;
  final RecognitionStatus status;

  RecognitionResult({
    this.object,
    required this.confidence,
    this.margin = 0.0,
    RecognitionStatus? status,
  }) : status = status ?? RecognitionStatus.detected;

  RecognitionResult copyWith({
    String? object,
    double? confidence,
    double? margin,
    RecognitionStatus? status,
  }) {
    return RecognitionResult(
      object: object ?? this.object,
      confidence: confidence ?? this.confidence,
      margin: margin ?? this.margin,
      status: status ?? this.status,
    );
  }

  bool get isDetected =>
      status == RecognitionStatus.detected &&
      object != null &&
      confidence >= Labels.confidenceThresholdFor(object!);

  bool get isBackground => status == RecognitionStatus.background;

  bool get isUncertain => status == RecognitionStatus.uncertain;
}
