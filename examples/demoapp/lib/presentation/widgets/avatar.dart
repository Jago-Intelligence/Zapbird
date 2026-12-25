import 'package:flutter/cupertino.dart';

import '../../core/theme/palette.dart';

class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.email, this.size = 46});

  final String email;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final letter = email.isEmpty ? '?' : email[0].toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: palette.ink),
      child: Text(
        letter,
        style: TextStyle(color: palette.inverse, fontWeight: FontWeight.w600),
      ),
    );
  }
}
