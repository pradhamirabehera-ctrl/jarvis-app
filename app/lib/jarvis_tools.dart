import 'native_bridge.dart';

/// Phone-tool commands, ported from the Termux version of Jarvis.
/// [handleTool] returns a spoken reply if [text] was a tool command,
/// or null if it should go to Gemini instead.
class JarvisTools {
  final NativeBridge bridge;
  JarvisTools(this.bridge);

  static const apps = <String, String>{
    'youtube': 'com.google.android.youtube',
    'यूट्यूब': 'com.google.android.youtube',
    'whatsapp': 'com.whatsapp',
    'व्हाट्सएप': 'com.whatsapp',
    'chrome': 'com.android.chrome',
    'क्रोम': 'com.android.chrome',
    'instagram': 'com.instagram.android',
    'इंस्टाग्राम': 'com.instagram.android',
    'telegram': 'org.telegram.messenger',
    'टेलीग्राम': 'org.telegram.messenger',
    'facebook': 'com.facebook.katana',
    'फेसबुक': 'com.facebook.katana',
    'gmail': 'com.google.android.gm',
    'जीमेल': 'com.google.android.gm',
    'maps': 'com.google.android.apps.maps',
    'मैप': 'com.google.android.apps.maps',
    'photos': 'com.google.android.apps.photos',
    'gallery': 'com.google.android.apps.photos',
    'गैलरी': 'com.google.android.apps.photos',
    'settings': 'com.android.settings',
    'सेटिंग': 'com.android.settings',
    'spotify': 'com.spotify.music',
    'calculator': 'com.google.android.calculator',
    'कैलकुलेटर': 'com.google.android.calculator',
    'clock': 'com.google.android.deskclock',
    'घड़ी': 'com.google.android.deskclock',
    'files': 'com.google.android.documentsui',
    'फाइल': 'com.google.android.documentsui',
    'play store': 'com.android.vending',
    'प्ले स्टोर': 'com.android.vending',
  };

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];
  static const _weekdays = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday',
  ];

  bool _has(String t, List<String> words) => words.any(t.contains);

  Future<String?> handleTool(String text) async {
    final t = text.toLowerCase();

    // 1) Torch
    if (_has(t, ['torch', 'टॉर्च', 'flashlight', 'फ्लैशलाइट'])) {
      if (_has(t, ['off', 'band', 'बंद', 'bujhao', 'बुझाओ'])) {
        await bridge.torch(false);
        return 'Torch band kar di.';
      }
      await bridge.torch(true);
      return 'Torch on kar di.';
    }

    // 2) Battery
    if (_has(t, ['battery', 'बैटरी', 'charge kitna', 'चार्ज'])) {
      final b = await bridge.battery();
      if (b == null || b.percentage < 0) {
        return 'Battery ki jaankari nahi mil paayi.';
      }
      final charging = b.charging ? ' Charge ho rahi hai.' : '';
      return 'Battery ${b.percentage} percent hai.$charging';
    }

    // 3) Time / Date
    if (_has(t, ['time', 'समय', 'baje', 'बजे', 'kitna baja', 'कितना बजा'])) {
      final now = DateTime.now();
      final hour12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
      final ampm = now.hour < 12 ? 'AM' : 'PM';
      final minute = now.minute.toString().padLeft(2, '0');
      return 'Abhi $hour12:$minute $ampm baje hain.';
    }
    if (_has(t, ['date', 'तारीख', 'tarikh', 'aaj ka din', 'आज का दिन'])) {
      final now = DateTime.now();
      return 'Aaj ${now.day} ${_months[now.month - 1]} ${now.year}, '
          '${_weekdays[now.weekday - 1]} hai.';
    }

    // 4) Volume
    if (_has(t, ['volume', 'वॉल्यूम', 'awaz', 'आवाज़', 'awaaz'])) {
      final v = await bridge.getVolume();
      if (v == null) return 'Volume ki jaankari nahi mil paayi.';
      final int next;
      if (_has(t, ['full', 'max', 'zyada se zyada'])) {
        next = v.max;
      } else if (_has(t, ['mute', 'band', 'बंद', 'zero'])) {
        next = 0;
      } else if (_has(t, ['kam', 'कम', 'down', 'ghatao', 'धीरे'])) {
        next = (v.volume - 2).clamp(0, v.max);
      } else {
        next = (v.volume + 2).clamp(0, v.max);
      }
      await bridge.setVolume(next);
      return 'Volume $next kar diya, maximum ${v.max} hai.';
    }

    // 5) Vibrate
    if (_has(t, ['vibrate', 'वाइब्रेट', 'kampa', 'कंपन', 'hilao', 'हिलाओ'])) {
      await bridge.vibrate(1000);
      return 'Phone vibrate kar diya.';
    }

    // 6) Notification
    if (_has(t, ['notification', 'नोटिफिकेशन'])) {
      var msg = 'Jarvis ki taraf se reminder';
      final parts = text.split(RegExp(r'bhejo|भेजो|send|:', caseSensitive: false));
      if (parts.length > 1 && parts.last.trim().isNotEmpty) {
        msg = parts.last.trim();
      }
      final granted = await bridge.requestPermission(Perms.postNotifications);
      final ok = granted && await bridge.notify('Jarvis', msg);
      return ok
          ? 'Notification bhej diya: $msg'
          : 'Notification permission nahi mili. Settings me Jarvis ko notification permission dijiye.';
    }

    // 7) Location
    if (_has(t, ['location', 'लोकेशन', 'kahan hoon', 'कहाँ हूँ', 'kaha hu'])) {
      final granted = await bridge.requestPermission(Perms.fineLocation);
      final loc = granted ? await bridge.location() : null;
      if (loc == null) {
        return 'Location nahi mil paayi. Jarvis ko location permission dijiye.';
      }
      return 'Aapki location latitude ${loc.latitude.toStringAsFixed(4)}, '
          'longitude ${loc.longitude.toStringAsFixed(4)} hai.';
    }

    // 8) Photo
    if (_has(t, ['photo', 'फोटो', 'tasveer', 'तस्वीर', 'selfie', 'सेल्फी'])) {
      final path = await bridge.takePhoto();
      return path != null
          ? 'Photo le li, save ho gayi.'
          : 'Photo nahi ho paayi.';
    }

    // 9) Open app
    if (_has(t, ['kholo', 'खोलो', 'open', 'chalao', 'चलाओ', 'start karo'])) {
      for (final entry in apps.entries) {
        if (t.contains(entry.key)) {
          final ok = await bridge.openApp(entry.value);
          return ok
              ? '${entry.key} khol raha hoon.'
              : '${entry.key} app phone me nahi mili.';
        }
      }
      return 'Kaunsi app kholun? Naam boliye, jaise YouTube ya WhatsApp.';
    }

    return null; // not a tool command -> ask Gemini
  }

  /// Exit words, checked after tools so "torch band karo" still works.
  static bool isExit(String text) {
    final t = text.toLowerCase();
    return ['stop', 'band', 'बंद', 'रुको', 'bye', 'exit', 'quit']
        .any(t.contains);
  }
}
