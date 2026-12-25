import 'package:flutter/widgets.dart';

sealed class LessonBlock {
  const LessonBlock(this.text);

  final String text;
}

final class LessonText extends LessonBlock {
  const LessonText(super.text);
}

final class LessonCode extends LessonBlock {
  const LessonCode(super.text);
}

/// A working demo of the lesson, named by the lesson id, shown under its code.
final class LessonPreview extends LessonBlock {
  const LessonPreview(super.text);
}

final class LessonTip extends LessonBlock {
  const LessonTip(super.text);
}

class Lesson {
  const Lesson({
    required this.id,
    required this.title,
    required this.summary,
    required this.icon,
    required this.blocks,
  });

  final String id;
  final String title;
  final String summary;
  final IconData icon;
  final List<LessonBlock> blocks;
}
