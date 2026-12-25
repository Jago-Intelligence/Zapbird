enum Role { user, assistant }

class Message {
  const Message({required this.role, required this.text});

  final Role role;
  final String text;

  Message copyWith({String? text}) {
    return Message(role: role, text: text ?? this.text);
  }
}
