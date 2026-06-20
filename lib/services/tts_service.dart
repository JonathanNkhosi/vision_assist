import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/constants.dart';
import 'dart:developer' as developer;

class TTSService {
  static final FlutterTts _flutterTts = FlutterTts();
  static String? _lastSpokenText;
  static bool _isSpeaking = false;

  static Future<void> initialize() async {
    await _setupTts();
    await _loadSettings();
  }

  static Future<void> _setupTts() async {
    await _flutterTts.setLanguage('en-US');
    await _flutterTts.setSpeechRate(AppConstants.defaultTtsRate);
    await _flutterTts.setPitch(1.0);

    _flutterTts.setCompletionHandler(() {
      _isSpeaking = false;
    });

    _flutterTts.setErrorHandler((msg) {
      developer.log('TTS Error: $msg');
      _isSpeaking = false;
    });
  }

  static Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final rate = prefs.getDouble(AppConstants.prefTtsRate) ??
        AppConstants.defaultTtsRate;
    await setSpeechRate(rate);
  }

  static Future<void> speak(String text, {bool saveToHistory = true}) async {
    if (text.isEmpty) return;

    if (saveToHistory) {
      _lastSpokenText = text;
    }

    if (_isSpeaking) {
      await _flutterTts.stop();
    }

    _isSpeaking = true;
    await _flutterTts.speak(text);
  }

  static Future<void> repeatLast() async {
    if (_lastSpokenText != null && _lastSpokenText!.isNotEmpty) {
      await speak(_lastSpokenText!, saveToHistory: false);
    } else {
      await speak('No object has been detected yet');
    }
  }

  static Future<void> setSpeechRate(double rate) async {
    await _flutterTts.setSpeechRate(rate);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(AppConstants.prefTtsRate, rate);
  }

  static Future<double> getSpeechRate() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(AppConstants.prefTtsRate) ??
        AppConstants.defaultTtsRate;
  }

  static Future<void> previewSpeed(double rate) async {
    await speak('This is speed ${(rate * 100).toInt()} percent');
  }

  static Future<void> stop() async {
    if (_isSpeaking) {
      await _flutterTts.stop();
      _isSpeaking = false;
    }
  }
}
