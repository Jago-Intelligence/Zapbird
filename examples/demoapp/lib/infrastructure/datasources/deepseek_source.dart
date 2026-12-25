import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/failures/failure.dart';

class DeepseekSource {
  const DeepseekSource({
    required this.client,
    required this.apiKey,
    this.model = 'deepseek-chat',
  });

  final http.Client client;
  final String apiKey;
  final String model;

  static final _endpoint = Uri.parse(
    'https://api.deepseek.com/chat/completions',
  );

  Stream<String> stream(List<Map<String, String>> messages) async* {
    final request = http.Request('POST', _endpoint)
      ..headers.addAll({
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
      })
      ..body = jsonEncode({
        'model': model,
        'messages': messages,
        'stream': true,
      });
    final response = await client.send(request);
    if (response.statusCode != 200) {
      throw Failure(await _errorMessage(response));
    }
    final lines = response.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in lines) {
      final delta = _delta(line);
      if (delta == null) continue;
      if (delta == _done) return;
      yield delta;
    }
  }

  static const _done = '\u0000done';

  String? _delta(String line) {
    if (!line.startsWith('data:')) return null;
    final data = line.substring(5).trim();
    if (data == '[DONE]') return _done;
    final json = jsonDecode(data) as Map<String, dynamic>;
    final choices = json['choices'] as List<dynamic>;
    if (choices.isEmpty) return null;
    final delta = (choices.first as Map<String, dynamic>)['delta'];
    final text = (delta as Map<String, dynamic>)['content'];
    return text is String && text.isNotEmpty ? text : null;
  }

  Future<String> _errorMessage(http.StreamedResponse response) async {
    final body = await response.stream.bytesToString();
    try {
      final error = (jsonDecode(body) as Map<String, dynamic>)['error'];
      return (error as Map<String, dynamic>)['message'] as String;
    } on Object {
      return 'The assistant is unavailable (${response.statusCode}).';
    }
  }
}
