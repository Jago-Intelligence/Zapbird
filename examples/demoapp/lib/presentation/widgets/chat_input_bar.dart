import 'package:flutter/cupertino.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../../core/theme/palette.dart';
import '../state/voice_controller.dart';
import 'round_icon_button.dart';

class ChatInputBar extends StatefulWidget {
  const ChatInputBar({super.key, required this.sending, required this.onSend});

  final bool sending;
  final ValueChanged<String> onSend;

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends State<ChatInputBar> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _fill(String text) {
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _send() {
    if (widget.sending) return;
    final text = _controller.text;
    if (text.trim().isEmpty) return;
    context.read<VoiceController>().stop();
    _controller.clear();
    widget.onSend(text);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final voice = context.watch<VoiceController>();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      padding: const EdgeInsets.fromLTRB(20, 6, 6, 6),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        children: [
          Expanded(
            child: CupertinoTextField.borderless(
              controller: _controller,
              placeholder: voice.listening
                  ? 'Listening...'
                  : 'Ask me anything...',
              onSubmitted: (_) => _send(),
              textInputAction: TextInputAction.send,
            ),
          ),
          _mic(voice),
          const SizedBox(width: 6),
          RoundIconButton(
            icon: CupertinoIcons.arrow_up,
            filled: !widget.sending,
            size: 42,
            onTap: _send,
          ),
        ],
      ),
    );
  }

  Widget _mic(VoiceController voice) {
    final button = RoundIconButton(
      icon: voice.listening ? CupertinoIcons.stop_fill : CupertinoIcons.mic,
      filled: voice.listening,
      size: 42,
      onTap: () => voice.toggle(_fill),
    );
    if (!voice.listening) return button;
    return button
        .animate(onPlay: (controller) => controller.repeat(reverse: true))
        .scale(
          begin: const Offset(1, 1),
          end: const Offset(1.14, 1.14),
          duration: 650.ms,
          curve: Curves.easeInOut,
        );
  }
}
