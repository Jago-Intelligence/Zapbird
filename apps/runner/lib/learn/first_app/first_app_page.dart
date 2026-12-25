import 'package:flutter/material.dart';
import '../../shell/ui/common/hint_text.dart';
import '../../shell/ui/common/responsive.dart';
import '../../shell/ui/common/section_label.dart';
import '../lesson_progress.dart';
import '../playground/playground_page.dart';
import 'app_name_field.dart';
import 'step_tile.dart';
import 'workflow_steps.dart';

class FirstAppPage extends StatefulWidget {
  const FirstAppPage({super.key, required this.progress, required this.onScan});

  final LessonProgress progress;
  final VoidCallback onScan;

  @override
  State<FirstAppPage> createState() => _FirstAppPageState();
}

class _FirstAppPageState extends State<FirstAppPage> {
  String _name = 'my_app';
  int? _open;

  static String _id(int index) => 'first_app.${workflowSteps[index].id}';

  int get _current {
    final ids = List.generate(workflowSteps.length, _id);
    return ids.indexWhere((id) => !widget.progress.isDone(id));
  }

  void _toggle(int index) {
    final id = _id(index);
    final done = widget.progress.isDone(id);
    widget.progress.set(id, done: !done);
    if (!done) setState(() => _open = index + 1);
  }

  void _scan() {
    Navigator.pop(context);
    widget.onScan();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Your first app')),
      body: ListenableBuilder(
        listenable: widget.progress,
        builder: (context, _) {
          final current = _current;
          final open = _open ?? (current < 0 ? null : current);
          return PageScroll(
            children: [
              Text(
                'From create to running on your phone.',
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 16),
              AppNameField(onChanged: (name) => setState(() => _name = name)),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(builder: (_) => const PlaygroundPage()),
                  ),
                  icon: const Icon(Icons.data_object),
                  label: const Text('Open playground'),
                ),
              ),
              const HintText(
                'Write Flutter code here and watch it change as you type. It runs inside Zapbird, with no computer.',
              ),
              const SectionLabel('Then do it on your computer'),
              for (var i = 0; i < workflowSteps.length; i++)
                StepTile(
                  number: i + 1,
                  step: workflowSteps[i],
                  name: _name,
                  done: widget.progress.isDone(_id(i)),
                  open: open == i,
                  onOpen: () => setState(() => _open = i),
                  onDone: () => _toggle(i),
                  onScan: _scan,
                ),
              if (current < 0) ...[
                const SizedBox(height: 8),
                Text(
                  'That is the whole loop. Edit, save, and watch your phone.',
                  style: theme.textTheme.titleMedium,
                ),
                TextButton(
                  onPressed: () => widget.progress.clear(
                    List.generate(workflowSteps.length, _id),
                  ),
                  child: const Text('Start over'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
