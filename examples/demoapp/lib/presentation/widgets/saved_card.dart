import 'package:flutter/cupertino.dart';

import '../../core/theme/palette.dart';
import '../../domain/entities/conversation.dart';
import '../../domain/entities/message.dart';
import '../haptics.dart';

class SavedCard extends StatelessWidget {
  const SavedCard({
    super.key,
    required this.conversation,
    required this.expanded,
    required this.onToggle,
    required this.onOpen,
    required this.onDelete,
  });

  final Conversation conversation;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return GestureDetector(
      onTap: () {
        Haptics.select();
        onToggle();
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(24),
        ),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title(palette),
              const SizedBox(height: 8),
              Text(
                conversation.preview,
                maxLines: expanded ? null : 2,
                overflow: expanded ? null : TextOverflow.ellipsis,
                style: TextStyle(color: palette.muted, fontSize: 14),
              ),
              if (expanded) ..._details(palette),
            ],
          ),
        ),
      ),
    );
  }

  Widget _title(Palette palette) {
    return Row(
      children: [
        Icon(CupertinoIcons.folder_fill, color: palette.ink),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            conversation.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        AnimatedRotation(
          turns: expanded ? 0.5 : 0,
          duration: const Duration(milliseconds: 240),
          child: Icon(
            CupertinoIcons.chevron_down,
            size: 18,
            color: palette.muted,
          ),
        ),
      ],
    );
  }

  List<Widget> _details(Palette palette) {
    return [
      const SizedBox(height: 14),
      for (final message in conversation.messages)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            '${message.role == Role.user ? 'You' : 'Assistant'}: ${message.text}',
            style: const TextStyle(fontSize: 14, height: 1.35),
          ),
        ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: CupertinoButton(
              color: palette.ink,
              borderRadius: BorderRadius.circular(24),
              padding: const EdgeInsets.symmetric(vertical: 12),
              onPressed: () {
                Haptics.tap();
                onOpen();
              },
              child: Text('Open', style: TextStyle(color: palette.inverse)),
            ),
          ),
          CupertinoButton(
            onPressed: () {
              Haptics.tap();
              onDelete();
            },
            child: Text('Delete', style: TextStyle(color: palette.danger)),
          ),
        ],
      ),
    ];
  }
}
