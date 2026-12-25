import '../entities/conversation.dart';

abstract interface class ConversationRepository {
  Future<List<Conversation>> all();

  Future<void> save(Conversation conversation);

  Future<void> remove(String id);
}
