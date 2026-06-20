import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/tts_service.dart';
import '../utils/constants.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  double _speechRate = AppConstants.defaultTtsRate;
  bool _findModeEnabled = AppConstants.defaultFindModeEnabled;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final rate = await TTSService.getSpeechRate();
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _speechRate = rate;
      _findModeEnabled = prefs.getBool(AppConstants.prefFindModeEnabled) ??
          AppConstants.defaultFindModeEnabled;
    });
  }

  Future<void> _setFindModeEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AppConstants.prefFindModeEnabled, value);
    setState(() => _findModeEnabled = value);
    await TTSService.speak(
      value
          ? 'Find mode enabled. Move the camera slowly to detect objects.'
          : 'Find mode disabled.',
      saveToHistory: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF07110F),
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: const Color(0xFF0D1F1B),
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _settingsPanel(
              icon: Icons.record_voice_over,
              title: 'Voice Speed',
              subtitle: 'Adjust how quickly spoken results are read aloud.',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.slow_motion_video,
                        color: Colors.white70,
                      ),
                      Expanded(
                        child: Slider(
                          value: _speechRate,
                          min: 0.3,
                          max: 1.5,
                          divisions: 12,
                          label: '${(_speechRate * 100).round()}%',
                          onChanged: (value) async {
                            setState(() => _speechRate = value);
                            await TTSService.setSpeechRate(value);
                          },
                        ),
                      ),
                      const Icon(Icons.speed, color: Colors.white70),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: () => TTSService.previewSpeed(_speechRate),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Preview'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _settingsPanel(
              icon: Icons.search,
              title: 'Find Mode',
              subtitle:
                  'Continuously detect objects while you slowly move the camera.',
              trailing: Switch(
                value: _findModeEnabled,
                onChanged: _setFindModeEnabled,
              ),
              child: Text(
                _findModeEnabled
                    ? 'Active. Return to the camera and scan your surroundings.'
                    : 'Off. Turn this on for real-time object announcements.',
                style: const TextStyle(color: Colors.white70, fontSize: 15),
              ),
            ),
            const SizedBox(height: 12),
            _settingsPanel(
              icon: Icons.info_outline,
              title: 'About',
              subtitle: 'Vision Assist v1.0',
              child: const Text(
                'Recognizable items: Zambian coins and notes, bottle, and cup.\n\n'
                'Gestures: double tap to identify, long press for instructions.',
                style: TextStyle(color: Colors.white70, fontSize: 15),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () {
                TTSService.speak('Settings closed', saveToHistory: false);
                Navigator.pop(context, _findModeEnabled);
              },
              icon: const Icon(Icons.check),
              label: const Text('Done'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 54),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _settingsPanel({
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF102821),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x14FFFFFF)),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0x2927D39B),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, color: const Color(0xFF4DE7B3)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
          if (child is! SizedBox) ...[
            const SizedBox(height: 14),
            child,
          ],
        ],
      ),
    );
  }
}
