# Vision Assist

### AI-Powered Offline Object & Zambian Currency Recognition for Assistive Living

Vision Assist is an AI-enhanced Android mobile application designed to assist visually impaired users in identifying selected everyday objects and Zambian currency using a smartphone camera.

The application combines computer vision, on-device machine learning, and text-to-speech to provide spoken recognition results without requiring an internet connection.

---

## 📱 Screenshots

### 1. Main Camera & Find Mode
<!-- Add Screenshot 1 here -->

![Vision Assist - Find Mode](project_1.jpeg)

---

### 2. Object & Currency Recognition
<!-- Add Screenshot 2 here -->

![Vision Assist - Recognition](project_2.jpeg)

---

### 3. Accessibility Settings
<!-- Add Screenshot 3 here -->

![Vision Assist - Settings](project_4.jpeg)

---

## ✨ Features

- 📷 Camera-based object and currency recognition
- 🤖 On-device AI inference using TensorFlow Lite
- 🔊 Text-to-speech feedback
- 📴 Offline operation
- 🔎 Find Mode for continuous camera scanning
- 👆 Double-tap object identification
- 🗣️ Adjustable speech speed
- 🔄 Front and back camera switching
- ♿ High-contrast interface designed with accessibility in mind
- 🔔 Audio feedback during recognition
- 💾 Local storage of user preferences

---

## 🧠 Supported Recognition Classes

The current model supports 13 classes:

- Bottle
- Cup
- Fifty Ngwee Coin
- One Kwacha Coin
- Two Kwacha Coin
- Five Kwacha Coin
- Ten Kwacha Note
- Twenty Kwacha Note
- Fifty Kwacha Note
- One Hundred Kwacha Note
- Two Hundred Kwacha Note
- Five Hundred Kwacha Note
- Background

---

## 🤖 AI Model

Vision Assist uses a custom image classification model trained on a localized dataset containing everyday objects and Zambian currency.

### Model Performance

| Metric | Result |
|---|---:|
| Training Images | 3,447 |
| Validation Images | 603 |
| Number of Classes | 13 |
| Training Accuracy | 99.25% |
| Validation Accuracy | **97.18%** |

The model is exported to **TensorFlow Lite** and bundled directly with the Android application, allowing inference to take place locally on the device.

---

## 🏗️ Technology Stack

| Technology | Purpose |
|---|---|
| Flutter | Mobile application development |
| Dart | Application programming language |
| TensorFlow | Model training and evaluation |
| TensorFlow Lite | On-device AI inference |
| Camera Package | Camera preview, capture and image streaming |
| flutter_tts | Text-to-speech feedback |
| audioplayers | Audio feedback |
| shared_preferences | Local user preferences |
| permission_handler | Camera and microphone permissions |
| Visual Studio Code | Development environment |

---

## ⚙️ How It Works

### Single Identification

The user points the smartphone camera toward an object and double-taps the screen or uses the capture button.

The application:

1. Captures an image.
2. Pre-processes the image.
3. Runs the TensorFlow Lite model locally.
4. Determines the predicted class.
5. Provides the result through text-to-speech.

### Find Mode

Find Mode continuously processes camera frames and announces supported objects detected in the user's surroundings.

Confidence thresholds are applied to reduce repeated or unreliable announcements.

---

## ♿ Accessibility

Vision Assist was designed with minimal visual interaction in mind.

The application includes:

- Large controls
- High-contrast interface
- Spoken instructions
- Text-to-speech recognition results
- Adjustable speech speed
- Double-tap interaction
- Find Mode
- Audio feedback

The goal is to allow users to interact with the core functionality without depending heavily on visual feedback.

---

## 🔐 Offline & Privacy

Vision Assist performs AI inference directly on the Android device.

The trained model and class labels are bundled with the application, meaning recognition does not require cloud-based processing or an internet connection.

This approach:

- Reduces dependence on internet connectivity
- Reduces latency
- Helps preserve user privacy
- Makes the application more suitable for low-connectivity environments

---

## 🧪 Testing

The application was tested against several functional requirements, including:

- Application launch and initialization
- Double-tap identification
- Find Mode
- Audio feedback
- Voice speed adjustment
- Camera switching
- Handling unsupported/uncertain objects
- Currency false-positive control

The implemented test cases passed during system testing.

---

## ⚠️ Limitations

Vision Assist is currently limited to the classes included in its training dataset.

Recognition performance can be affected by:

- Lighting conditions
- Camera focus
- Motion blur
- Object distance
- Object visibility
- Similar-looking currency denominations
- Dataset variety

The current system performs image classification rather than full object detection, meaning it does not provide bounding boxes or precise object locations.

---

## 🚀 Future Improvements

Potential future improvements include:

- Expanding the dataset with more objects and environmental conditions
- Implementing object detection using models such as YOLO-TFLite
- Adding more household items and packaged products
- Adding OCR for reading labels
- Improving voice-command functionality
- Conducting usability testing with visually impaired users
- Supporting installation and testing across a wider range of Android devices

---

## 🎓 Project Information

**Project:** AI-Enhanced Object Recognition for Everyday Living  
**Application:** Vision Assist  
**Program:** Bachelor of Science in Computer Science  
**Institution:** Mulungushi University  
**Academic Year:** 2025/2026

This project was developed as a final-year Computer Science capstone project.

---

## 👨‍💻 Developer

**Jonathan Mumba**

Computer Science | Mobile Development | AI & Computer Vision

---

## 📄 License

This project is currently provided for educational and demonstration purposes.
