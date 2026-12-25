import 'package:flutter/cupertino.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/theme/palette.dart';
import '../../domain/entities/chat_mode.dart';
import '../state/chat_controller.dart';
import 'pill_tabs.dart';
import 'suggestion_chip.dart';

class EmptyChat extends StatelessWidget {
  const EmptyChat({super.key, required this.chat});

  final ChatController chat;

  static const _ideas = [
    'Explain quantum computing in simple terms',
    'How do I make an HTTP request in Dart?',
    'Plan a week of healthy dinners',
    'Help me write a polite follow-up email',
  ];

  static String _today() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(now.day)}.${two(now.month)}.${two(now.year % 100)}';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          const SizedBox(height: 30),
          const Text(
                'What do you want\nto create?',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700),
              )
              .animate()
              .fadeIn(duration: 400.ms)
              .slideY(begin: 0.2, end: 0, curve: Curves.easeOutCubic),
          const SizedBox(height: 8),
          Text(
            'Today: ${_today()}',
            style: TextStyle(fontSize: 13, color: context.palette.muted),
          ).animate(delay: 120.ms).fadeIn(duration: 400.ms),
          const SizedBox(height: 24),
          PillTabs<ChatMode>(
            labels: [for (final mode in ChatMode.values) mode.label],
            values: ChatMode.values,
            selected: chat.mode,
            onChanged: chat.setMode,
          ).animate(delay: 200.ms).fadeIn(duration: 400.ms),
          const SizedBox(height: 28),
          for (var i = 0; i < _ideas.length; i++) ...[
            Align(
                  alignment: Alignment.centerLeft,
                  child: SuggestionChip(
                    text: _ideas[i],
                    onTap: () => chat.send(_ideas[i]),
                  ),
                )
                .animate(delay: (300 + i * 90).ms)
                .fadeIn(duration: 350.ms)
                .slideX(begin: -0.08, end: 0, curve: Curves.easeOut),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}
