import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../application/usecases/announce_answer.dart';
import '../../application/usecases/save_conversation.dart';
import '../../application/usecases/send_message.dart';
import '../../domain/entities/chat_mode.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../../domain/failures/failure.dart';
import '../haptics.dart';

class ChatController extends ChangeNotifier {
  ChatController({
    required SendMessage send,
    required AnnounceAnswer announce,
    required SaveConversation save,
  }) : _send = send,
       _announce = announce,
       _save = save;

  final SendMessage _send;
  final AnnounceAnswer _announce;
  final SaveConversation _save;
  final List<Message> _messages = [];

  ChatMode _mode = ChatMode.task;
  String _id = _newId();
  bool _sending = false;
  String? _error;

  List<Message> get messages => List.unmodifiable(_messages);
  ChatMode get mode => _mode;
  bool get sending => _sending;
  String? get error => _error;
  String get id => _id;

  static String _newId() => DateTime.now().microsecondsSinceEpoch.toString();

  void setMode(ChatMode mode) {
    _mode = mode;
    notifyListeners();
  }

  void clear() {
    if (_sending) return;
    _messages.clear();
    _error = null;
    _id = _newId();
    notifyListeners();
  }

  void open(Conversation conversation) {
    if (_sending) return;
    _messages
      ..clear()
      ..addAll(conversation.messages);
    _mode = conversation.mode;
    _id = conversation.id;
    _error = null;
    notifyListeners();
  }

  Future<void> send(String text) async {
    final trimmed = text.trim();
    if (_sending || trimmed.isEmpty) return;
    _messages.add(Message(role: Role.user, text: trimmed));
    _messages.add(const Message(role: Role.assistant, text: ''));
    _sending = true;
    _error = null;
    notifyListeners();
    var finished = false;
    try {
      final history = _messages.sublist(0, _messages.length - 1);
      await for (final piece in _send(history, _mode)) {
        _append(piece);
      }
      finished = _messages.last.text.isNotEmpty;
    } on Failure catch (failure) {
      _fail(failure.message);
    } on Object {
      _fail('Something went wrong. Try again.');
    }
    _sending = false;
    notifyListeners();
    if (finished) await _finish();
  }

  Future<void> _finish() async {
    Haptics.done();
    try {
      await _save(
        Conversation(
          id: _id,
          mode: _mode,
          messages: List.of(_messages),
          updatedAt: DateTime.now(),
        ),
      );
    } on Object catch (error) {
      debugPrint('Saving the chat failed: $error');
    }
    try {
      await _announce(_messages.last.text);
    } on Object catch (error) {
      debugPrint('The notification failed: $error');
    }
  }

  void _append(String piece) {
    final last = _messages.last;
    _messages[_messages.length - 1] = last.copyWith(text: last.text + piece);
    notifyListeners();
  }

  void _fail(String message) {
    _error = message;
    if (_messages.last.text.isEmpty) _messages.removeLast();
  }
}
