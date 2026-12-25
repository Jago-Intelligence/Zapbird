import 'package:flutter/material.dart';

/// The floating button over a running project. It can be dragged anywhere, and
/// when let go it moves to the nearest side edge, so it stays out of the way. A
/// tap opens it. The place is given and reported as fractions of the screen, so
/// it survives a change of size and can be remembered.
class DraggableBolt extends StatefulWidget {
  const DraggableBolt({
    super.key,
    required this.onTap,
    required this.onMoved,
    this.initial,
    this.enabled = true,
    this.size = 52,
    this.margin = 10,
  });

  final VoidCallback onTap;
  final void Function(double x, double y) onMoved;
  final ({double x, double y})? initial;
  final bool enabled;
  final double size;
  final double margin;

  @override
  State<DraggableBolt> createState() => _DraggableBoltState();
}

class _DraggableBoltState extends State<DraggableBolt> {
  Offset? _position;
  bool _dragging = false;

  Offset _fromFraction(Size area, EdgeInsets inset, double x, double y) {
    final minX = widget.margin;
    final maxX = area.width - widget.size - widget.margin;
    final minY = inset.top + widget.margin;
    final maxY = area.height - inset.bottom - widget.size - widget.margin;
    return Offset(
      minX + (maxX - minX) * x.clamp(0.0, 1.0),
      minY + (maxY - minY) * y.clamp(0.0, 1.0),
    );
  }

  Offset _clamp(Offset at, Size area, EdgeInsets inset) {
    return Offset(
      at.dx.clamp(widget.margin, area.width - widget.size - widget.margin),
      at.dy.clamp(
        inset.top + widget.margin,
        area.height - inset.bottom - widget.size - widget.margin,
      ),
    );
  }

  void _release(Size area, EdgeInsets inset) {
    final at = _position!;
    final left = at.dx + widget.size / 2 < area.width / 2;
    final edge = left
        ? widget.margin
        : area.width - widget.size - widget.margin;
    final settled = _clamp(Offset(edge, at.dy), area, inset);
    final minY = inset.top + widget.margin;
    final maxY = area.height - inset.bottom - widget.size - widget.margin;
    setState(() {
      _dragging = false;
      _position = settled;
    });
    final spanX = area.width - widget.size - 2 * widget.margin;
    final spanY = maxY - minY;
    widget.onMoved(
      spanX <= 0 ? 1 : (settled.dx - widget.margin) / spanX,
      spanY <= 0 ? 0 : (settled.dy - minY) / spanY,
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final area = constraints.biggest;
        final inset = MediaQuery.paddingOf(context);
        final start = widget.initial ?? (x: 1.0, y: 0.1);
        final at = _position == null
            ? _fromFraction(area, inset, start.x, start.y)
            : _clamp(_position!, area, inset);
        return Stack(
          children: [
            AnimatedPositioned(
              duration: _dragging
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              left: at.dx,
              top: at.dy,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.enabled ? widget.onTap : null,
                onPanStart: (_) => setState(() {
                  _dragging = true;
                  _position = at;
                }),
                onPanUpdate: (details) => setState(
                  () => _position = _clamp(
                    (_position ?? at) + details.delta,
                    area,
                    inset,
                  ),
                ),
                onPanEnd: (_) => _release(area, inset),
                onPanCancel: () => setState(() => _dragging = false),
                child: Opacity(
                  opacity: widget.enabled ? 1 : 0.45,
                  child: Container(
                    key: const ValueKey('reload-button'),
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      color: Colors.black,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white24),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x55000000),
                          blurRadius: 12,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.bolt_rounded, color: Colors.white),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
