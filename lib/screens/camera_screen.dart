import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/ml_service.dart';
import '../services/tts_service.dart';
import '../services/audio_feedback_service.dart';
import '../utils/constants.dart';
import 'settings_screen.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  CameraDescription? _selectedCamera;
  final MLService _mlService = MLService();
  late final AnimationController _cameraSwitchController;

  bool _isProcessing = false;
  bool _isCameraInitializing = false;
  bool _isAppActive = true;

  bool _isFindModeActive = false;
  String? _targetObject;
  Timer? _findModeTimer;
  String? _lastFindAnnouncement;
  DateTime? _lastFindAnnouncementAt;
  String? _findCandidateObject;
  int _findCandidateCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cameraSwitchController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _initializeServices();
  }

  Future<void> _initializeServices() async {
    await _initializeCamera();
    await _mlService.initialize();
    await TTSService.initialize();
    await _restoreFindModePreference();

    await TTSService.speak(
        'Vision Assist ready. Double tap anywhere or double tap the large button to identify. Long press the settings button to adjust voice speed or turn on find mode.');

    setState(() {});
  }

  Future<void> _restoreFindModePreference() async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool(AppConstants.prefFindModeEnabled) ??
        AppConstants.defaultFindModeEnabled;
    if (enabled) {
      await _activateFindMode(announce: false);
    }
  }

  Future<void> _initializeCamera() async {
    if (_isCameraInitializing) return;

    _isCameraInitializing = true;
    try {
      _cameras ??= await availableCameras();
      if (_cameras == null || _cameras!.isEmpty) return;

      final camera = _selectedCamera ??
          _cameras!.firstWhere(
            (camera) => camera.lensDirection == CameraLensDirection.back,
            orElse: () => _cameras![0],
          );

      _selectedCamera = camera;
      final controller = CameraController(
        camera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );

      await controller.initialize();

      if (!mounted || !_isAppActive) {
        await controller.dispose();
        return;
      }

      await _cameraController?.dispose();
      _cameraController = controller;
      setState(() {});
    } catch (e, stackTrace) {
      debugPrint('Camera initialization error: $e');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _isCameraInitializing = false;
    }
  }

  // DOUBLE TAP - Take ONE photo and identify
  Future<void> _identifyObject() async {
    if (_isProcessing ||
        _cameraController == null ||
        !_cameraController!.value.isInitialized) {
      await TTSService.speak('Camera not ready. Please wait.');
      return;
    }

    if (_isFindModeActive) {
      await _deactivateFindMode(announce: false);
    }

    setState(() => _isProcessing = true);

    try {
      if (_cameraController!.value.isStreamingImages) {
        await _cameraController!.stopImageStream();
      }

      debugPrint('Camera taking picture for identification');
      final photo = await _cameraController!.takePicture();
      debugPrint('Camera captured photo for ML: ${photo.path}');
      final result = await _mlService.identifyImageFile(photo.path);
      debugPrint(
          'Camera ML result status=${result.status.name} object=${result.object} confidence=${(result.confidence * 100).toStringAsFixed(1)} margin=${(result.margin * 100).toStringAsFixed(1)}');
      await _saveDebugCapture(photo.path, result);

      if (result.isDetected && result.object != null) {
        final displayName = Labels.getDisplayName(result.object!);
        debugPrint('Camera speaking detected object: $displayName');
        await TTSService.speak(displayName);
      } else if (result.isBackground) {
        debugPrint('Camera speaking nothing to detect');
        await TTSService.speak('No object to detect');
      } else {
        debugPrint('Camera speaking unable to identify object');
        await TTSService.speak('Unable to identify object');
      }
    } catch (e, stackTrace) {
      debugPrint('Camera identify error: $e');
      debugPrintStack(stackTrace: stackTrace);
      await TTSService.speak('Unable to identify object');
    } finally {
      setState(() => _isProcessing = false);
      if (await _isFindModePreferred() && !_isFindModeActive) {
        await _activateFindMode(announce: false);
      }
    }
  }

  Future<void> _saveDebugCapture(
    String sourcePath,
    RecognitionResult result,
  ) async {
    try {
      final sourceFile = File(sourcePath);
      if (!await sourceFile.exists()) return;

      final appExternalDir = Directory(
        '/storage/emulated/0/Android/data/com.example.vision_assist/files/debug_captures',
      );
      final fallbackDir = Directory('${sourceFile.parent.path}/debug_captures');
      final targetDir = await _ensureWritableDirectory(
            appExternalDir,
          ) ??
          await _ensureWritableDirectory(fallbackDir);

      if (targetDir == null) {
        debugPrint('Camera could not create debug capture directory');
        return;
      }

      final label = (result.object ?? result.status.name)
          .replaceAll(RegExp(r'[^a-zA-Z0-9_]+'), '_');
      final confidence = (result.confidence * 100).round();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final targetPath =
          '${targetDir.path}/${timestamp}_${label}_${confidence}pct.jpg';
      await sourceFile.copy(targetPath);
      debugPrint('Camera saved debug capture: $targetPath');
    } catch (e) {
      debugPrint('Camera failed to save debug capture: $e');
    }
  }

  Future<Directory?> _ensureWritableDirectory(Directory directory) async {
    try {
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }
      final probe = File(
        '${directory.path}/.write_test_${DateTime.now().millisecondsSinceEpoch}',
      );
      await probe.writeAsString('ok');
      await probe.delete();
      return directory;
    } catch (_) {
      return null;
    }
  }

  // ACTIVATE FIND MODE - Continuous scanning for target object
  Future<void> _activateFindMode({
    String? target,
    bool announce = true,
  }) async {
    if (_isFindModeActive) {
      await _deactivateFindMode(announce: false);
    }

    setState(() {
      _isFindModeActive = true;
      _targetObject = target;
      _lastFindAnnouncement = null;
      _lastFindAnnouncementAt = null;
      _findCandidateObject = null;
      _findCandidateCount = 0;
    });

    final message = target != null
        ? 'Finding $target. Move phone slowly.'
        : 'Find mode activated. Move phone slowly to detect objects.';

    if (announce) {
      await TTSService.speak(message);
    }

    // Start continuous scanning
    _startFindModeScanning();
  }

  void _startFindModeScanning() {
    _findModeTimer?.cancel();

    if (_cameraController == null ||
        !_cameraController!.value.isInitialized ||
        _cameraController!.value.isStreamingImages) {
      return;
    }

    _cameraController!.startImageStream(_scanForTarget);

    if (_targetObject != null) {
      _findModeTimer = Timer(const Duration(seconds: 30), () async {
        if (_isFindModeActive) {
          await _deactivateFindMode(announce: false);
          await TTSService.speak('Find mode timeout. No object found.');
        }
      });
    }
  }

  void _scanForTarget(CameraImage image) async {
    if (!_isFindModeActive) return;
    if (_isProcessing) return;

    _isProcessing = true;

    try {
      final result = await _mlService.scanFrame(
        image,
        rotationDegrees: _cameraRotationDegrees,
      );

      if (result.isDetected && result.object != null) {
        final detectedObject = result.object!;
        final target = _targetObject?.toLowerCase().trim();
        final isReliableResult = _isReliableFindResult(result);
        final isStableReliableResult =
            isReliableResult && _recordStableFindCandidate(result);

        if (!isReliableResult) {
          _resetFindCandidate();
        }

        if (target != null &&
            isStableReliableResult &&
            (detectedObject.contains(target) ||
                target.contains(detectedObject))) {
          await _deactivateFindMode(announce: false);
          await AudioFeedbackService.playBeep();
          final displayName = Labels.getDisplayName(detectedObject);
          await TTSService.speak('Found $displayName');
        } else if (target == null &&
            isStableReliableResult &&
            _shouldAnnounceFindResult(result)) {
          _lastFindAnnouncement = _announcementKey(result);
          _lastFindAnnouncementAt = DateTime.now();
          await AudioFeedbackService.playBeep();
          await TTSService.speak(Labels.getDisplayName(detectedObject));
        }
      } else {
        _resetFindCandidate();
      }
    } catch (e) {
      // Silent fail
    } finally {
      _isProcessing = false;
    }
  }

  Future<void> _deactivateFindMode({bool announce = true}) async {
    _findModeTimer?.cancel();
    if (_cameraController?.value.isStreamingImages ?? false) {
      await _cameraController?.stopImageStream();
    }
    setState(() {
      _isFindModeActive = false;
      _targetObject = null;
      _lastFindAnnouncement = null;
      _lastFindAnnouncementAt = null;
      _findCandidateObject = null;
      _findCandidateCount = 0;
    });
    if (announce) {
      await TTSService.speak('Find mode stopped');
    }
  }

  Future<void> _toggleFindModeFromLongPress() async {
    final prefs = await SharedPreferences.getInstance();
    if (_isFindModeActive) {
      await prefs.setBool(AppConstants.prefFindModeEnabled, false);
      await _deactivateFindMode();
    } else {
      await prefs.setBool(AppConstants.prefFindModeEnabled, true);
      await _activateFindMode();
    }
  }

  bool _shouldAnnounceFindResult(RecognitionResult result) {
    final lastTime = _lastFindAnnouncementAt;
    if (_lastFindAnnouncement != _announcementKey(result)) return true;
    if (lastTime == null) return true;
    return DateTime.now().difference(lastTime) > const Duration(seconds: 5);
  }

  String _announcementKey(RecognitionResult result) {
    return result.object ?? '';
  }

  bool _isReliableFindResult(RecognitionResult result) {
    final object = result.object;
    if (object == null || Labels.isBackground(object)) return false;

    final requiredConfidence = _isCurrencyLabel(object)
        ? AppConstants.findCurrencyAnnouncementThreshold
        : AppConstants.findAnnouncementThreshold;
    final requiredMargin = _isCurrencyLabel(object)
        ? AppConstants.findCurrencyAnnouncementMargin
        : AppConstants.findAnnouncementMargin;

    return result.confidence >= requiredConfidence &&
        result.margin >= requiredMargin;
  }

  bool _recordStableFindCandidate(RecognitionResult result) {
    final detectedObject = result.object;
    if (detectedObject == null) return false;

    if (_findCandidateObject == detectedObject) {
      _findCandidateCount += 1;
    } else {
      _findCandidateObject = detectedObject;
      _findCandidateCount = 1;
    }

    return _findCandidateCount >= AppConstants.findStableFrameCount;
  }

  void _resetFindCandidate() {
    _findCandidateObject = null;
    _findCandidateCount = 0;
  }

  bool _isCurrencyLabel(String label) {
    return label.contains('kwacha') || label.contains('ngwee');
  }

  Future<void> _openSettings() async {
    var findModeEnabled = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );

    findModeEnabled ??= await _isFindModePreferred();

    if (findModeEnabled && !_isFindModeActive) {
      await _activateFindMode();
    } else if (!findModeEnabled && _isFindModeActive) {
      await _deactivateFindMode();
    }
  }

  Future<bool> _isFindModePreferred() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(AppConstants.prefFindModeEnabled) ??
        AppConstants.defaultFindModeEnabled;
  }

  int get _cameraRotationDegrees {
    return _cameraController?.description.sensorOrientation ?? 0;
  }

  Future<void> _switchCamera() async {
    if (_cameras == null || _cameras!.length < 2) {
      await TTSService.speak('Only one camera available');
      return;
    }

    final wasFindModeActive = _isFindModeActive;
    final target = _targetObject;
    if (_cameraController?.value.isStreamingImages ?? false) {
      await _cameraController?.stopImageStream();
    }

    final currentLens = _cameraController!.description.lensDirection;
    final newLens = currentLens == CameraLensDirection.front
        ? CameraLensDirection.back
        : CameraLensDirection.front;

    final newCamera = _cameras!.firstWhere(
      (c) => c.lensDirection == newLens,
      orElse: () => _cameras![0],
    );

    await _cameraController!.dispose();
    _selectedCamera = newCamera;
    _cameraController = CameraController(
      newCamera,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.yuv420,
    );
    await _cameraController!.initialize();

    setState(() {});
    if (wasFindModeActive) {
      _isFindModeActive = false;
      await _activateFindMode(target: target, announce: false);
    }
    _cameraSwitchController.forward(from: 0);
    final cameraName =
        newLens == CameraLensDirection.front ? 'front camera' : 'back camera';
    await TTSService.speak('Switched to $cameraName');
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;

    if (state == AppLifecycleState.resumed) {
      _isAppActive = true;
      _resumeCamera();
    } else if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _isAppActive = false;
      _pauseCamera();
    }
  }

  Future<void> _pauseCamera() async {
    _findModeTimer?.cancel();
    _findModeTimer = null;

    final controller = _cameraController;
    if (controller == null) return;

    if (mounted) {
      setState(() => _cameraController = null);
    } else {
      _cameraController = null;
    }

    try {
      if (controller.value.isInitialized &&
          controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }
      await controller.dispose();
    } catch (e) {
      debugPrint('Camera pause error: $e');
    }
  }

  Future<void> _resumeCamera() async {
    if (_cameraController?.value.isInitialized ?? false) return;

    await _initializeCamera();

    if (_isFindModeActive && mounted) {
      _startFindModeScanning();
    }
  }

  Widget _buildCameraPreview() {
    final controller = _cameraController!;
    final previewSize = controller.value.previewSize;

    if (previewSize == null) {
      return CameraPreview(controller);
    }

    final isPortrait =
        MediaQuery.orientationOf(context) == Orientation.portrait;
    final previewWidth = isPortrait ? previewSize.height : previewSize.width;
    final previewHeight = isPortrait ? previewSize.width : previewSize.height;

    return LayoutBuilder(
      builder: (context, constraints) {
        return ClipRect(
          child: SizedBox(
            width: constraints.maxWidth,
            height: constraints.maxHeight,
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: previewWidth,
                height: previewHeight,
                child: CameraPreview(controller),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ready =
        _cameraController != null && _cameraController!.value.isInitialized;

    return Scaffold(
      backgroundColor: const Color(0xFF050807),
      body: GestureDetector(
        onDoubleTap: _identifyObject,
        onLongPress: _toggleFindModeFromLongPress,
        behavior: HitTestBehavior.opaque,
        child: Stack(
          children: [
            if (ready)
              Positioned.fill(child: _buildCameraPreview())
            else
              const ColoredBox(color: Color(0xFF050807)),

            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.62),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.82),
                    ],
                    stops: const [0, 0.45, 1],
                  ),
                ),
              ),
            ),

            Center(
              child: IgnorePointer(
                child: Container(
                  width: 238,
                  height: 238,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: _isFindModeActive
                          ? const Color(0xFF4DE7B3)
                          : Colors.white.withValues(alpha: 0.85),
                      width: 3,
                    ),
                    borderRadius: BorderRadius.circular(119),
                  ),
                  child: Center(
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Find mode overlay
            if (_isFindModeActive)
              Positioned(
                top: 118,
                left: 20,
                right: 20,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF102821).withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: const Color(0xFF4DE7B3).withValues(alpha: 0.48),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.search, color: Color(0xFF4DE7B3)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _targetObject == null
                                ? 'Find mode scanning'
                                : 'Finding ${_targetObject!}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.4),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            Positioned(
              top: 44,
              left: 20,
              right: 20,
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Vision Assist',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _isFindModeActive
                                ? 'Move slowly for live detection'
                                : 'Double tap to identify',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _circleAction(
                    icon: Icons.settings,
                    label: 'Settings. Long press to open settings.',
                    onTap: () => TTSService.speak(
                      'Long press this icon to open settings',
                      saveToHistory: false,
                    ),
                    onLongPress: _openSettings,
                  ),
                  const SizedBox(width: 10),
                  Semantics(
                    button: true,
                    label: 'Switch camera. Long press to change camera.',
                    child: GestureDetector(
                      onTap: () => TTSService.speak(
                        'Long press this icon to switch camera',
                        saveToHistory: false,
                      ),
                      onLongPress: _switchCamera,
                      child: Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.62),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.22),
                          ),
                        ),
                        child: RotationTransition(
                          turns: Tween<double>(begin: 0, end: 1).animate(
                            CurvedAnimation(
                              parent: _cameraSwitchController,
                              curve: Curves.easeOut,
                            ),
                          ),
                          child: const Icon(
                            Icons.cameraswitch,
                            color: Colors.white,
                            size: 27,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            Positioned(
              bottom: 28,
              left: 20,
              right: 20,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF07110F).withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(8),
                  border:
                      Border.all(color: Colors.white.withValues(alpha: 0.1)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isFindModeActive ? 'Live scan active' : 'Ready',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _isFindModeActive
                                ? 'Long press Settings to turn find mode off.'
                                : 'Double tap the button for one clear result.',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Semantics(
                      button: true,
                      label: 'Capture and identify object. Double tap.',
                      child: GestureDetector(
                        onTap: () => TTSService.speak(
                          'Double tap this button to identify',
                          saveToHistory: false,
                        ),
                        onDoubleTap: _identifyObject,
                        child: Container(
                          width: 84,
                          height: 84,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.black, width: 4),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.4),
                                blurRadius: 18,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: Icon(
                            _isProcessing && !_isFindModeActive
                                ? Icons.hourglass_top
                                : Icons.camera_alt,
                            color: Colors.black,
                            size: 38,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (_isProcessing && !_isFindModeActive)
              Container(
                color: Colors.black54,
                child: const Center(
                  child: CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _circleAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.62),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          ),
          child: Icon(icon, color: Colors.white, size: 27),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _isAppActive = false;
    _findModeTimer?.cancel();
    _cameraController?.dispose();
    _cameraSwitchController.dispose();
    _mlService.dispose();
    AudioFeedbackService.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
