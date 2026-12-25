import '../server_options.dart';

final class DevelopmentException implements Exception {
  const DevelopmentException(this.message);
  final String message;
  @override
  String toString() => message;
}

enum CheckLevel { pass, warning, fail }

final class DevelopmentCheck {
  const DevelopmentCheck(this.name, this.level, this.message);
  final String name, message;
  final CheckLevel level;
}

final class DevelopmentReport {
  const DevelopmentReport(this.options, this.checks);
  final ServerOptions options;
  final List<DevelopmentCheck> checks;
  bool get ready => !checks.any((c) => c.level == CheckLevel.fail);
  String get failures => checks
      .where((c) => c.level == CheckLevel.fail)
      .map((c) => '${c.name}: ${c.message}')
      .join('\n');
}
