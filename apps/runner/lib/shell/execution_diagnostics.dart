import 'package:flutter/material.dart';
import '../kernel/execution_report.dart';
import 'ui/common/group_card.dart';

class ExecutionDiagnostics extends StatefulWidget {
  const ExecutionDiagnostics({super.key, this.capture});

  /// Reads the report. The screen reads it itself when this is not given.
  final Future<ExecutionReport> Function()? capture;

  @override
  State<ExecutionDiagnostics> createState() => _ExecutionDiagnosticsState();
}

class _ExecutionDiagnosticsState extends State<ExecutionDiagnostics> {
  late Future<ExecutionReport> _report;
  final _cancel = ReportCancel();

  Future<ExecutionReport> _read() =>
      widget.capture?.call() ?? ExecutionReport.capture(cancel: _cancel);

  @override
  void initState() {
    super.initState();
    _report = _read();
  }

  @override
  void dispose() {
    _cancel.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GroupCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FutureBuilder<ExecutionReport>(
          future: _report,
          builder: (context, snapshot) => SelectableText(
            snapshot.hasError
                ? 'Execution information unavailable. Try refreshing.'
                : snapshot.data?.text ?? 'Reading execution information…',
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'VM service availability does not prove debugger attachment or permission to run downloaded code. No service address or pairing credentials are included here.',
        ),
        TextButton(
          onPressed: () {
            final report = _read();
            setState(() {
              _report = report;
            });
          },
          child: const Text('Refresh execution information'),
        ),
      ],
    ),
  );
}
