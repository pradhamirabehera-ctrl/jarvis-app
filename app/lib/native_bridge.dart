import 'package:flutter/services.dart';

/// Interface for all phone features Jarvis needs. The real implementation
/// talks to Android platform APIs through a MethodChannel; tests use a fake.
abstract class NativeBridge {
  /// Listen once and return the recognized text, or null if nothing heard.
  /// [onPartial] receives live partial transcription for the UI.
  Future<String?> startListening(String locale, {void Function(String)? onPartial});
  Future<void> stopListening();

  /// Speak [text] aloud; completes when speaking finishes.
  Future<void> speak(String text, String lang);
  Future<void> stopSpeaking();

  Future<bool> torch(bool on);
  Future<({int percentage, bool charging})?> battery();
  Future<void> vibrate(int ms);
  Future<bool> notify(String title, String content);
  Future<({int volume, int max})?> getVolume();
  Future<void> setVolume(int volume);
  Future<({double latitude, double longitude})?> location();
  Future<String?> takePhoto();
  Future<bool> openApp(String packageName);

  Future<String?> getPref(String key);
  Future<void> setPref(String key, String value);
  Future<bool> requestPermission(String permission);
  Future<bool> hasPermission(String permission);
}

class MethodChannelBridge implements NativeBridge {
  static const _channel = MethodChannel('jarvis/native');
  void Function(String)? _onPartial;

  MethodChannelBridge() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'partial') {
        _onPartial?.call(call.arguments as String);
      }
      return null;
    });
  }

  @override
  Future<String?> startListening(String locale,
      {void Function(String)? onPartial}) async {
    _onPartial = onPartial;
    try {
      return await _channel
          .invokeMethod<String>('startListening', {'locale': locale});
    } on PlatformException {
      return null;
    } finally {
      _onPartial = null;
    }
  }

  @override
  Future<void> stopListening() => _channel.invokeMethod('stopListening');

  @override
  Future<void> speak(String text, String lang) =>
      _channel.invokeMethod('speak', {'text': text, 'lang': lang});

  @override
  Future<void> stopSpeaking() => _channel.invokeMethod('stopSpeaking');

  @override
  Future<bool> torch(bool on) async =>
      await _channel.invokeMethod<bool>('torch', {'on': on}) ?? false;

  @override
  Future<({int percentage, bool charging})?> battery() async {
    final m = await _channel.invokeMapMethod<String, dynamic>('battery');
    if (m == null) return null;
    return (
      percentage: (m['percentage'] as num).toInt(),
      charging: m['charging'] as bool,
    );
  }

  @override
  Future<void> vibrate(int ms) => _channel.invokeMethod('vibrate', {'ms': ms});

  @override
  Future<bool> notify(String title, String content) async =>
      await _channel.invokeMethod<bool>(
          'notify', {'title': title, 'content': content}) ??
      false;

  @override
  Future<({int volume, int max})?> getVolume() async {
    final m = await _channel.invokeMapMethod<String, dynamic>('getVolume');
    if (m == null) return null;
    return (volume: (m['volume'] as num).toInt(), max: (m['max'] as num).toInt());
  }

  @override
  Future<void> setVolume(int volume) =>
      _channel.invokeMethod('setVolume', {'volume': volume});

  @override
  Future<({double latitude, double longitude})?> location() async {
    final m = await _channel.invokeMapMethod<String, dynamic>('location');
    if (m == null) return null;
    return (
      latitude: (m['latitude'] as num).toDouble(),
      longitude: (m['longitude'] as num).toDouble(),
    );
  }

  @override
  Future<String?> takePhoto() => _channel.invokeMethod<String>('takePhoto');

  @override
  Future<bool> openApp(String packageName) async =>
      await _channel.invokeMethod<bool>('openApp', {'package': packageName}) ??
      false;

  @override
  Future<String?> getPref(String key) =>
      _channel.invokeMethod<String>('getPref', {'key': key});

  @override
  Future<void> setPref(String key, String value) =>
      _channel.invokeMethod('setPref', {'key': key, 'value': value});

  @override
  Future<bool> requestPermission(String permission) async =>
      await _channel.invokeMethod<bool>(
          'requestPermission', {'permission': permission}) ??
      false;

  @override
  Future<bool> hasPermission(String permission) async =>
      await _channel.invokeMethod<bool>(
          'hasPermission', {'permission': permission}) ??
      false;
}

/// Android permission names used by Jarvis.
class Perms {
  static const recordAudio = 'android.permission.RECORD_AUDIO';
  static const fineLocation = 'android.permission.ACCESS_FINE_LOCATION';
  static const postNotifications = 'android.permission.POST_NOTIFICATIONS';
}
