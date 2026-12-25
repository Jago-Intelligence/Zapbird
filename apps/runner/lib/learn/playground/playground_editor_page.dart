import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../editor/dart_highlighter.dart';
import 'mini_flutter.dart';
import 'playground_view.dart';

/// The playground's code, on a page of its own. Every change goes to
/// [onChanged] at once, so the preview is already showing it when the person
/// goes back. The colours come from the app's theme.
class PlaygroundEditorPage extends StatefulWidget {
  const PlaygroundEditorPage({
    super.key,
    required this.initial,
    required this.onChanged,
  });

  final String initial;
  final ValueChanged<String> onChanged;

  @override
  State<PlaygroundEditorPage> createState() => _PlaygroundEditorPageState();
}

class _PlaygroundEditorPageState extends State<PlaygroundEditorPage> {
  late final _code = DartCodeController(text: widget.initial);
  bool _editing = true;
  bool _copied = false;
  double _size = 14;
  String? _problem;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _check(widget.initial);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  /// What is wrong with the code, as the preview would say it.
  void _check(String source) {
    try {
      buildPlayground(source);
      _problem = null;
    } on PlaygroundError catch (e) {
      _problem = 'Line ${e.line(source)}: ${e.message}';
    } on Object catch (_) {
      _problem = 'Something in the code could not be shown.';
    }
  }

  void _changed(String value) {
    setState(() => _check(value));
    widget.onChanged(value);
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _code.text));
    if (!mounted) return;
    setState(() => _copied = true);
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget tool(IconData? icon, String label, VoidCallback onTap) => Expanded(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18),
                const SizedBox(width: 8),
              ],
              Text(label, style: const TextStyle(fontSize: 16)),
            ],
          ),
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('main.dart'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => PlaygroundPreviewPage(source: _code.text),
              ),
            ),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Preview'),
          ),
          TextButton(
            onPressed: () => setState(() => _editing = !_editing),
            child: Text(_editing ? 'Done' : 'Edit'),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: scheme.surfaceContainerHighest,
            child: Row(
              children: [
                tool(Icons.copy, _copied ? 'Copied' : 'Copy', _copy),
                tool(
                  null,
                  '− A',
                  () => setState(() => _size = (_size - 1).clamp(10, 24)),
                ),
                tool(
                  null,
                  '+ A',
                  () => setState(() => _size = (_size + 1).clamp(10, 24)),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: TextField(
                controller: _code,
                readOnly: !_editing,
                autofocus: true,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                keyboardType: TextInputType.multiline,
                autocorrect: false,
                enableSuggestions: false,
                smartDashesType: SmartDashesType.disabled,
                smartQuotesType: SmartQuotesType.disabled,
                style: TextStyle(
                  fontFamily: 'Menlo',
                  fontFamilyFallback: const ['Courier', 'monospace'],
                  fontSize: _size,
                  height: 1.4,
                  color: scheme.onSurface,
                ),
                decoration: const InputDecoration.collapsed(hintText: ''),
                onChanged: _changed,
              ),
            ),
          ),
          Container(
            width: double.infinity,
            color: _problem == null
                ? scheme.surfaceContainerHighest
                : scheme.errorContainer,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Icon(
                    _problem == null ? Icons.check_circle : Icons.error_outline,
                    size: 18,
                    color: _problem == null
                        ? scheme.primary
                        : scheme.onErrorContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _problem ?? 'Looks good. Tap Preview to see it.',
                      style: TextStyle(
                        color: _problem == null
                            ? scheme.onSurfaceVariant
                            : scheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
