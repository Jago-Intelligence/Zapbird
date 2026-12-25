import 'package:flutter/widgets.dart';

/// How big the runner's own text is, against the sizes it was designed at. It
/// is the same on every phone, whatever text size the phone is set to.
const runnerTextScale = 0.92;

/// Wraps the runner's own screens so their text is [runnerTextScale] of its
/// designed size, whatever text size the phone is set to.
Widget withFixedTextSize(BuildContext context, Widget? child) => MediaQuery(
  data: MediaQuery.of(
    context,
  ).copyWith(textScaler: const TextScaler.linear(runnerTextScale)),
  child: child ?? const SizedBox.shrink(),
);

/// Gives a project that is being run the text size the phone is really set to,
/// so the person sees how their app behaves for people who change it.
class SystemTextScale extends StatelessWidget {
  const SystemTextScale({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: MediaQueryData.fromView(View.of(context)).textScaler,
    ),
    child: child,
  );
}
