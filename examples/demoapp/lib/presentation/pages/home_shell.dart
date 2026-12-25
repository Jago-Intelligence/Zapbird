import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';

import '../../domain/entities/conversation.dart';
import '../state/chat_controller.dart';
import '../state/saved_controller.dart';
import '../widgets/floating_nav.dart';
import 'chat_page.dart';
import 'saved_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  bool _saved = false;

  void _show(bool saved) {
    if (saved) context.read<SavedController>().load();
    setState(() => _saved = saved);
  }

  void _open(Conversation conversation) {
    context.read<ChatController>().open(conversation);
    _show(false);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) {
        final slide = Tween<Offset>(
          begin: Offset(_saved ? 0.06 : -0.06, 0),
          end: Offset.zero,
        ).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: slide, child: child),
        );
      },
      child: _saved ? _savedView() : _chatView(),
    );
  }

  Widget _chatView() {
    return ChatPage(
      key: const ValueKey('chat'),
      onOpenSaved: () => _show(true),
    );
  }

  Widget _savedView() {
    return Stack(
      key: const ValueKey('saved'),
      children: [
        SavedPage(onOpen: _open),
        Positioned(
          left: 0,
          right: 0,
          bottom: 24,
          child: SafeArea(
            child: Center(
              child: FloatingNav(
                savedSelected: true,
                onChat: () => _show(false),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
