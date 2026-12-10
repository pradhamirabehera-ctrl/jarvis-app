import 'dart:convert';
import 'dart:io';

/// Talks to the Gemini API (free tier) over HTTPS using dart:io only.
/// The user's API key is passed in from app settings and never hardcoded.
class GeminiService {
  static const model = 'gemini-3.5-flash-lite';
  static const _systemPrompt =
      'You are Jarvis, a friendly voice assistant. '
      'Reply in the same language the user speaks (Hindi, English, or Hinglish). '
      'Keep answers short (2-3 sentences) because they will be spoken aloud. '
      'Do not use markdown, bullet points, or emojis.';

  final List<String> _history = [];

  Future<String> ask(String apiKey, String userText) async {
    _history.add('User: $userText');
    final recent = _history.length > 10
        ? _history.sublist(_history.length - 10)
        : _history;
    final prompt = '$_systemPrompt\n\n${recent.join('\n')}\nJarvis:';

    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 15);
    try {
      final uri = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent');
      final request = await client.postUrl(uri);
      request.headers.set('x-goog-api-key', apiKey);
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({
        'contents': [
          {
            'parts': [
              {'text': prompt}
            ]
          }
        ]
      }));
      final response =
          await request.close().timeout(const Duration(seconds: 30));
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw GeminiException(response.statusCode);
      }
      final data = jsonDecode(body) as Map<String, dynamic>;
      final candidates = data['candidates'] as List<dynamic>;
      final parts =
          (candidates.first as Map<String, dynamic>)['content']['parts']
              as List<dynamic>;
      final reply =
          ((parts.first as Map<String, dynamic>)['text'] as String).trim();
      _history.add('Jarvis: $reply');
      return reply;
    } finally {
      client.close();
    }
  }
}

class GeminiException implements Exception {
  final int statusCode;
  GeminiException(this.statusCode);
  @override
  String toString() => 'Gemini error $statusCode';
}
