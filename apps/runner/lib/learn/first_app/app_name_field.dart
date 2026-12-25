import 'package:flutter/material.dart';

final _valid = RegExp(r'^[a-z][a-z0-9_]{0,40}$');

class AppNameField extends StatefulWidget {
  const AppNameField({super.key, required this.onChanged});

  final ValueChanged<String> onChanged;

  @override
  State<AppNameField> createState() => _AppNameFieldState();
}

class _AppNameFieldState extends State<AppNameField> {
  final _controller = TextEditingController(text: 'my_app');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    autocorrect: false,
    enableSuggestions: false,
    decoration: const InputDecoration(
      labelText: 'App name',
      helperText: 'Lowercase letters, numbers and underscores',
    ),
    onChanged: (value) =>
        widget.onChanged(_valid.hasMatch(value) ? value : 'my_app'),
  );
}
