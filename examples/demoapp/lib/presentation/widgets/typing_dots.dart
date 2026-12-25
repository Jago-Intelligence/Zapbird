import 'package:flutter/cupertino.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../core/theme/palette.dart';

class TypingDots extends StatelessWidget {
  const TypingDots({super.key});

  @override
  Widget build(BuildContext context) {
    final color = context.palette.muted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2.5, vertical: 6),
            child:
                Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: color,
                      ),
                    )
                    .animate(
                      delay: (i * 160).ms,
                      onPlay: (controller) => controller.repeat(reverse: true),
                    )
                    .fade(begin: 0.25, end: 1, duration: 480.ms)
                    .scale(
                      begin: const Offset(0.7, 0.7),
                      end: const Offset(1, 1),
                      duration: 480.ms,
                    ),
          ),
      ],
    );
  }
}
