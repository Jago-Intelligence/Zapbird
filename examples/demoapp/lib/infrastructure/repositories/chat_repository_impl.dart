import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../domain/entities/chat_mode.dart';
import '../../domain/entities/message.dart';
import '../../domain/failures/failure.dart';
import '../../domain/repositories/chat_repository.dart';
import '../datasources/deepseek_source.dart';

class ChatRepositoryImpl implements ChatRepository {
  const ChatRepositoryImpl(this._source);

  final DeepseekSource _source;

  @override
  Stream<String> reply(List<Message> history, ChatMode mode) async* {
    try {
      final pieces = _source.stream(_payload(history, mode));
      await for (final piece in pieces) {
        yield piece;
      }
    } on SocketException {
      throw const Failure('No internet connection.');
    } on http.ClientException {
      throw const Failure('No internet connection.');
    }
  }

  List<Map<String, String>> _payload(List<Message> history, ChatMode mode) {
    return [
      {'role': 'system', 'content': mode.instruction},
      for (final message in history)
        {'role': message.role.name, 'content': message.text},
    ];
  }
}
