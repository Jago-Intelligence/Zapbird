import 'package:flutter/material.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_transport/zapbird_transport.dart';
import '../connection/preview_controller.dart';
import 'dart_highlighter.dart';
import 'symbol_bar.dart';

/// Edits one Dart file of the project that is running. Saving writes it on the
/// computer, which builds it and sends the result back, so the change shows up
/// in the preview a moment later.
class CodeEditorPage extends StatefulWidget {
  const CodeEditorPage({
    super.key,
    required this.controller,
    required this.path,
    this.isNew = false,
  });

  final PreviewController controller;
  final String path;
  final bool isNew;

  @override
  State<CodeEditorPage> createState() => _CodeEditorPageState();
}

class _CodeEditorPageState extends State<CodeEditorPage> {
  final _code = DartCodeController();
  final _undo = UndoHistoryController();
  final _focus = FocusNode();
  String _saved = '';
  String _base = '';
  bool _loading = true;
  bool _saving = false;
  String? _problem;
  String? _note;

  bool get _dirty => _code.text != _saved;

  @override
  void initState() {
    super.initState();
    _code.addListener(_changed);
    if (widget.isNew) {
      _loading = false;
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    _code.removeListener(_changed);
    _code.dispose();
    _undo.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _problem = null;
    });
    try {
      final file = await widget.controller.readFile(widget.path);
      if (!mounted) return;
      _code.text = file.content;
      _saved = file.content;
      _base = file.digest;
      _undo.value = UndoHistoryValue.empty;
      setState(() => _loading = false);
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _problem = _describe(error);
        });
      }
    }
  }

  Future<void> _save() async {
    if (_saving || !_dirty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _problem = null;
      _note = null;
    });
    final text = _code.text;
    try {
      final result = await widget.controller.writeFile(
        FileWrite(widget.path, text, _base),
      );
      if (!mounted) return;
      setState(() {
        _saved = text;
        _base = result.digest;
        _saving = false;
        _note = 'Saved. Your computer is building it.';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _problem = _describe(error);
      });
    }
  }

  String _describe(Object error) {
    if (error is TransportException) {
      return switch (error.code) {
        'http_409' =>
          'This file changed on your computer after you opened it. Reload it '
              'to see the new version, or copy your text first.',
        'http_413' => 'This file is too large to edit on a phone.',
        'http_415' => 'This file is not UTF-8 text.',
        'http_400' => 'This file cannot be edited from the phone.',
        'http_404' => 'This file is not on your computer any more.',
        'connection_closed' ||
        'session_expired' => 'The connection ended. Scan a fresh QR to edit.',
        _ => 'Could not reach your computer (${error.code}).',
      };
    }
    return 'Something went wrong: $error';
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard your changes?'),
        content: const Text('This file has changes that are not saved.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return leave ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopScope<void>(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmDiscard()) navigator.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.path.split('/').last,
            style: const TextStyle(fontSize: 17),
          ),
          actions: [
            ValueListenableBuilder<UndoHistoryValue>(
              valueListenable: _undo,
              builder: (context, value, _) => Row(
                children: [
                  IconButton(
                    tooltip: 'Undo',
                    onPressed: value.canUndo ? _undo.undo : null,
                    icon: const Icon(Icons.undo_rounded),
                  ),
                  IconButton(
                    tooltip: 'Redo',
                    onPressed: value.canRedo ? _undo.redo : null,
                    icon: const Icon(Icons.redo_rounded),
                  ),
                ],
              ),
            ),
            if (_saving)
              const Padding(
                padding: EdgeInsets.all(14),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              TextButton(
                onPressed: _dirty ? _save : null,
                child: const Text('Save'),
              ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (_problem != null) _banner(scheme, _problem!, error: true),
              if (_note != null && _problem == null && !_dirty)
                _banner(scheme, _note!),
              Expanded(child: _body()),
              SymbolBar(controller: _code),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_problem != null && _code.text.isEmpty && !widget.isNew) {
      return Center(
        child: FilledButton.tonal(
          onPressed: _load,
          child: const Text('Try again'),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: TextField(
        controller: _code,
        focusNode: _focus,
        undoController: _undo,
        expands: true,
        maxLines: null,
        minLines: null,
        keyboardType: TextInputType.multiline,
        textAlignVertical: TextAlignVertical.top,
        autocorrect: false,
        enableSuggestions: false,
        smartDashesType: SmartDashesType.disabled,
        smartQuotesType: SmartQuotesType.disabled,
        textCapitalization: TextCapitalization.none,
        style: const TextStyle(
          fontFamily: 'Menlo',
          fontSize: 13.5,
          height: 1.45,
        ),
        decoration: const InputDecoration(border: InputBorder.none),
      ),
    );
  }

  Widget _banner(ColorScheme scheme, String text, {bool error = false}) {
    return Container(
      width: double.infinity,
      color: error ? scheme.errorContainer : scheme.secondaryContainer,
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: error
                    ? scheme.onErrorContainer
                    : scheme.onSecondaryContainer,
                fontSize: 13,
              ),
            ),
          ),
          if (error && _problem?.startsWith('This file changed') == true)
            TextButton(onPressed: _load, child: const Text('Reload')),
        ],
      ),
    );
  }
}
