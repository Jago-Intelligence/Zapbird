import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:network_info_plus/network_info_plus.dart';
import '../../connection/preview_controller.dart';
import 'diagnostic_screen.dart';

/// The phone's network, and whether it looks like the computer's.
class NetworkDiagnostic extends StatefulWidget {
  const NetworkDiagnostic({super.key, required this.controller});

  final PreviewController controller;

  @override
  State<NetworkDiagnostic> createState() => _NetworkDiagnosticState();
}

class _NetworkDiagnosticState extends State<NetworkDiagnostic> {
  late Future<_Network> _read = _load();

  static Future<T?> _try<T>(Future<T?> Function() read) async {
    try {
      return await read();
    } on Object catch (_) {
      return null;
    }
  }

  Future<_Network> _load() async {
    final types = await _try(() => Connectivity().checkConnectivity());
    final info = NetworkInfo();
    return _Network(
      types: types ?? const [],
      ip: await _try(info.getWifiIP),
      name: await _try(info.getWifiName),
    );
  }

  /// The first three numbers of an address, which two computers on the same
  /// home network share.
  static String? _prefix(String? address) {
    final parts = address?.split('.');
    return parts != null && parts.length == 4 ? parts.take(3).join('.') : null;
  }

  static String _typeName(ConnectivityResult type) => switch (type) {
    ConnectivityResult.wifi => 'Wi-Fi',
    ConnectivityResult.mobile => 'Mobile data',
    ConnectivityResult.ethernet => 'Ethernet',
    ConnectivityResult.vpn => 'VPN',
    ConnectivityResult.bluetooth => 'Bluetooth',
    ConnectivityResult.satellite => 'Satellite',
    ConnectivityResult.other => 'Other',
    ConnectivityResult.none => 'No connection',
  };

  @override
  Widget build(BuildContext context) => DiagnosticScreen(
    title: 'Network',
    children: [
      FutureBuilder<_Network>(
        future: _read,
        builder: (context, snapshot) {
          final data = snapshot.data;
          if (data == null) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final server = widget.controller.endpoint?.host;
          final same = _prefix(data.ip) != null && _prefix(server) != null
              ? _prefix(data.ip) == _prefix(server)
              : null;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DiagnosticGroup(
                children: [
                  DiagnosticRow(
                    label: 'Connection',
                    value: data.types.isEmpty
                        ? 'Unknown'
                        : data.types.map(_typeName).join(', '),
                    good: data.types.any((t) => t == ConnectivityResult.wifi),
                  ),
                  DiagnosticRow(
                    label: 'Wi-Fi name',
                    value: data.name ?? 'Not shown by iOS',
                  ),
                  DiagnosticRow(
                    label: 'Phone address',
                    value: data.ip ?? 'Not on Wi-Fi',
                  ),
                  DiagnosticRow(
                    label: 'Computer address',
                    value: server ?? 'Not connected',
                  ),
                ],
              ),
              if (same != null)
                Text(
                  same
                      ? 'The phone and the computer look to be on the same network.'
                      : 'The phone and the computer look to be on different networks. Join the computer’s Wi-Fi, or turn off a VPN, then scan again.',
                  style: TextStyle(
                    color: same
                        ? Colors.green
                        : Theme.of(context).colorScheme.error,
                  ),
                ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: () => setState(() => _read = _load()),
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh'),
              ),
            ],
          );
        },
      ),
    ],
  );
}

class _Network {
  const _Network({required this.types, this.ip, this.name});

  final List<ConnectivityResult> types;
  final String? ip;
  final String? name;
}
