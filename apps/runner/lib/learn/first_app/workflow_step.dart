class WorkflowStep {
  const WorkflowStep({
    required this.id,
    required this.title,
    required this.detail,
    this.command,
    this.output,
    this.scan = false,
  });

  final String id;
  final String title;
  final String detail;
  final String? command;
  final String? output;
  final bool scan;

  String commandFor(String name) => command?.replaceAll('{name}', name) ?? '';

  String outputFor(String name) => output?.replaceAll('{name}', name) ?? '';
}
