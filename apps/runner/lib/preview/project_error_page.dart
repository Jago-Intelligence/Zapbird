import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../bytecode/project_error.dart';

/// A project's error on a page of its own, like Flutter's error screen: what
/// failed, in which files and lines, and everything Flutter reported.
class ProjectErrorPage extends StatelessWidget {
  const ProjectErrorPage({
    super.key,
    required this.error,
    required this.package,
    required this.onDismiss,
    required this.onReload,
    required this.onRestart,
    this.onEdit,
    this.onOpen,
  });

  final ProjectError error;
  final String package;
  final VoidCallback onDismiss;
  final VoidCallback onReload;
  final VoidCallback onRestart;
  final VoidCallback? onEdit;

  /// Opens a line of the project's code in the editor on the computer.
  final Future<String> Function(StackLine frame)? onOpen;

  static const _background = Color(0xFF1A0E0E);
  static const _red = Color(0xFFB3261E);
  static const _text = Color(0xFFF4E9E9);
  static const _muted = Color(0xFFB8A5A5);
  static const _file = Color(0xFFFFD27A);

  @override
  Widget build(BuildContext context) {
    final mine = error.projectFrames(package);
    final others = [
      for (final frame in error.frames)
        if (!frame.inProject(package)) frame,
    ];
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(context),
            Expanded(
              child: SelectionArea(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  children: [
                    Text(
                      error.summary,
                      style: const TextStyle(
                        color: _text,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (mine.isNotEmpty) ...[
                      _label('IN YOUR PROJECT'),
                      for (final frame in mine)
                        _Frame(frame, bright: true, onOpen: onOpen),
                      if (onOpen != null && mine.any((f) => f.canOpen))
                        _note('Tap a line to open it on your computer.'),
                    ] else if (error.kind == ProjectErrorKind.runtime)
                      _note(
                        'No line of your own code is in this trace. The error '
                        'happened inside Flutter or a package. The frames '
                        'below show how it got there.',
                      ),
                    if (others.isNotEmpty)
                      Theme(
                        data: Theme.of(
                          context,
                        ).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          iconColor: _muted,
                          collapsedIconColor: _muted,
                          title: _label(
                            'FLUTTER AND PACKAGES (${others.length})',
                          ),
                          children: [
                            for (final frame in others)
                              _Frame(frame, bright: false),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    _label('FULL DETAILS'),
                    Text(error.details, style: _mono(_muted)),
                  ],
                ),
              ),
            ),
            _actions(context),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) => Container(
    color: _red,
    padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
    child: Row(
      children: [
        const Icon(Icons.error_outline_rounded, color: Colors.white),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            error.title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Dismiss',
          onPressed: onDismiss,
          icon: const Icon(Icons.close_rounded, color: Colors.white),
        ),
      ],
    ),
  );

  Widget _actions(BuildContext context) => Container(
    color: const Color(0xFF241414),
    padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        _Action(
          icon: Icons.copy_rounded,
          label: 'Copy',
          onTap: () {
            Clipboard.setData(ClipboardData(text: error.details));
            ScaffoldMessenger.maybeOf(
              context,
            )?.showSnackBar(const SnackBar(content: Text('Error copied')));
          },
        ),
        if (onEdit != null)
          _Action(icon: Icons.code_rounded, label: 'Edit', onTap: onEdit!),
        _Action(icon: Icons.bolt_rounded, label: 'Hot reload', onTap: onReload),
        _Action(
          icon: Icons.restart_alt_rounded,
          label: 'Hot restart',
          onTap: onRestart,
        ),
      ],
    ),
  );

  static TextStyle _mono(Color color) =>
      TextStyle(color: color, fontSize: 12, height: 1.4, fontFamily: 'Menlo');

  static Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        color: _muted,
        fontSize: 11,
        letterSpacing: 1.2,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  static Widget _note(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(text, style: const TextStyle(color: _muted, height: 1.4)),
  );
}

class _Frame extends StatelessWidget {
  const _Frame(this.frame, {required this.bright, this.onOpen});

  final StackLine frame;
  final bool bright;
  final Future<String> Function(StackLine frame)? onOpen;

  @override
  Widget build(BuildContext context) {
    final color = bright ? ProjectErrorPage._text : ProjectErrorPage._muted;
    final open = onOpen;
    final row = Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  frame.location,
                  style: TextStyle(
                    color: bright ? ProjectErrorPage._file : color,
                    fontSize: 13,
                    fontWeight: bright ? FontWeight.w700 : FontWeight.w400,
                    fontFamily: 'Menlo',
                  ),
                ),
                Text(
                  frame.function ?? '',
                  style: TextStyle(color: color, fontSize: 12.5),
                ),
              ],
            ),
          ),
          if (open != null && frame.canOpen)
            const Padding(
              padding: EdgeInsets.only(left: 8, top: 2),
              child: Icon(
                Icons.open_in_new,
                size: 16,
                color: ProjectErrorPage._file,
              ),
            ),
        ],
      ),
    );
    if (open == null || !frame.canOpen) return row;
    return InkWell(
      onTap: () async {
        final messenger = ScaffoldMessenger.maybeOf(context);
        final said = await open(frame);
        messenger?.showSnackBar(SnackBar(content: Text(said)));
      },
      child: row,
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: ProjectErrorPage._text, size: 22),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(color: ProjectErrorPage._text, fontSize: 11),
          ),
        ],
      ),
    ),
  );
}
