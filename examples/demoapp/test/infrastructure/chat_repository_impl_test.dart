import 'dart:convert';

import 'package:demoapp/domain/entities/chat_mode.dart';
import 'package:demoapp/domain/entities/message.dart';
import 'package:demoapp/domain/failures/failure.dart';
import 'package:demoapp/infrastructure/datasources/deepseek_source.dart';
import 'package:demoapp/infrastructure/repositories/chat_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('the mode becomes the system message ahead of the history', () async {
    late Map<String, dynamic> sent;
    final client = MockClient.streaming((request, body) async {
      sent = jsonDecode(await body.bytesToString()) as Map<String, dynamic>;
      return http.StreamedResponse(const Stream.empty(), 200);
    });
    final repository = ChatRepositoryImpl(
      DeepseekSource(client: client, apiKey: 'k'),
    );
    await repository.reply([
      const Message(role: Role.user, text: 'hi'),
      const Message(role: Role.assistant, text: 'hello'),
    ], ChatMode.goal).toList();
    final messages = (sent['messages'] as List).cast<Map<String, dynamic>>();
    expect(messages.map((m) => m['role']), ['system', 'user', 'assistant']);
    expect(messages.first['content'], ChatMode.goal.instruction);
  });

  test('a lost connection becomes a failure', () async {
    final client = MockClient.streaming((request, body) {
      throw http.ClientException('offline');
    });
    final repository = ChatRepositoryImpl(
      DeepseekSource(client: client, apiKey: 'k'),
    );
    expect(
      repository.reply(const [], ChatMode.task).toList(),
      throwsA(isA<Failure>()),
    );
  });
}
