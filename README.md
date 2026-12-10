# Jarvis — Free Voice Assistant (Android APK)

A Hindi/English voice assistant app for Android, built with Flutter.
Tap the mic, speak, and Jarvis answers aloud — or does phone tasks for you.

## Features

- 🎙️ Voice chat in Hindi, English and Hinglish (Android speech recognition)
- 🧠 Answers from Google Gemini (free tier, model `gemini-3.5-flash-lite`)
- 🔊 Spoken replies (Android text-to-speech, Hindi + English voices)
- 🛠️ Phone tools by voice:
  - Torch on/off — *"Torch on karo"*
  - Battery level — *"Battery kitni hai?"*
  - Time / date — *"Time kya hua hai?"*
  - Volume up/down — *"Volume badhao"*
  - Vibrate — *"Phone vibrate karo"*
  - Notification — *"Notification bhejo paani peena hai"*
  - Open apps — *"YouTube kholo"*, *"व्हाट्सएप खोलो"*
  - Location — *"Meri location kya hai?"*
  - Photo — *"Photo lo"*
- 🔁 Continuous listening mode (Jarvis keeps listening after each reply;
  say *"बंद"* or *"stop"* to end)
- 🌗 Material Design 3, light + dark mode

Tools work without an API key. Voice recognition and Gemini answers need
internet; text-to-speech works offline with downloaded voices.

## Setup

1. Install the APK (see *Build* below).
2. Get a free Gemini API key from <https://aistudio.google.com/apikey>
   (no credit card needed).
3. Open Jarvis → **Settings** → paste the key → **Save**.
   The key is stored only on your phone, never in this code.
4. Allow microphone permission when asked. Location/notification
   permissions are asked only when you use those tools.

## Build

### GitHub Actions (cloud, no computer needed)

Every push to `main` builds a debug APK. Download the
`jarvis-debug-apk` artifact from the Actions tab, unzip it, and install
`app-debug.apk` on your phone.

### Locally

Requirements: Flutter 3.50.2, JDK 17, Android SDK.

```bash
cd app
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
# APK: build/app/outputs/flutter-apk/app-debug.apk
```

## How it works

Zero third-party Flutter plugins. Speech recognition, TTS and all phone
tools use Android platform APIs through a MethodChannel
(`app/android/app/src/main/kotlin/com/jarvis/app/MainActivity.kt`).
Gemini is called over HTTPS with `dart:io` HttpClient
(`app/lib/gemini_service.dart`). Tool commands are matched locally first
(`app/lib/jarvis_tools.dart`); anything else goes to Gemini.

## Privacy

- Your API key stays in the app's private storage on your phone.
- Voice audio goes to Google's speech service for recognition (same as
  the keyboard mic). Questions go to the Gemini API with your key.
- No analytics, no ads, no accounts.
