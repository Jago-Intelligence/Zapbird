import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Dims everything except the scan window, draws its corners and sweeps a line
/// across it, so it is clear where to hold the code.
class ScannerOverlay extends StatefulWidget {
  const ScannerOverlay({super.key, required this.window, this.active = true});

  final Rect window;

  /// Whether the scan line moves. It stops when the person asks for less
  /// motion.
  final bool active;

  @override
  State<ScannerOverlay> createState() => _ScannerOverlayState();
}

class _ScannerOverlayState extends State<ScannerOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animate = widget.active && !MediaQuery.disableAnimationsOf(context);
    if (animate && !_sweep.isAnimating) {
      _sweep.repeat(reverse: true);
    } else if (!animate) {
      _sweep.stop();
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: AnimatedBuilder(
        animation: _sweep,
        builder: (context, _) => CustomPaint(
          size: Size.infinite,
          painter: ScannerOverlayPainter(
            window: widget.window,
            progress: Curves.easeInOut.transform(_sweep.value),
          ),
        ),
      ),
    ),
  );
}

class ScannerOverlayPainter extends CustomPainter {
  const ScannerOverlayPainter({required this.window, required this.progress});

  final Rect window;

  /// Where the scan line is, from the top of the window (0) to the bottom (1).
  final double progress;

  static const double cornerRadius = 20;
  static const double armLength = 36;

  @override
  void paint(Canvas canvas, Size size) {
    final hole = RRect.fromRectAndRadius(
      window,
      const Radius.circular(cornerRadius),
    );

    // Everything outside the window is dimmed.
    final scrim = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()..addRRect(hole),
    );
    canvas.drawPath(
      scrim,
      Paint()..color = Colors.black.withValues(alpha: .58),
    );

    // The sweep stays inside the window.
    canvas.save();
    canvas.clipRRect(hole);
    final y = window.top + window.height * progress;
    final line = Rect.fromLTRB(
      window.left + 18,
      y - 1,
      window.right - 18,
      y + 1,
    );
    canvas.drawRect(
      line,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: .9),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(line),
    );
    canvas.restore();

    // Four rounded corners mark the edges.
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final l = window.left, t = window.top, r = window.right, b = window.bottom;
    const c = cornerRadius, a = armLength;
    final corners = Path()
      // top left
      ..moveTo(l, t + a)
      ..lineTo(l, t + c)
      ..arcTo(Rect.fromLTWH(l, t, c * 2, c * 2), math.pi, math.pi / 2, false)
      ..lineTo(l + a, t)
      // top right
      ..moveTo(r - a, t)
      ..lineTo(r - c, t)
      ..arcTo(
        Rect.fromLTWH(r - c * 2, t, c * 2, c * 2),
        -math.pi / 2,
        math.pi / 2,
        false,
      )
      ..lineTo(r, t + a)
      // bottom right
      ..moveTo(r, b - a)
      ..lineTo(r, b - c)
      ..arcTo(
        Rect.fromLTWH(r - c * 2, b - c * 2, c * 2, c * 2),
        0,
        math.pi / 2,
        false,
      )
      ..lineTo(r - a, b)
      // bottom left
      ..moveTo(l + a, b)
      ..lineTo(l + c, b)
      ..arcTo(
        Rect.fromLTWH(l, b - c * 2, c * 2, c * 2),
        math.pi / 2,
        math.pi / 2,
        false,
      )
      ..lineTo(l, b - a);
    canvas.drawPath(corners, stroke);
  }

  @override
  bool shouldRepaint(ScannerOverlayPainter old) =>
      old.window != window || old.progress != progress;
}
