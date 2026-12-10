import 'package:flutter/material.dart';

import 'gemini_service.dart';
import 'jarvis_tools.dart';
import 'native_bridge.dart';

void main() => runApp(const JarvisApp());

class JarvisApp extends StatelessWidget {
  const JarvisApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Jarvis',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.light,
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      themeMode: ThemeMode.system,
      home: const HomeScreen(),
    );
  }
}

class _Message {
  final String text;
  final bool fromUser;
  const _Message(this.text, this.fromUser);
}

enum _State { idle, listening, thinking, speaking }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _bridge = MethodChannelBridge();
  late final _tools = JarvisTools(_bridge);
  final _gemini = GeminiService();
  final _messages = <_Message>[];
  final _scroll = ScrollController();

  _State _state = _State.idle;
  String _partial = '';
  String _locale = 'hi-IN'; // 'hi-IN' or 'en-IN'
  bool _continuous = true;
  bool _stopRequested = false;
  String? _apiKey;

  @override
  void initState() {
    super.initState();
    _loadKey();
  }

  Future<void> _loadKey() async {
    final key = await _bridge.getPref('gemini_api_key');
    if (mounted) setState(() => _apiKey = (key == null || key.isEmpty) ? null : key);
  }

  void _add(String text, bool fromUser) {
    setState(() => _messages.add(_Message(text, fromUser)));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    });
  }

  bool _isHindi(String text) =>
      text.runes.any((r) => r >= 0x0900 && r <= 0x097F);

  Future<void> _say(String text) async {
    _add(text, false);
    setState(() => _state = _State.speaking);
    await _bridge.speak(text, _isHindi(text) ? 'hi' : 'en');
    if (mounted) setState(() => _state = _State.idle);
  }

  Future<void> _toggleListen() async {
    if (_state == _State.listening) {
      _stopRequested = true;
      await _bridge.stopListening();
      return;
    }
    if (_state == _State.speaking) {
      await _bridge.stopSpeaking();
      setState(() => _state = _State.idle);
      return;
    }
    if (_state != _State.idle) return;
    _stopRequested = false;
    await _conversationLoop();
  }

  Future<void> _conversationLoop() async {
    final granted = await _bridge.requestPermission(Perms.recordAudio);
    if (!granted) {
      await _say('Mic permission chahiye. Settings me Jarvis ko microphone '
          'permission dijiye.');
      return;
    }
    while (mounted && !_stopRequested) {
      setState(() {
        _state = _State.listening;
        _partial = '';
      });
      final text = await _bridge.startListening(_locale, onPartial: (p) {
        if (mounted) setState(() => _partial = p);
      });
      if (!mounted) return;
      setState(() {
        _state = _State.idle;
        _partial = '';
      });
      if (text == null || text.trim().isEmpty) {
        if (_stopRequested) break;
        _add('(Samajh nahi aaya — mic dabakar phir boliye)', false);
        break;
      }
      _add(text, true);

      // 1) Tool command?
      final toolReply = await _tools.handleTool(text);
      if (toolReply != null) {
        await _say(toolReply);
      }
      // 2) Exit?
      else if (JarvisTools.isExit(text)) {
        await _say('ठीक है, बंद कर रहा हूँ। अलविदा!');
        break;
      }
      // 3) Gemini
      else if (_apiKey == null) {
        await _say('Sawaal ke jawab ke liye Settings me apni Gemini API key '
            'daaliye. Tools bina key ke bhi chalte hain.');
        break;
      } else {
        setState(() => _state = _State.thinking);
        try {
          final reply = await _gemini.ask(_apiKey!, text);
          if (!mounted) return;
          setState(() => _state = _State.idle);
          await _say(reply);
        } on GeminiException catch (e) {
          if (!mounted) return;
          setState(() => _state = _State.idle);
          await _say(e.statusCode == 503
              ? 'Google ka server abhi busy hai. Thodi der me phir poochhiye.'
              : 'Gemini se jawab nahi mila. API key aur internet check kijiye.');
        } catch (_) {
          if (!mounted) return;
          setState(() => _state = _State.idle);
          await _say('Internet connection check kijiye.');
        }
      }
      if (!_continuous) break;
    }
    if (mounted) setState(() => _state = _State.idle);
  }

  String get _statusText => switch (_state) {
        _State.idle => 'Mic dabao aur bolo',
        _State.listening => _partial.isEmpty ? 'Sun raha hoon…' : _partial,
        _State.thinking => 'Soch raha hoon…',
        _State.speaking => 'Bol raha hoon… (rokne ke liye mic dabao)',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Jarvis'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'Settings',
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(bridge: _bridge),
                ),
              );
              _loadKey();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (_apiKey == null)
            MaterialBanner(
              content: const Text(
                  'Gemini API key nahi daali hai. Tools chalenge, lekin '
                  'sawaalon ke jawab ke liye Settings me key daalo.'),
              actions: [
                TextButton(
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => SettingsScreen(bridge: _bridge),
                      ),
                    );
                    _loadKey();
                  },
                  child: const Text('Settings'),
                ),
              ],
            ),
          Expanded(
            child: _messages.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'नमस्ते! मैं जार्विस हूँ।\n\n'
                        'Mic dabakar bolo, jaise:\n'
                        '• "Torch on karo"\n'
                        '• "Battery kitni hai?"\n'
                        '• "Bharat ki rajdhani kya hai?"\n'
                        '• "YouTube kholo"',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length,
                    itemBuilder: (context, i) {
                      final m = _messages[i];
                      final scheme = Theme.of(context).colorScheme;
                      return Align(
                        alignment: m.fromUser
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.8,
                          ),
                          decoration: BoxDecoration(
                            color: m.fromUser
                                ? scheme.primaryContainer
                                : scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(m.text),
                        ),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'hi-IN', label: Text('हिन्दी')),
                    ButtonSegment(value: 'en-IN', label: Text('English')),
                  ],
                  selected: {_locale},
                  onSelectionChanged: (s) =>
                      setState(() => _locale = s.first),
                ),
                Row(
                  children: [
                    const Text('Lagatar suno'),
                    Switch(
                      value: _continuous,
                      onChanged: (v) => setState(() => _continuous = v),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_statusText,
                style: Theme.of(context).textTheme.bodyMedium),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: FloatingActionButton.large(
              onPressed: _toggleListen,
              backgroundColor: _state == _State.listening
                  ? Theme.of(context).colorScheme.errorContainer
                  : null,
              child: Icon(
                _state == _State.listening ? Icons.stop : Icons.mic,
                size: 36,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  final NativeBridge bridge;
  const SettingsScreen({super.key, required this.bridge});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _controller = TextEditingController();
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    widget.bridge.getPref('gemini_api_key').then((key) {
      if (mounted && key != null) _controller.text = key;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Gemini API Key',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text(
              'Free key yahan se milti hai: aistudio.google.com/apikey\n'
              'Key sirf is phone me save hoti hai, kahin bheji nahi jati '
              '(sirf Google ko jawab ke liye).',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              obscureText: true,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'API key paste karo',
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.save),
              label: const Text('Save karo'),
              onPressed: () async {
                await widget.bridge
                    .setPref('gemini_api_key', _controller.text.trim());
                if (mounted) setState(() => _saved = true);
              },
            ),
            if (_saved) ...[
              const SizedBox(height: 12),
              const Text('✅ Key save ho gayi!'),
            ],
          ],
        ),
      ),
    );
  }
}
