import 'package:flutter/cupertino.dart';

import '../../core/theme/palette.dart';

class VoiceError extends StatelessWidget {
  const VoiceError({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 6),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(color: context.palette.danger, fontSize: 13),
      ),
    );
  }
}
