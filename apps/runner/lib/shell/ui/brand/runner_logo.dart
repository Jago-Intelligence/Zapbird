import 'package:flutter/material.dart';

const _iconAsset = 'assets/brand/zapbird_icon.png';
const _logoAsset = 'assets/brand/zapbird_logo.png';

/// The square Zapbird icon.
class RunnerMark extends StatelessWidget {
  const RunnerMark({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(7),
    child: Image.asset(
      _iconAsset,
      width: size,
      height: size,
      fit: BoxFit.cover,
      semanticLabel: 'Zapbird',
      filterQuality: FilterQuality.medium,
    ),
  );
}

/// The full Zapbird logo, cropped to its artwork so no empty margin shows.
class RunnerWordmark extends StatelessWidget {
  const RunnerWordmark({super.key});

  // The artwork occupies the centre of the 2:1 source image.
  static const _widthFraction = .62;
  static const _heightFraction = .3;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final fullWidth = width / _widthFraction;
      final fullHeight = fullWidth / 2;
      return ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: SizedBox(
          width: width,
          height: fullHeight * _heightFraction,
          child: OverflowBox(
            maxWidth: fullWidth,
            maxHeight: fullHeight,
            child: Image.asset(
              _logoAsset,
              width: fullWidth,
              height: fullHeight,
              fit: BoxFit.cover,
              semanticLabel: 'Zapbird',
              filterQuality: FilterQuality.medium,
            ),
          ),
        ),
      );
    },
  );
}
