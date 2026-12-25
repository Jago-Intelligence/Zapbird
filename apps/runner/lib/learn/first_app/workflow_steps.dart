import 'workflow_step.dart';

const workflowSteps = [
  WorkflowStep(
    id: 'create',
    title: 'Create the project',
    detail: 'Makes a Flutter app and a zapbird.yaml beside it.',
    command: 'zapbird create {name}',
    output: '''
Creating project {name}...
All done!
Created zapbird.yaml in {name}.
Next:
  cd {name}
  zapbird start''',
  ),
  WorkflowStep(
    id: 'enter',
    title: 'Open the folder',
    detail: 'Run the next command from inside the project.',
    command: 'cd {name}',
  ),
  WorkflowStep(
    id: 'start',
    title: 'Start the server',
    detail: 'Builds your app and shows a QR code. Keep it running.',
    command: 'zapbird start',
    output: '''
Compiling {name} to bytecode…
Compiled 482113 bytes in 940 ms
Project: {name} · Bytecode
Pairing QR: /tmp/zapbird/pairing.png
[ QR code ]''',
  ),
  WorkflowStep(
    id: 'scan',
    title: 'Scan and approve',
    detail: 'Scan the QR code with Zapbird and approve the project.',
    scan: true,
  ),
  WorkflowStep(
    id: 'edit',
    title: 'Edit and save',
    detail:
        'Change the text in lib/main.dart and save. The phone updates in '
        'a moment.',
  ),
];
