import 'package:flutter/material.dart';

/// Shows [child] under a short opening animation. The app loads behind it, so
/// it is ready when the animation ends: the Zapbird mark pops in, a band of light
/// sweeps across it once, and the whole thing fades out.
class AppSplash extends StatefulWidget {
  const AppSplash({super.key, required this.child});

  final Widget child;

  /// How long the animation takes, from start to the app being fully shown.
  static const duration = Duration(milliseconds: 2500);

  @override
  State<AppSplash> createState() => _AppSplashState();
}

class _AppSplashState extends State<AppSplash>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: AppSplash.duration,
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// [from] to [to], in seconds from the start, as 0 to 1 with [curve] applied.
  double _part(double from, double to, [Curve curve = Curves.linear]) {
    final seconds =
        _controller.value * AppSplash.duration.inMilliseconds / 1000;
    return curve.transform(((seconds - from) / (to - from)).clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          if (_controller.isCompleted) return const SizedBox.shrink();
          final out = _part(2.1, 2.5, Curves.easeIn);
          final pop = _part(0, .7, Curves.easeOutBack);
          final shown = _part(0, .25);
          final shine = _part(.7, 1.7, Curves.easeInOut);
          return Opacity(
            opacity: 1 - out,
            child: ColoredBox(
              color: Theme.of(context).colorScheme.surface,
              child: Center(
                child: Opacity(
                  opacity: shown,
                  child: Transform.scale(
                    scale: .6 + .4 * pop,
                    child: _ShinyMark(shine: shine),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ],
  );
}

/// The Zapbird mark (the Z on its own, no tile) with a band of light that crosses
/// it once. [shine] runs from 0 (band before the Z) to 1 (band past it).
class _ShinyMark extends StatelessWidget {
  const _ShinyMark({required this.shine});

  final double shine;

  static const _width = 96.0;
  static const _height = _width * 312 / 344;
  static const _asset = 'assets/brand/zapbird_mark.png';

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    // The mark is dark teal on a light screen and pale teal on a dark one. The
    // band is the opposite end of that range, so it shows on either.
    final ink = dark ? const Color(0xFFCEF4EE) : const Color(0xFF162A28);
    final light = dark ? const Color(0xFF5BB2A8) : const Color(0xFFFFFFFF);
    return SizedBox(
      width: _width,
      height: _height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            _asset,
            fit: BoxFit.contain,
            color: ink,
            colorBlendMode: BlendMode.srcIn,
            semanticLabel: 'Zapbird',
            filterQuality: FilterQuality.medium,
          ),
          ExcludeSemantics(
            child: ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (rect) {
                final centre = -.4 + 1.8 * shine;
                return LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    light.withValues(alpha: 0),
                    light.withValues(alpha: .9),
                    light.withValues(alpha: 0),
                  ],
                  stops: [
                    (centre - .16).clamp(0.0, 1.0),
                    centre.clamp(0.0, 1.0),
                    (centre + .16).clamp(0.0, 1.0),
                  ],
                ).createShader(rect);
              },
              child: Image.asset(
                _asset,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
