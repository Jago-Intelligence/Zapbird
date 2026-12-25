import 'package:flutter/material.dart';
import '../shell/ui/common/responsive.dart';
import 'lesson.dart';
import 'lesson_blocks.dart';
import 'lesson_progress.dart';

class LessonPage extends StatelessWidget {
  const LessonPage({
    super.key,
    required this.lesson,
    required this.number,
    required this.progress,
  });

  final Lesson lesson;
  final int number;
  final LessonProgress progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text('Lesson $number')),
      body: ListenableBuilder(
        listenable: progress,
        builder: (context, _) {
          final done = progress.isDone(lesson.id);
          return PageScroll(
            children: [
              Text(lesson.title, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 6),
              Text(
                lesson.summary,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              for (final block in lesson.blocks) LessonBlockView(block),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () {
                  progress.set(lesson.id, done: !done);
                  if (!done) Navigator.pop(context);
                },
                icon: Icon(
                  done ? Icons.check_circle : Icons.check_circle_outline,
                ),
                label: Text(done ? 'Completed' : 'Mark complete'),
              ),
            ],
          );
        },
      ),
    );
  }
}
