import 'dart:convert';

import 'package:demoapp/domain/failures/failure.dart';
import 'package:demoapp/infrastructure/datasources/deepseek_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String event(String text) {
  return 'data: ${jsonEncode({
    'choices': [
      {
        'delta': {'content': text},
      },
    ],
  })}\n\n';
}

DeepseekSource source(MockClient client) {
  return DeepseekSource(client: client, apiKey: 'test-key');
}

void main() {
  test('joins the pieces of a streamed answer', () async {
    final client = MockClient.streaming((request, body) async {
      final lines = [event('Hel'), event('lo'), 'data: [DONE]\n\n'];
      return http.StreamedResponse(
        Stream.fromIterable(lines.map(utf8.encode)),
        200,
      );
    });
    expect(await source(client).stream([]).join(), 'Hello');
  });

  test('sends the key, the model and the messages', () async {
    late http.BaseRequest seen;
    late String sent;
    final client = MockClient.streaming((request, body) async {
      seen = request;
      sent = await body.bytesToString();
      return http.StreamedResponse(const Stream.empty(), 200);
    });
    await source(client).stream([
      {'role': 'user', 'content': 'hi'},
    ]).toList();
    expect(seen.headers['Authorization'], 'Bearer test-key');
    final json = jsonDecode(sent) as Map<String, dynamic>;
    expect(json['model'], 'deepseek-chat');
    expect(json['stream'], isTrue);
    expect((json['messages'] as List).single['content'], 'hi');
  });

  test('skips lines that carry no text', () async {
    final client = MockClient.streaming((request, body) async {
      final lines = [
        ': keep-alive\n',
        'data: {"choices":[{"delta":{"role":"assistant"}}]}\n',
        event('ok'),
        'data: {"choices":[]}\n',
      ];
      return http.StreamedResponse(
        Stream.fromIterable(lines.map(utf8.encode)),
        200,
      );
    });
    expect(await source(client).stream([]).join(), 'ok');
  });

  test('turns an error answer into a failure with its message', () async {
    final client = MockClient.streaming((request, body) async {
      final error = jsonEncode({
        'error': {'message': 'Authentication Fails'},
      });
      return http.StreamedResponse(Stream.value(utf8.encode(error)), 401);
    });
    expect(
      source(client).stream([]).toList(),
      throwsA(
        isA<Failure>().having(
          (f) => f.message,
          'message',
          'Authentication Fails',
        ),
      ),
    );
  });

  test('an unreadable error body still gives a message', () async {
    final client = MockClient.streaming((request, body) async {
      return http.StreamedResponse(Stream.value(utf8.encode('<html>')), 502);
    });
    expect(
      source(client).stream([]).toList(),
      throwsA(
        isA<Failure>().having((f) => f.message, 'message', contains('502')),
      ),
    );
  });
}
