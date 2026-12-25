import 'package:flutter/widgets.dart';
import 'application_session.dart';

class ApplicationHost extends StatefulWidget {
  const ApplicationHost({
    super.key,
    required this.session,
    this.ownsSession = true,
  });
  final ApplicationSession session;
  final bool ownsSession;

  @override
  State<ApplicationHost> createState() => _ApplicationHostState();
}

class _ApplicationHostState extends State<ApplicationHost> {
  @override
  void didUpdateWidget(ApplicationHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) oldWidget.session.close();
  }

  @override
  Widget build(BuildContext context) =>
      KeyedSubtree(key: ObjectKey(widget.session), child: widget.session.root);

  @override
  void dispose() {
    if (widget.ownsSession) widget.session.close();
    super.dispose();
  }
}
