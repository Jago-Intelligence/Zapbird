import 'dart:async';
import 'package:flutter/material.dart';
import '../learn/first_app/first_app_page.dart';
import '../learn/lesson_page.dart';
import '../learn/lesson_progress.dart';
import '../learn/lessons.dart';
import 'ui/common/headline_page.dart';
import 'ui/common/project_card.dart';
import 'ui/common/section_label.dart';
import 'ui/learn/lesson_tile.dart';
import 'ui/learn/progress_card.dart';
import 'ui/sheets/help_sheet.dart';

class LearnPage extends StatefulWidget {
  const LearnPage({super.key, required this.onScan, this.onAccount});

  final VoidCallback onScan;
  final VoidCallback? onAccount;

  @override
  State<LearnPage> createState() => _LearnPageState();
}

class _LearnPageState extends State<LearnPage> {
  final _progress = LessonProgress();

  @override
  void initState() {
    super.initState();
    unawaited(_progress.load());
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  void _push(Widget page) =>
      Navigator.push<void>(context, MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: _progress,
      builder: (context, _) => HeadlinePage(
        title: 'Learn',
        marker: const Color(0xFF3DDC84),
        onAccount: widget.onAccount,
        children: [
          Text(
            'From your editor to your phone.',
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 20),
          ProgressCard(
            done: _progress.count(lessons.map((lesson) => lesson.id)),
            total: lessons.length,
          ),
          const SectionLabel('Get started'),
          ProjectCard(
            title: 'Create your first app',
            subtitle: 'Try the playground, then do it on your computer',
            icon: Icons.rocket_launch_outlined,
            highlight: true,
            onTap: () =>
                _push(FirstAppPage(progress: _progress, onScan: widget.onScan)),
          ),
          ProjectCard(
            title: 'Connect your project',
            subtitle: 'Start, scan and approve',
            icon: Icons.qr_code_2_rounded,
            onTap: () => showRunnerHelp(context),
          ),
          ProjectCard(
            title: 'Try a normal Flutter app',
            subtitle: 'Explore the stateful counter example',
            icon: Icons.touch_app_outlined,
            onTap: () => showRunnerHelp(context, counter: true),
          ),
          const SectionLabel('Lessons'),
          for (var i = 0; i < lessons.length; i++)
            LessonTile(
              lesson: lessons[i],
              number: i + 1,
              done: _progress.isDone(lessons[i].id),
              onTap: () => _push(
                LessonPage(
                  lesson: lessons[i],
                  number: i + 1,
                  progress: _progress,
                ),
              ),
            ),
          const SectionLabel('How updates work'),
          const Text(
            'Save a supported edit on your computer. Zapbird checks for new code while open, verifies the download, and replaces the preview. Compilation failures keep the last working version.',
          ),
          const SizedBox(height: 16),
          const Text(
            'Native plugins and all Flutter APIs are not supported yet. New runner capabilities require a native rebuild.',
          ),
        ],
      ),
    );
  }
}
