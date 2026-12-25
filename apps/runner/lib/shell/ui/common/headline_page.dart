import 'dart:math' as math;
import 'dart:ui' show lerpDouble;
import 'package:flutter/material.dart';
import '../brand/runner_logo.dart';
import 'responsive.dart';

/// A page whose title is a headline at the top, with one word marked in
/// highlighter. As the page scrolls the headline shrinks and the bar around it
/// gets shorter. The account button stays in the corner.
class HeadlinePage extends StatelessWidget {
  const HeadlinePage({
    super.key,
    required this.title,
    required this.children,
    this.highlight,
    this.marker = const Color(0xFF54C5F8),
    this.logo = false,
    this.onAccount,
  });

  final String title;

  /// The part of [title] that carries the highlighter stroke. All of it when
  /// this is not given.
  final String? highlight;

  /// The colour of the stroke.
  final Color marker;

  /// Shows the app logo beside the headline once it has shrunk.
  final bool logo;
  final List<Widget> children;
  final VoidCallback? onAccount;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final side = math.max(
          RunnerBreakpoints.gutterFor(width),
          (width - RunnerBreakpoints.contentWidth) / 2,
        );
        return CustomScrollView(
          primary: false,
          slivers: [
            SliverPersistentHeader(
              pinned: true,
              delegate: _HeadlineHeader(
                title: title,
                highlight: highlight ?? title,
                marker: marker,
                logo: logo,
                top: top,
                side: side,
                onAccount: onAccount,
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, 8, side, 24 + bottomInset),
              sliver: SliverList.list(children: children),
            ),
          ],
        );
      },
    );
  }
}

class _HeadlineHeader extends SliverPersistentHeaderDelegate {
  const _HeadlineHeader({
    required this.title,
    required this.highlight,
    required this.marker,
    required this.logo,
    required this.top,
    required this.side,
    required this.onAccount,
  });

  final String title;
  final String highlight;
  final Color marker;
  final bool logo;
  final double top;
  final double side;
  final VoidCallback? onAccount;

  static const _bar = 56.0;
  static const _grow = 40.0;
  static const _big = 40.0;
  static const _small = 22.0;

  @override
  double get minExtent => top + _bar;

  @override
  double get maxExtent => top + _bar + _grow;

  @override
  bool shouldRebuild(_HeadlineHeader old) =>
      old.title != title ||
      old.highlight != highlight ||
      old.marker != marker ||
      old.logo != logo ||
      old.top != top ||
      old.side != side ||
      old.onAccount != onAccount;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    final scheme = Theme.of(context).colorScheme;
    final t = (shrinkOffset / _grow).clamp(0.0, 1.0);
    final size = lerpDouble(_big, _small, t)!;
    final lineHeight = size * 1.15;
    // The bar between the status bar and the bottom edge of the header.
    final bar = _bar + _grow * (1 - t);
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (logo)
            Positioned(
              left: side,
              top: top + (_bar - 32) / 2,
              child: Opacity(
                opacity: Curves.easeIn.transform(t),
                child: const RunnerMark(size: 32),
              ),
            ),
          Positioned(
            left: logo ? lerpDouble(side, side + 42, t) : side,
            top: top + (bar - lineHeight) / 2,
            child: HeadlineText(
              title: title,
              highlight: highlight,
              marker: marker,
              size: size,
            ),
          ),
          Positioned(
            right: 12,
            top: top + (_bar - 48) / 2,
            child: IconButton.filledTonal(
              style: IconButton.styleFrom(
                foregroundColor: scheme.primary,
                backgroundColor: scheme.primary.withValues(alpha: .16),
              ),
              onPressed: onAccount,
              tooltip: 'Local account',
              icon: const Icon(Icons.person_outline_rounded),
            ),
          ),
          if (t > .98)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Divider(height: 1, color: scheme.outlineVariant),
            ),
        ],
      ),
    );
  }
}

/// A line of text with a highlighter stroke behind one word of it. [progress]
/// draws the stroke from left to right, from 0 to 1.
class HeadlineText extends StatelessWidget {
  const HeadlineText({
    super.key,
    required this.title,
    required this.highlight,
    required this.marker,
    required this.size,
    this.progress = 1,
  });

  final String title;
  final String highlight;
  final Color marker;
  final double size;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // The same style the Text will use, font included, or the stroke would be
    // measured on a different font than the one drawn.
    final style = DefaultTextStyle.of(context).style.merge(
      TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w700,
        letterSpacing: -size * .03,
        height: 1.15,
        color: scheme.onSurface,
      ),
    );
    final scaler = MediaQuery.textScalerOf(context);
    final from = title.indexOf(highlight);
    var word = Rect.zero;
    if (from >= 0) {
      final painter = TextPainter(
        text: TextSpan(text: title, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      final boxes = painter.getBoxesForSelection(
        TextSelection(baseOffset: from, extentOffset: from + highlight.length),
      );
      if (boxes.isNotEmpty) {
        word = boxes
            .map((b) => b.toRect())
            .reduce((a, b) => a.expandToInclude(b));
      }
      painter.dispose();
    }
    return CustomPaint(
      painter: _MarkerPainter(
        word: word,
        color: marker.withValues(alpha: .55),
        progress: progress,
      ),
      child: Text(title, style: style, textScaler: scaler, maxLines: 1),
    );
  }
}

/// A highlighter stroke over the lower part of a word, thinning out at both
/// ends the way a pen does.
class _MarkerPainter extends CustomPainter {
  const _MarkerPainter({
    required this.word,
    required this.color,
    required this.progress,
  });

  final Rect word;
  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (word.isEmpty || progress <= 0) return;
    final pad = word.height * .06;
    final full = word.right + pad;
    final left = word.left - pad;
    final stroke = Rect.fromLTRB(
      left,
      word.bottom - word.height * .58,
      left + (full - left) * progress.clamp(0.0, 1.0),
      word.bottom - word.height * .12,
    );
    final paint = Paint()
      ..shader = LinearGradient(
        colors: [
          color.withValues(alpha: 0),
          color,
          color,
          color.withValues(alpha: 0),
        ],
        stops: const [0, .06, .94, 1],
      ).createShader(stroke);
    canvas.drawRRect(
      RRect.fromRectAndRadius(stroke, Radius.circular(word.height * .08)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_MarkerPainter old) =>
      old.word != word || old.color != color || old.progress != progress;
}
