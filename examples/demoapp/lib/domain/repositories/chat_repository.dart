import '../entities/chat_mode.dart';
import '../entities/message.dart';

abstract interface class ChatRepository {
  Stream<String> reply(List<Message> history, ChatMode mode);
}
