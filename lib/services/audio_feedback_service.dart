import 'package:audioplayers/audioplayers.dart';
import 'dart:developer' as developer;

class AudioFeedbackService {
  static final AudioPlayer _audioPlayer = AudioPlayer();

  static Future<void> playBeep() async {
    try {
      await _audioPlayer.play(AssetSource('sounds/beep.mp3'), volume: 0.8);
    } catch (e) {
      developer.log('Error playing beep', error: e);
    }
  }

  static Future<void> playBeepWithFrequency(
      int frequency, int durationMs) async {
    // Using single beep for all feedback
    await playBeep();
  }

  static void dispose() {
    _audioPlayer.dispose();
  }
}
