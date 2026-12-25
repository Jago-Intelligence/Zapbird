import 'package:demoapp/domain/entities/appearance.dart';
import 'package:demoapp/domain/entities/chat_mode.dart';
import 'package:demoapp/domain/entities/conversation.dart';
import 'package:demoapp/domain/entities/message.dart';
import 'package:demoapp/infrastructure/mappers/conversation_mapper.dart';
import 'package:demoapp/infrastructure/repositories/preferences_appearance_repository.dart';
import 'package:demoapp/infrastructure/repositories/preferences_conversation_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Conversation conversation(String id, DateTime at, {String ask = 'hi'}) {
  return Conversation(
    id: id,
    mode: ChatMode.goal,
    updatedAt: at,
    messages: [
      Message(role: Role.user, text: ask),
      const Message(role: Role.assistant, text: 'hello'),
    ],
  );
}

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  test('a conversation survives a trip through JSON', () {
    final original = conversation('1', DateTime.utc(2026, 10, 26, 8));
    final back = ConversationMapper.fromJson(
      ConversationMapper.toJson(original),
    );
    expect(back.id, '1');
    expect(back.mode, ChatMode.goal);
    expect(back.updatedAt, original.updatedAt);
    expect(back.messages.map((m) => m.text), ['hi', 'hello']);
    expect(back.messages.first.role, Role.user);
  });

  test('the title is the first question and the preview the last answer', () {
    final item = conversation('1', DateTime.utc(2026), ask: 'x' * 80);
    expect(item.title.length, 63);
    expect(item.preview, 'hello');
  });

  test('saved conversations come back newest first', () async {
    final repository = PreferencesConversationRepository(prefs);
    await repository.save(conversation('old', DateTime.utc(2026, 1, 1)));
    await repository.save(conversation('new', DateTime.utc(2026, 6, 1)));
    expect((await repository.all()).map((c) => c.id), ['new', 'old']);
  });

  test('saving the same conversation again replaces it', () async {
    final repository = PreferencesConversationRepository(prefs);
    await repository.save(conversation('a', DateTime.utc(2026), ask: 'one'));
    await repository.save(conversation('a', DateTime.utc(2027), ask: 'two'));
    final all = await repository.all();
    expect(all, hasLength(1));
    expect(all.single.title, 'two');
  });

  test('removing a conversation forgets it', () async {
    final repository = PreferencesConversationRepository(prefs);
    await repository.save(conversation('a', DateTime.utc(2026)));
    await repository.remove('a');
    expect(await repository.all(), isEmpty);
  });

  test('unreadable saved data is ignored', () async {
    await prefs.setString('conversations', 'not json');
    expect(await PreferencesConversationRepository(prefs).all(), isEmpty);
  });

  test('the appearance defaults to light and is remembered', () async {
    final repository = PreferencesAppearanceRepository(prefs);
    expect(await repository.load(), Appearance.light);
    await repository.save(Appearance.dark);
    expect(await repository.load(), Appearance.dark);
  });
}
