import 'chat_mode.dart';
import 'message.dart';

class Conversation {
  const Conversation({
    required this.id,
    required this.mode,
    required this.messages,
    required this.updatedAt,
  });

  final String id;
  final ChatMode mode;
  final List<Message> messages;
  final DateTime updatedAt;

  String get title {
    final first = messages.where((m) => m.role == Role.user).firstOrNull;
    final text = first?.text.trim() ?? 'Conversation';
    return text.length > 60 ? '${text.substring(0, 60)}...' : text;
  }

  String get preview {
    final last = messages.where((m) => m.role == Role.assistant).lastOrNull;
    return last?.text.trim() ?? '';
  }
}
