import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../../core/theme/palette.dart';
import '../../domain/entities/message.dart';
import '../haptics.dart';
import '../state/reader_controller.dart';
import 'markdown_text.dart';
import 'typing_dots.dart';

class MessageBubble extends StatefulWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.id,
    required this.actions,
  });

  final Message message;
  final String id;
  final bool actions;

  @override
  State<MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<MessageBubble>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final message = widget.message;
    final mine = message.role == Role.user;
    return Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.84,
            ),
            child: Column(
              crossAxisAlignment: mine
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                _Body(message: message, mine: mine),
                if (!mine && widget.actions && message.text.isNotEmpty)
                  _Actions(
                    id: widget.id,
                    text: message.text,
                  ).animate().fadeIn(duration: 220.ms),
              ],
            ),
          ),
        )
        .animate()
        .fadeIn(duration: 240.ms)
        .slideY(begin: 0.12, end: 0, duration: 280.ms, curve: Curves.easeOut);
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.message, required this.mine});

  final Message message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AnimatedSize(
      duration: const Duration(milliseconds: 160),
      alignment: Alignment.topLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: mine ? palette.ink : palette.surface,
          borderRadius: BorderRadius.circular(22),
        ),
        child: _content(palette),
      ),
    );
  }

  Widget _content(Palette palette) {
    if (message.text.isEmpty) return const TypingDots();
    if (!mine) return MarkdownText(data: message.text);
    return Text(
      message.text,
      style: TextStyle(color: palette.inverse, fontSize: 16, height: 1.4),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.id, required this.text});

  final String id;
  final String text;

  @override
  Widget build(BuildContext context) {
    final reader = context.watch<ReaderController>();
    final speaking = reader.speakingId == id;
    final color = context.palette.muted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CupertinoButton(
          padding: const EdgeInsets.fromLTRB(4, 8, 12, 4),
          minimumSize: Size.zero,
          onPressed: () {
            Haptics.tap();
            reader.toggle(id, text);
          },
          child: Icon(
            speaking ? CupertinoIcons.stop_fill : CupertinoIcons.speaker_2_fill,
            size: 18,
            color: color,
          ),
        ),
        CupertinoButton(
          padding: const EdgeInsets.fromLTRB(4, 8, 12, 4),
          minimumSize: Size.zero,
          onPressed: () {
            Haptics.tap();
            Clipboard.setData(ClipboardData(text: text));
          },
          child: Icon(CupertinoIcons.doc_on_doc, size: 18, color: color),
        ),
      ],
    );
  }
}
