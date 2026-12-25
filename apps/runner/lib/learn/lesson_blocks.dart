import 'package:flutter/material.dart';
import '../shell/ui/common/command_block.dart';
import 'lesson.dart';
import 'lesson_demos.dart';

class LessonBlockView extends StatelessWidget {
  const LessonBlockView(this.block, {super.key});

  final LessonBlock block;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: switch (block) {
      LessonText(:final text) => Text(
        text,
        style: Theme.of(context).textTheme.bodyLarge,
      ),
      LessonCode(:final text) => CommandBlock(text, fontSize: 12.5),
      LessonPreview(:final text) => _Preview(text),
      LessonTip(:final text) => _Tip(text),
    },
  );
}

class _Tip extends StatelessWidget {
  const _Tip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(7),
        border: Border(left: BorderSide(color: scheme.primary, width: 3)),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            const TextSpan(
              text: 'Tip: ',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            TextSpan(text: text),
          ],
        ),
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    );
  }
}

/// The lesson's result, drawn right under its code like a small phone screen.
class _Preview extends StatefulWidget {
  const _Preview(this.id);

  final String id;

  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  // Built once, so a demo keeps its values when the page rebuilds.
  late final Widget? demo = lessonDemo(widget.id);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final demo = this.demo;
    if (demo == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 16),
          child: Row(
            children: [
              Icon(
                Icons.play_circle_outline_rounded,
                size: 18,
                color: theme.colorScheme.secondary,
              ),
              const SizedBox(width: 6),
              Text(
                'Try it',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.secondary,
                ),
              ),
            ],
          ),
        ),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
          builder: (context, t, child) => Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, 12 * (1 - t)),
              child: child,
            ),
          ),
          child: Container(height: 270, child: LessonDemoFrame(demo: demo)),
        ),
      ],
    );
  }
}
