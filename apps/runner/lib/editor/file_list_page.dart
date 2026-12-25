import 'package:flutter/material.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import '../connection/preview_controller.dart';
import 'code_editor_page.dart';

/// The Dart files of the running project that the computer lets this phone edit.
class FileListPage extends StatefulWidget {
  const FileListPage({super.key, required this.controller});

  final PreviewController controller;

  @override
  State<FileListPage> createState() => _FileListPageState();
}

class _FileListPageState extends State<FileListPage> {
  List<EditableFile>? _files;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _problem = null);
    try {
      final listing = await widget.controller.listFiles();
      if (!mounted) return;
      setState(() {
        _files = listing?.files;
        if (listing == null) {
          _problem =
              'Your computer has not allowed editing from the phone. '
              'Start the server with --allow-phone-edit.';
        }
      });
    } on Object {
      if (mounted) {
        setState(
          () => _problem = 'Could not read the files from your computer.',
        );
      }
    }
  }

  Future<void> _open(String path, {bool isNew = false}) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => CodeEditorPage(
          controller: widget.controller,
          path: path,
          isNew: isNew,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _create() async {
    final path = await showDialog<String>(
      context: context,
      builder: (context) => const _NewFileDialog(),
    );
    if (path == null || path.isEmpty || !mounted) return;
    if (!EditPaths.valid(path)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Use a path like lib/ui/my_page.dart (Dart files in lib).',
          ),
        ),
      );
      return;
    }
    await _open(path, isNew: true);
  }

  @override
  Widget build(BuildContext context) {
    final files = _files;
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.controller.projectName ?? 'Project'} · code'),
      ),
      floatingActionButton: files == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _create,
              icon: const Icon(Icons.add_rounded),
              label: const Text('New file'),
            ),
      body: _problem != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_problem!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton.tonal(
                      onPressed: _load,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            )
          : files == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 96),
                itemCount: files.length,
                itemBuilder: (context, index) {
                  final file = files[index];
                  final slash = file.path.lastIndexOf('/');
                  return ListTile(
                    leading: const Icon(Icons.description_outlined),
                    title: Text(file.path.substring(slash + 1)),
                    subtitle: Text(
                      '${file.path.substring(0, slash)} · ${_size(file.size)}',
                    ),
                    onTap: () => _open(file.path),
                  );
                },
              ),
            ),
    );
  }

  static String _size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
}

class _NewFileDialog extends StatefulWidget {
  const _NewFileDialog();

  @override
  State<_NewFileDialog> createState() => _NewFileDialogState();
}

class _NewFileDialogState extends State<_NewFileDialog> {
  final _text = TextEditingController(text: 'lib/');

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('New file'),
      content: TextField(
        controller: _text,
        autofocus: true,
        autocorrect: false,
        decoration: const InputDecoration(hintText: 'lib/ui/my_page.dart'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _text.text.trim()),
          child: const Text('Create'),
        ),
      ],
    );
  }
}
