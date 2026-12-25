import 'package:demoapp/application/usecases/delete_conversation.dart';
import 'package:demoapp/application/usecases/list_conversations.dart';
import 'package:demoapp/application/usecases/save_appearance.dart';
import 'package:demoapp/domain/entities/appearance.dart';
import 'package:demoapp/domain/entities/chat_mode.dart';
import 'package:demoapp/domain/entities/conversation.dart';
import 'package:demoapp/domain/entities/message.dart';
import 'package:demoapp/presentation/state/appearance_controller.dart';
import 'package:demoapp/presentation/state/saved_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

Conversation item(String id, ChatMode mode, String ask, String answer) {
  return Conversation(
    id: id,
    mode: mode,
    updatedAt: DateTime.utc(2026),
    messages: [
      Message(role: Role.user, text: ask),
      Message(role: Role.assistant, text: answer),
    ],
  );
}

void main() {
  group('saved', () {
    late FakeConversationRepository repository;
    late SavedController saved;

    setUp(() async {
      repository = FakeConversationRepository()
        ..items.addAll([
          item('1', ChatMode.goal, 'Plan a trip', 'Book flights'),
          item('2', ChatMode.task, 'Write an email', 'Dear Sam'),
        ]);
      saved = SavedController(
        list: ListConversations(repository),
        delete: DeleteConversation(repository),
      );
      await saved.load();
    });

    test('lists everything at first', () {
      expect(saved.visible, hasLength(2));
    });

    test('search looks in questions and answers', () {
      saved.search('flights');
      expect(saved.visible.single.id, '1');
      saved.search('SAM');
      expect(saved.visible.single.id, '2');
    });

    test('the tabs filter by mode', () {
      saved.filterBy(ChatMode.task);
      expect(saved.visible.single.id, '2');
      saved.filterBy(null);
      expect(saved.visible, hasLength(2));
    });

    test('one card is open at a time', () {
      saved.toggle('1');
      saved.toggle('2');
      expect(saved.expanded, '2');
      saved.toggle('2');
      expect(saved.expanded, isNull);
    });

    test('deleting removes it and closes it', () async {
      saved.toggle('1');
      await saved.remove('1');
      expect(saved.visible.map((c) => c.id), ['2']);
      expect(saved.expanded, isNull);
    });
  });

  group('appearance', () {
    test('toggling switches and remembers', () async {
      final repository = FakeAppearanceRepository();
      final controller = AppearanceController(
        initial: Appearance.light,
        save: SaveAppearance(repository),
      );
      expect(controller.isDark, isFalse);
      await controller.toggle();
      expect(controller.isDark, isTrue);
      expect(repository.stored, Appearance.dark);
    });
  });
}
