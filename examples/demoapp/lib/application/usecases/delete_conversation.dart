import '../../domain/repositories/conversation_repository.dart';

class DeleteConversation {
  const DeleteConversation(this._repository);

  final ConversationRepository _repository;

  Future<void> call(String id) => _repository.remove(id);
}
