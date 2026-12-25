import '../../domain/entities/chat_mode.dart';
import '../../domain/entities/message.dart';
import '../../domain/failures/failure.dart';
import '../../domain/repositories/chat_repository.dart';

class SendMessage {
  const SendMessage(this._repository);

  final ChatRepository _repository;

  Stream<String> call(List<Message> history, ChatMode mode) {
    if (history.isEmpty || history.last.text.trim().isEmpty) {
      throw const Failure('Write a message first.');
    }
    return _repository.reply(history, mode);
  }
}
