import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';

import 'scan/scan_controls.dart';
import 'scan/scan_frame.dart';
import 'scan/scan_hint.dart';
import 'scan/scan_unavailable.dart';
import 'scan/scanner_overlay.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final _camera = MobileScannerController(formats: [BarcodeFormat.qrCode]);
  bool _done = false;
  String? _error;
  Timer? _clearError;

  @override
  void dispose() {
    _clearError?.cancel();
    unawaited(_camera.dispose());
    super.dispose();
  }

  void _detected(BarcodeCapture capture) {
    if (_done || capture.barcodes.isEmpty) return;
    final raw = capture.barcodes.first.rawValue;
    if (raw == null) return;
    try {
      final ticket = PairingTicket.decode(utf8.encode(raw));
      _done = true;
      HapticFeedback.mediumImpact();
      Navigator.pop(context, ticket);
    } catch (_) {
      setState(() => _error = 'This is not a valid Zapbird pairing QR.');
      _clearError?.cancel();
      _clearError = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _error = null);
      });
    }
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    // The camera is dark, so the status bar stays light.
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final window = ScanFrame.windowFor(size);
          return Stack(
            fit: StackFit.expand,
            children: [
              MobileScanner(
                controller: _camera,
                scanWindow: window,
                onDetect: _detected,
                errorBuilder: (context, error) => ScanUnavailable(
                  reason:
                      error.errorCode == MobileScannerErrorCode.permissionDenied
                      ? 'Allow camera access for Zapbird in Settings, then try again.'
                      : 'The camera could not be started.',
                ),
              ),
              ScannerOverlay(window: window),
              Positioned(
                left: 16,
                right: 16,
                bottom: 40,
                child: Center(child: ScanHint(error: _error)),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Stack(
                    children: [
                      Align(
                        alignment: Alignment.topLeft,
                        child: ScanRoundButton(
                          icon: Icons.close_rounded,
                          label: 'Close scanner',
                          onPressed: () => Navigator.maybePop(context),
                        ),
                      ),
                      Align(
                        alignment: Alignment.topRight,
                        child: _TorchButton(camera: _camera),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

/// The torch button. It only shows when the camera has a torch.
class _TorchButton extends StatelessWidget {
  const _TorchButton({required this.camera});

  final MobileScannerController camera;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<MobileScannerState>(
        valueListenable: camera,
        builder: (context, state, _) {
          if (state.torchState == TorchState.unavailable) {
            return const SizedBox.shrink();
          }
          final on = state.torchState == TorchState.on;
          return ScanRoundButton(
            icon: on ? Icons.flash_on_rounded : Icons.flash_off_rounded,
            label: on ? 'Turn the light off' : 'Turn the light on',
            selected: on,
            onPressed: () => unawaited(camera.toggleTorch()),
          );
        },
      );
}
