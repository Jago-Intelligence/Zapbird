import 'package:flutter/material.dart';
import '../../shell/ui/sheets/glass_sheet.dart';
import 'playground_code.dart';
import 'playground_dock.dart';
import 'playground_editor_page.dart';
import 'playground_view.dart';

/// A place to write Flutter code on the phone and see it change at once. The
/// whole page is the widget preview. It runs inside the runner and needs no
/// computer: the code is read as a tree of widgets, never run.
class PlaygroundPage extends StatefulWidget {
  const PlaygroundPage({super.key});

  @override
  State<PlaygroundPage> createState() => _PlaygroundPageState();
}

class _PlaygroundPageState extends State<PlaygroundPage> {
  String _source = playgroundStart;
  Widget? _preview;
  String? _error;

  @override
  void initState() {
    super.initState();
    _render();
  }

  /// Shows the code. A mistake leaves the last good picture on screen, with the
  /// mistake and its line at the top.
  void _render() {
    final result = PlaygroundView.read(_source, previous: _preview);
    _preview = result.$1;
    _error = result.$2;
  }

  void _changed(String value) => setState(() {
    _source = value;
    _render();
  });

  void _editor() => Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) =>
          PlaygroundEditorPage(initial: _source, onChanged: _changed),
    ),
  );

  void _tools() => showGlassSheet(
    context,
    builder: (sheet) => _ToolsSheet(
      onClose: () => Navigator.pop(sheet),
      onReload: () {
        Navigator.pop(sheet);
        setState(() {
          _source = playgroundStart;
          _render();
        });
      },
      onHome: () {
        Navigator.pop(sheet);
        Navigator.pop(context);
      },
      onEdit: () {
        Navigator.pop(sheet);
        _editor();
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: PlaygroundView(preview: _preview, error: _error),
          ),
          Positioned(
            right: 16,
            bottom: 16 + padding.bottom,
            child: PlaygroundDock(
              onBack: () => Navigator.pop(context),
              onTools: _tools,
              onEdit: _editor,
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolsSheet extends StatelessWidget {
  const _ToolsSheet({
    required this.onClose,
    required this.onReload,
    required this.onHome,
    required this.onEdit,
  });

  final VoidCallback onClose;
  final VoidCallback onReload;
  final VoidCallback onHome;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final box = scheme.surfaceContainerHighest.withValues(alpha: .6);
    Widget big(IconData icon, String label, VoidCallback onTap) => Expanded(
      child: Material(
        color: box,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon),
                const SizedBox(width: 10),
                Text(label, style: const TextStyle(fontSize: 16)),
              ],
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: scheme.primary.withValues(alpha: .16),
                child: Icon(Icons.data_object, color: scheme.primary),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Playground',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
              ),
              IconButton.filledTonal(
                onPressed: onClose,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              big(Icons.refresh, 'Reload', onReload),
              const SizedBox(width: 12),
              big(Icons.home_outlined, 'Go home', onHome),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            'TOOLS',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: box,
              borderRadius: BorderRadius.circular(22),
            ),
            child: ListTile(
              leading: const Icon(Icons.data_object, color: Colors.amber),
              title: const Text('main.dart'),
              subtitle: const Text('Open the code'),
              trailing: const Icon(Icons.chevron_right),
              onTap: onEdit,
            ),
          ),
        ],
      ),
    );
  }
}
