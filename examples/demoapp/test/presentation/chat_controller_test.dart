import 'package:demoapp/application/usecases/announce_answer.dart';
import 'package:demoapp/application/usecases/save_conversation.dart';
import 'package:demoapp/application/usecases/send_message.dart';
import 'package:demoapp/domain/entities/chat_mode.dart';
import 'package:demoapp/domain/entities/conversation.dart';
import 'package:demoapp/domain/entities/message.dart';
import 'package:demoapp/domain/failures/failure.dart';
import 'package:demoapp/presentation/state/chat_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  late FakeChatRepository repository;
  late FakeConversationRepository saved;
  late FakeNotifier notifier;
  late ChatController chat;

  setUp(() {
    repository = FakeChatRepository();
    saved = FakeConversationRepository();
    notifier = FakeNotifier();
    chat = ChatController(
      send: SendMessage(repository),
      announce: AnnounceAnswer(notifier),
      save: SaveConversation(saved),
    );
  });

  test('the answer builds up inside one assistant message', () async {
    await chat.send('hi');
    expect(chat.messages.map((m) => m.role), [Role.user, Role.assistant]);
    expect(chat.messages.last.text, 'Hello');
    expect(chat.sending, isFalse);
  });

  test('the history sent does not include the empty answer', () async {
    await chat.send('one');
    await chat.send('two');
    expect(repository.received.last.map((m) => m.text), [
      'one',
      'Hello',
      'two',
    ]);
  });

  test('blank text is ignored', () async {
    await chat.send('   ');
    expect(chat.messages, isEmpty);
  });

  test('the chosen mode is used', () async {
    chat.setMode(ChatMode.goal);
    await chat.send('hi');
    expect(repository.modes.single, ChatMode.goal);
  });

  test('a finished answer is saved and announced', () async {
    await chat.send('hi');
    expect(saved.items.single.messages.last.text, 'Hello');
    expect(saved.items.single.id, chat.id);
    expect(notifier.announced.single.body, 'Hello');
  });

  test('later answers update the same saved conversation', () async {
    await chat.send('one');
    await chat.send('two');
    expect(saved.items, hasLength(1));
    expect(saved.items.single.messages, hasLength(4));
  });

  test('a failure before any text saves and announces nothing', () async {
    repository.pieces = [];
    repository.error = const Failure('Authentication Fails');
    await chat.send('hi');
    expect(chat.error, 'Authentication Fails');
    expect(chat.messages.map((m) => m.role), [Role.user]);
    expect(saved.items, isEmpty);
    expect(notifier.announced, isEmpty);
  });

  test('a failure midway keeps what arrived but does not announce', () async {
    repository.error = const Failure('Connection lost');
    await chat.send('hi');
    expect(chat.messages.last.text, 'Hello');
    expect(chat.error, 'Connection lost');
    expect(notifier.announced, isEmpty);
  });

  test('an unexpected error gets a plain message', () async {
    repository.pieces = [];
    repository.error = StateError('x');
    await chat.send('hi');
    expect(chat.error, 'Something went wrong. Try again.');
  });

  test('a notification that cannot be shown does not break the chat', () async {
    notifier.error = StateError('no permission');
    await chat.send('hi');
    expect(chat.error, isNull);
    expect(chat.messages.last.text, 'Hello');
  });

  test('a new chat gets a new id and clears the messages', () async {
    await chat.send('hi');
    final before = chat.id;
    chat.clear();
    expect(chat.messages, isEmpty);
    expect(chat.id, isNot(before));
  });

  test('opening a saved conversation continues it', () async {
    await chat.send('hi');
    final first = saved.items.single;
    chat.clear();
    chat.open(first);
    expect(chat.messages.map((m) => m.text), ['hi', 'Hello']);
    expect(chat.id, first.id);
    await chat.send('more');
    expect(saved.items, hasLength(1));
    expect(saved.items.single.messages, hasLength(4));
  });

  test('a conversation opened from the list keeps its mode', () {
    chat.open(
      Conversation(
        id: 'x',
        mode: ChatMode.goal,
        messages: const [],
        updatedAt: DateTime.utc(2026),
      ),
    );
    expect(chat.mode, ChatMode.goal);
  });
}
