import 'package:flutter_test/flutter_test.dart';
import 'package:jarvis/jarvis_tools.dart';
import 'package:jarvis/native_bridge.dart';

class FakeBridge implements NativeBridge {
  final calls = <String>[];

  @override
  Future<String?> startListening(String locale,
          {void Function(String)? onPartial}) async =>
      null;
  @override
  Future<void> stopListening() async {}
  @override
  Future<void> speak(String text, String lang) async {}
  @override
  Future<void> stopSpeaking() async {}
  @override
  Future<bool> torch(bool on) async {
    calls.add('torch:$on');
    return true;
  }

  @override
  Future<({int percentage, bool charging})?> battery() async =>
      (percentage: 42, charging: true);
  @override
  Future<void> vibrate(int ms) async => calls.add('vibrate');
  @override
  Future<bool> notify(String title, String content) async {
    calls.add('notify:$content');
    return true;
  }

  @override
  Future<({int volume, int max})?> getVolume() async =>
      (volume: 5, max: 15);
  @override
  Future<void> setVolume(int volume) async => calls.add('volume:$volume');
  @override
  Future<({double latitude, double longitude})?> location() async =>
      (latitude: 28.6139, longitude: 77.2090);
  @override
  Future<String?> takePhoto() async => '/tmp/photo.jpg';
  @override
  Future<bool> openApp(String packageName) async {
    calls.add('open:$packageName');
    return true;
  }

  @override
  Future<String?> getPref(String key) async => null;
  @override
  Future<void> setPref(String key, String value) async {}
  @override
  Future<bool> requestPermission(String permission) async => true;
  @override
  Future<bool> hasPermission(String permission) async => true;
}

void main() {
  late FakeBridge bridge;
  late JarvisTools tools;

  setUp(() {
    bridge = FakeBridge();
    tools = JarvisTools(bridge);
  });

  test('torch on/off in Hinglish and Hindi', () async {
    expect(await tools.handleTool('Jarvis torch on karo'), 'Torch on kar di.');
    expect(await tools.handleTool('टॉर्च बंद करो'), 'Torch band kar di.');
    expect(bridge.calls, ['torch:true', 'torch:false']);
  });

  test('battery', () async {
    expect(await tools.handleTool('battery kitni hai'),
        'Battery 42 percent hai. Charge ho rahi hai.');
  });

  test('time and date', () async {
    expect(await tools.handleTool('time kya hua hai'), contains('baje hain'));
    expect(await tools.handleTool('aaj ki date kya hai'), contains('Aaj'));
  });

  test('volume up and down', () async {
    expect(await tools.handleTool('volume badhao'),
        'Volume 7 kar diya, maximum 15 hai.');
    expect(await tools.handleTool('volume kam karo'),
        'Volume 3 kar diya, maximum 15 hai.');
  });

  test('vibrate, notification, location, photo', () async {
    expect(await tools.handleTool('phone vibrate karo'),
        'Phone vibrate kar diya.');
    expect(await tools.handleTool('notification bhejo paani peena hai'),
        'Notification bhej diya: paani peena hai');
    expect(await tools.handleTool('meri location kya hai'),
        contains('latitude 28.6139'));
    expect(await tools.handleTool('photo lo'), contains('Photo le li'));
  });

  test('open app by name in English and Hindi', () async {
    expect(await tools.handleTool('YouTube kholo'), 'youtube khol raha hoon.');
    expect(await tools.handleTool('व्हाट्सएप खोलो'), 'व्हाट्सएप khol raha hoon.');
    expect(bridge.calls,
        ['open:com.google.android.youtube', 'open:com.whatsapp']);
  });

  test('general question is not a tool', () async {
    expect(await tools.handleTool('Bharat ki rajdhani kya hai'), isNull);
  });

  test('exit words', () {
    expect(JarvisTools.isExit('बंद'), isTrue);
    expect(JarvisTools.isExit('stop'), isTrue);
    expect(JarvisTools.isExit('battery kitni hai'), isFalse);
  });
}
