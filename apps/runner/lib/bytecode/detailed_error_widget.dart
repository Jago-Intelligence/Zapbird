import 'package:flutter/material.dart';
import 'project_error.dart';

/// What takes the place of a widget that failed to build. Flutter's own release
/// version shows one line; this shows what a developer needs: the message, where
/// it happened and the files the error passed through.
class DetailedErrorWidget extends StatelessWidget {
  DetailedErrorWidget(FlutterErrorDetails details)
    : error = ProjectError.fromFlutter(details),
      super(key: UniqueKey());

  final ProjectError error;

  @override
  Widget build(BuildContext context) {
    final frames = error.frames.where((f) => !_framework(f)).take(6);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFF8B1A1A),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: DefaultTextStyle(
            style: const TextStyle(
              color: Color(0xFFFFE9A8),
              fontSize: 13,
              height: 1.35,
              fontFamily: 'Menlo',
              decoration: TextDecoration.none,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  error.summary,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                for (final frame in frames)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('${frame.function ?? ''}\n  ${frame.location}'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static bool _framework(StackLine frame) {
    final file = frame.file ?? '';
    return file.startsWith('dart:') ||
        file.startsWith('package:flutter/') ||
        file.startsWith('package:flutter_');
  }
}
