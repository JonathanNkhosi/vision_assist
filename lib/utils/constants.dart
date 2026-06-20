class AppConstants {
  static const String appName = 'Vision Assist';
  static const String modelPath = 'assets/model_unquant.tflite';
  static const String labelsPath = 'assets/labels.txt';

  // Model parameters
  static const int inputSize = 224;
  static const double noObjectConfidenceThreshold = 0.35;
  static const double confidenceThreshold = 0.80;
  static const double confidenceMargin = 0.0;
  static const Map<String, double> classConfidenceThresholds = {
    'bottle': 0.55,
    'cup': 0.55,
    'fifty_kwacha_note': 0.55,
    'fifty_ngwee_coin': 0.55,
    'five_hundred_kwacha_note': 0.55,
    'five_kwacha_coin': 0.55,
    'one_kwacha_coin': 0.55,
    'ten_kwacha_note': 0.55,
    'twenty_kwacha_note': 0.55,
    'two_hundred_kwacha_note': 0.55,
    'two_kwacha_coin': 0.55,
  };
  static const Map<String, double> classConfidenceMargins = {
    'bottle': 0.0,
    'cup': 0.0,
    'fifty_kwacha_note': 0.03,
    'fifty_ngwee_coin': 0.03,
    'five_hundred_kwacha_note': 0.03,
    'five_kwacha_coin': 0.03,
    'one_kwacha_coin': 0.03,
    'ten_kwacha_note': 0.03,
    'twenty_kwacha_note': 0.03,
    'two_hundred_kwacha_note': 0.03,
    'two_kwacha_coin': 0.03,
  };
  static const int identifyFrameCount = 5;

  // Find mode thresholds
  static const double findLowThreshold = 0.50;
  static const double findMediumThreshold = 0.70;
  static const double findHighThreshold = 0.85;
  static const double findPerfectThreshold = 0.95;
  static const double findAnnouncementThreshold = 0.68;
  static const double findCurrencyAnnouncementThreshold = 0.90;
  static const double findAnnouncementMargin = 0.03;
  static const double findCurrencyAnnouncementMargin = 0.08;
  static const int findStableFrameCount = 2;

  // Shared preferences keys
  static const String prefTtsRate = 'tts_rate';
  static const String prefFindModeEnabled = 'find_mode_enabled';

  // Default values
  static const double defaultTtsRate = 0.5;
  static const bool defaultFindModeEnabled = false;
}

class Labels {
  static const Map<String, String> categoryNames = {
    'fifty_ngwee_coin': 'Fifty ngwee coin',
    'one_kwacha_coin': 'One kwacha coin',
    'two_kwacha_coin': 'Two kwacha coin',
    'five_kwacha_coin': 'Five kwacha coin',
    'ten_kwacha_note': 'Ten kwacha note',
    'twenty_kwacha_note': 'Twenty kwacha note',
    'fifty_kwacha_note': 'Fifty kwacha note',
    'one_hundred_kwacha_note': 'One hundred kwacha note',
    'two_hundred_kwacha_note': 'Two hundred kwacha note',
    'five_hundred_kwacha_note': 'Five hundred kwacha note',
    'background': 'Background',
    'bottle': 'Bottle',
    'cup': 'Cup',
  };

  static String getDisplayName(String label) {
    return categoryNames[label] ?? label.replaceAll('_', ' ');
  }

  static bool isBackground(String label) {
    return label.toLowerCase().trim() == 'background';
  }

  static double confidenceThresholdFor(String label) {
    return AppConstants.classConfidenceThresholds[label] ??
        AppConstants.confidenceThreshold;
  }

  static double confidenceMarginFor(String label) {
    return AppConstants.classConfidenceMargins[label] ??
        AppConstants.confidenceMargin;
  }
}
