import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../shell/ui/common/command_block.dart';
import '../../shell/ui/common/group_card.dart';
import 'workflow_step.dart';

class StepTile extends StatefulWidget {
  const StepTile({
    super.key,
    required this.number,
    required this.step,
    required this.name,
    required this.done,
    required this.open,
    required this.onOpen,
    required this.onDone,
    required this.onScan,
  });

  final int number;
  final WorkflowStep step;
  final String name;
  final bool done;
  final bool open;
  final VoidCallback onOpen;
  final VoidCallback onDone;
  final VoidCallback onScan;

  @override
  State<StepTile> createState() => _StepTileState();
}

class _StepTileState extends State<StepTile> {
  bool _ran = false;

  void _copy(String command) {
    Clipboard.setData(ClipboardData(text: command));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Copied'),
          duration: Duration(milliseconds: 1200),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final step = widget.step;
    final command = step.commandFor(widget.name);
    final output = step.outputFor(widget.name);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GroupCard(
        onTap: widget.open ? null : widget.onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: widget.done
                      ? scheme.primary
                      : scheme.onSurfaceVariant.withValues(alpha: .14),
                  child: widget.done
                      ? Icon(Icons.check, size: 17, color: scheme.onPrimary)
                      : Text(
                          '${widget.number}',
                          style: theme.textTheme.bodyMedium,
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(step.title, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: widget.open
                  ? Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(step.detail),
                          if (command.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(child: CommandBlock(command)),
                                IconButton(
                                  tooltip: 'Copy',
                                  onPressed: () => _copy(command),
                                  icon: const Icon(Icons.copy_rounded),
                                ),
                              ],
                            ),
                          ],
                          if (output.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            if (_ran)
                              CommandBlock(output, fontSize: 12.5)
                            else
                              TextButton.icon(
                                onPressed: () => setState(() => _ran = true),
                                icon: const Icon(Icons.play_arrow_rounded),
                                label: const Text('Show what you will see'),
                              ),
                          ],
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              if (step.scan) ...[
                                FilledButton.icon(
                                  onPressed: widget.onScan,
                                  icon: const Icon(Icons.qr_code_scanner),
                                  label: const Text('Open the scanner'),
                                ),
                                const SizedBox(width: 8),
                              ],
                              OutlinedButton(
                                onPressed: widget.onDone,
                                child: Text(widget.done ? 'Undo' : 'Done'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }
}
