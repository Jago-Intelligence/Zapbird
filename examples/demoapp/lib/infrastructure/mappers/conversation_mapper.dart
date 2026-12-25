import '../../domain/entities/chat_mode.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';

abstract final class ConversationMapper {
  static Map<String, Object?> toJson(Conversation conversation) {
    return {
      'id': conversation.id,
      'mode': conversation.mode.name,
      'updatedAt': conversation.updatedAt.toIso8601String(),
      'messages': [
        for (final message in conversation.messages)
          {'role': message.role.name, 'text': message.text},
      ],
    };
  }

  static Conversation fromJson(Map<String, dynamic> json) {
    return Conversation(
      id: json['id'] as String,
      mode: ChatMode.values.byName(json['mode'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      messages: [
        for (final item in json['messages'] as List<dynamic>)
          _message(item as Map<String, dynamic>),
      ],
    );
  }

  static Message _message(Map<String, dynamic> json) {
    return Message(
      role: Role.values.byName(json['role'] as String),
      text: json['text'] as String,
    );
  }
}
