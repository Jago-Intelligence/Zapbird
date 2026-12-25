import 'package:flutter/cupertino.dart';

import '../../core/theme/palette.dart';
import '../state/chat_controller.dart';
import 'empty_chat.dart';
import 'message_bubble.dart';
import 'round_icon_button.dart';

class ChatScrollView extends StatefulWidget {
  const ChatScrollView({
    super.key,
    required this.chat,
    required this.onMenu,
    required this.onSaved,
  });

  final ChatController chat;
  final VoidCallback onMenu;
  final VoidCallback onSaved;

  @override
  State<ChatScrollView> createState() => _ChatScrollViewState();
}

class _ChatScrollViewState extends State<ChatScrollView> {
  final _scroll = ScrollController();
  int _count = 0;
  bool _stick = true;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool _track(ScrollNotification notification) {
    final metrics = notification.metrics;
    _stick = metrics.maxScrollExtent - metrics.pixels < 90;
    return false;
  }

  void _follow() {
    if (!_scroll.hasClients) return;
    final count = widget.chat.messages.length;
    final added = count > _count;
    _count = count;
    if (!_stick && !added) return;
    final end = _scroll.position.maxScrollExtent;
    if (added) {
      _scroll.animateTo(
        end,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else if (end > _scroll.position.pixels) {
      _scroll.jumpTo(end);
    }
  }

  @override
  Widget build(BuildContext context) {
    final chat = widget.chat;
    final palette = context.palette;
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
    final messages = chat.messages;
    return NotificationListener<ScrollNotification>(
      onNotification: _track,
      child: CustomScrollView(
        controller: _scroll,
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          CupertinoSliverNavigationBar(
            largeTitle: const Text('Assistant'),
            automaticallyImplyLeading: false,
            backgroundColor: palette.background,
            border: null,
            leading: RoundIconButton(
              icon: CupertinoIcons.person,
              size: 38,
              onTap: widget.onMenu,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                RoundIconButton(
                  icon: CupertinoIcons.bookmark,
                  size: 38,
                  onTap: widget.onSaved,
                ),
                const SizedBox(width: 8),
                RoundIconButton(
                  icon: CupertinoIcons.add,
                  size: 38,
                  onTap: chat.clear,
                ),
              ],
            ),
          ),
          if (messages.isEmpty)
            SliverToBoxAdapter(child: EmptyChat(chat: chat))
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              sliver: SliverList.separated(
                itemCount: messages.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) => MessageBubble(
                  key: ValueKey('${chat.id}-$index'),
                  message: messages[index],
                  id: '${chat.id}-$index',
                  actions: !(chat.sending && index == messages.length - 1),
                ),
              ),
            ),
          if (chat.error != null)
            SliverToBoxAdapter(child: _Error(chat.error!)),
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
        ],
      ),
    );
  }
}

class _Error extends StatelessWidget {
  const _Error(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: context.palette.danger, fontSize: 14),
      ),
    );
  }
}
