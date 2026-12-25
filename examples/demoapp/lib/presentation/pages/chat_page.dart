import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';

import '../state/auth_controller.dart';
import '../state/chat_controller.dart';
import '../state/voice_controller.dart';
import '../widgets/chat_input_bar.dart';
import '../widgets/chat_scroll_view.dart';
import '../widgets/settings_sheet.dart';
import '../widgets/voice_error.dart';

class ChatPage extends StatelessWidget {
  const ChatPage({super.key, required this.onOpenSaved});

  final VoidCallback onOpenSaved;

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatController>();
    final voiceError = context.select<VoiceController, String?>((v) => v.error);
    final email = context.read<AuthController>().user?.email ?? '';
    return CupertinoPageScaffold(
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ChatScrollView(
                chat: chat,
                onMenu: () => showSettingsSheet(context, email),
                onSaved: onOpenSaved,
              ),
            ),
            if (voiceError != null) VoiceError(message: voiceError),
            ChatInputBar(sending: chat.sending, onSend: chat.send),
          ],
        ),
      ),
    );
  }
}
