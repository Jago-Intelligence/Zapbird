enum ChatMode {
  goal('Goal', 'Help the user turn a goal into a clear, short plan.'),
  task('Task', 'Help the user finish a task. Be direct and concise.');

  const ChatMode(this.label, this.instruction);

  final String label;
  final String instruction;
}
