final class ProjectIssue implements Exception {
  const ProjectIssue(this.message);
  final String message;
  @override
  String toString() => message;
}
