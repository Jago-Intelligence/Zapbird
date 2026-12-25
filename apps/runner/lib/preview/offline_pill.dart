import 'package:flutter/material.dart';
import '../connection/preview_controller.dart';

/// Tells the person that the app on screen is the last build the computer sent,
/// and no longer in step with it.
class OfflinePill extends StatelessWidget {
  const OfflinePill({super.key, required this.controller});

  final PreviewController controller;

  static String clock(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(time.hour)}:${two(time.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final at = controller.lastBuildAt;
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Material(
          color: const Color(0xE6000000),
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  size: 16,
                  color: Colors.white,
                ),
                const SizedBox(width: 8),
                Text(
                  at == null ? 'Offline' : 'Offline · last build ${clock(at)}',
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
