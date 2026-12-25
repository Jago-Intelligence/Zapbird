import 'package:flutter/cupertino.dart';

import '../../core/theme/palette.dart';
import 'round_icon_button.dart';

class FloatingNav extends StatelessWidget {
  const FloatingNav({
    super.key,
    required this.savedSelected,
    required this.onChat,
  });

  final bool savedSelected;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(40),
        border: Border.all(color: palette.line, width: 1.2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          RoundIconButton(
            icon: CupertinoIcons.chat_bubble,
            filled: !savedSelected,
            onTap: onChat,
          ),
          const SizedBox(width: 8),
          RoundIconButton(
            icon: CupertinoIcons.bookmark_fill,
            filled: savedSelected,
            onTap: () {},
          ),
        ],
      ),
    );
  }
}
