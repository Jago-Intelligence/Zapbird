import 'package:flutter/material.dart';
import 'package:zapbird_flutter_adapter/zapbird_flutter_adapter.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';
import '../app/text_scale.dart';
import '../connection/preview_controller.dart';
import '../editor/file_list_page.dart';
import 'draggable_bolt.dart';
import 'offline_pill.dart';
import 'preview_view.dart';
import 'project_error_page.dart';
import 'reload_sheet.dart';

class PreviewScreen extends StatelessWidget {
  const PreviewScreen({super.key, required this.controller});
  final PreviewController controller;

  Future<void> _act(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    await action();
    final text = controller.status;
    if (controller.diagnostic == null && text.isNotEmpty) {
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(
          content: Text(text),
          duration: const Duration(milliseconds: 1800),
        ),
      );
    }
  }

  void _edit(BuildContext context) {
    Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => FileListPage(controller: controller)),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([controller, controller.log]),
    builder: (context, _) {
      final error = controller.log.latestError;
      return Scaffold(
        body: Stack(
          children: [
            Positioned.fill(child: SystemTextScale(child: _content())),
            Positioned.fill(
              child: DraggableBolt(
                enabled: !controller.busy,
                initial: controller.settings.bolt,
                onMoved: (x, y) => controller.settings.setBolt(x, y),
                onTap: () => showReloadSheet(
                  context,
                  controller: controller,
                  onAct: (action) => _act(context, action),
                  onEdit: () => _edit(context),
                  onLeave: () => Navigator.maybePop(context),
                ),
              ),
            ),
            if (controller.offline)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(child: OfflinePill(controller: controller)),
              ),
            if (error != null)
              Positioned.fill(
                child: ProjectErrorPage(
                  error: error,
                  package: controller.projectName ?? '',
                  onDismiss: controller.log.dismiss,
                  onReload: () => _act(context, controller.hotReload),
                  onRestart: () => _act(context, controller.hotRestart),
                  onEdit: controller.editable ? () => _edit(context) : null,
                  onOpen: controller.canOpenOnComputer
                      ? controller.openOnComputer
                      : null,
                ),
              ),
          ],
        ),
      );
    },
  );

  Widget _content() => controller.bytecode != null
      ? _BytecodeView(
          session: controller.bytecode!,
          bundle: controller.projectBundle,
        )
      : controller.application != null
      ? ApplicationHost(session: controller.application!, ownsSession: false)
      : controller.root != null
      ? PreviewView(root: controller.root!)
      : const Center(child: Text('Your project preview appears here'));
}

/// A bytecode project that returned a widget is shown here. One that started
/// the application itself has already taken over the screen.
class _BytecodeView extends StatelessWidget {
  const _BytecodeView({required this.session, this.bundle});
  final BytecodeSession session;
  final AssetBundle? bundle;
  @override
  Widget build(BuildContext context) {
    final entry = session.entry;
    // A new module starts afresh, so its widgets must not be matched with the
    // previous one's.
    if (entry is Widget) {
      final bundle = this.bundle;
      return KeyedSubtree(
        key: ObjectKey(session),
        child: bundle == null
            ? entry
            : DefaultAssetBundle(bundle: bundle, child: entry),
      );
    }
    return const Center(child: Text('Your project is running'));
  }
}
