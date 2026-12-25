import '../../domain/entities/conversation.dart';
import '../../domain/repositories/conversation_repository.dart';

class SaveConversation {
  const SaveConversation(this._repository);

  final ConversationRepository _repository;

  Future<void> call(Conversation conversation) =>
      _repository.save(conversation);
}
