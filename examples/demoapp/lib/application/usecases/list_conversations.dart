import '../../domain/entities/conversation.dart';
import '../../domain/repositories/conversation_repository.dart';

class ListConversations {
  const ListConversations(this._repository);

  final ConversationRepository _repository;

  Future<List<Conversation>> call() => _repository.all();
}
