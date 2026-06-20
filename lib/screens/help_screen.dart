import 'package:flutter/material.dart';
import '../services/tts_service.dart';

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.deepPurple.shade900,
      appBar: AppBar(
        title: const Text('Help & Instructions'),
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildHelpSection(
            'Gestures',
            [
              '- Double tap anywhere: Identify object in camera view',
              '- Two-finger double tap: Repeat last identified object',
              '- Long press: Turn Find Mode on or off',
            ],
          ),
          const SizedBox(height: 16),
          _buildHelpSection(
            'Find Mode',
            [
              '- System searches for your target object',
              '- Beep and vibration feedback as you get closer',
              '- Solid feedback when object is centered',
              '- Double tap to identify once found',
            ],
          ),
          const SizedBox(height: 16),
          _buildHelpSection(
            'Recognizable Items',
            [
              '- Coins: 50 ngwee, 1 kwacha, 2 kwacha, 5 kwacha',
              '- Notes: 10, 20, 50, 500 kwacha',
              '- Objects: Bottle, Cup',
            ],
          ),
          const SizedBox(height: 16),
          _buildHelpSection(
            'Tips for Best Results',
            [
              '- Ensure good lighting',
              '- Hold phone steady when identifying',
              '- Center the object in frame',
              '- Move phone slowly in Find Mode',
            ],
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () {
              TTSService.speak('Help menu closed');
              Navigator.pop(context);
            },
            icon: const Icon(Icons.close),
            label: const Text('Close Help'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.deepPurpleAccent,
              minimumSize: const Size(double.infinity, 50),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHelpSection(String title, List<String> items) {
    return Card(
      color: Colors.deepPurple.shade800,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            ...items.map((item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    item,
                    style: const TextStyle(color: Colors.white70, fontSize: 16),
                  ),
                )),
          ],
        ),
      ),
    );
  }
}
