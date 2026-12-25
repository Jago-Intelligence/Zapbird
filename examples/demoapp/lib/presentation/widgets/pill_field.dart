import 'package:flutter/cupertino.dart';

import '../../core/theme/palette.dart';

class PillField extends StatelessWidget {
  const PillField({
    super.key,
    required this.controller,
    required this.placeholder,
    this.obscure = false,
    this.keyboard,
  });

  final TextEditingController controller;
  final String placeholder;
  final bool obscure;
  final TextInputType? keyboard;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return CupertinoTextField(
      controller: controller,
      placeholder: placeholder,
      obscureText: obscure,
      keyboardType: keyboard,
      autocorrect: false,
      style: TextStyle(color: palette.ink),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(30),
      ),
    );
  }
}
