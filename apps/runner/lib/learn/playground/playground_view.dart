import 'package:flutter/material.dart';
import 'mini_flutter.dart';
import 'playground_dock.dart';

/// The result of the playground's code as a full-screen preview, with the
/// mistake at the top when there is one.
class PlaygroundView extends StatelessWidget {
  const PlaygroundView({super.key, required this.preview, this.error});

  final Widget? preview;
  final String? error;

  /// Reads [source] into a preview and a message about what is wrong with it.
  static (Widget?, String?) read(String source, {Widget? previous}) {
    try {
      return (buildPlayground(source), null);
    } on PlaygroundError catch (e) {
      return (previous, 'Line ${e.line(source)}: ${e.message}');
    } on Object catch (_) {
      return (previous, 'Something in the code could not be shown.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      children: [
        Positioned.fill(
          child: Theme(
            data: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.blue),
            child: ClipRect(
              child: Material(
                color: Colors.white,
                child: preview ?? const SizedBox.shrink(),
              ),
            ),
          ),
        ),
        if (error != null)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: Container(
              color: scheme.errorContainer,
              padding: EdgeInsets.fromLTRB(16, top + 8, 16, 10),
              child: Text(
                error!,
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
          ),
      ],
    );
  }
}

/// The preview on a page of its own, opened from the code. Its button goes
/// back to the code.
class PlaygroundPreviewPage extends StatelessWidget {
  const PlaygroundPreviewPage({super.key, required this.source});

  final String source;

  @override
  Widget build(BuildContext context) {
    final (preview, error) = PlaygroundView.read(source);
    return Scaffold(
      body: PlaygroundView(preview: preview, error: error),
      floatingActionButton: DockSurface(
        child: DockAction(
          icon: Icons.code_rounded,
          label: 'Back to code',
          onTap: () => Navigator.pop(context),
        ),
      ),
    );
  }
}
