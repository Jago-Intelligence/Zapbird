import 'package:flutter/material.dart';
import '../../../learn/lesson.dart';
import '../common/group_card.dart';

/// One hue per lesson, cycling, so the list is easy to tell apart.
const _lessonHues = [
  Color(0xFF3B82F6),
  Color(0xFFF97316),
  Color(0xFF10B981),
  Color(0xFFA855F7),
  Color(0xFFEC4899),
  Color(0xFFEAB308),
  Color(0xFF06B6D4),
  Color(0xFFEF4444),
];

class LessonTile extends StatelessWidget {
  const LessonTile({
    super.key,
    required this.lesson,
    required this.number,
    required this.done,
    required this.onTap,
  });

  final Lesson lesson;
  final int number;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hue = _lessonHues[(number - 1) % _lessonHues.length];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GroupCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: hue.withValues(alpha: .18),
                borderRadius: BorderRadius.circular(7),
              ),
              child: Icon(lesson.icon, color: hue),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(lesson.title, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    'Lesson $number',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              done ? Icons.check_circle : Icons.chevron_right_rounded,
              color: done ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}
