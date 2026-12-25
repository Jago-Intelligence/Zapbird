import 'dart:io';
import 'package:zapbird_protocol/zapbird_protocol.dart';

final class LocalAddress {
  const LocalAddress(this.interface, this.host);
  final String interface, host;
  bool get virtual => RegExp(
    r'^(utun|tun|tap|ppp|docker|veth|virbr|vmnet|vbox|br-|vethernet|virtualbox|vmware|hyper-v|bluetooth|loopback)',
  ).hasMatch(interface.toLowerCase());

  /// Networks that virtual machines and hotspots create on their own: VirtualBox
  /// host-only, Docker Machine, Windows hotspot sharing and WSL. A phone cannot
  /// reach them, so a real network is tried first even when the adapter has an
  /// ordinary name such as "Ethernet 2".
  bool get likelyVirtual => RegExp(
    r'^(192\.168\.(56|99|137)\.|172\.(1[6-9]|2[0-9]|3[01])\.|169\.254\.)',
  ).hasMatch(host);
  int get priority => likelyVirtual
      ? 2
      : RegExp(
          r'^(en0|eth0|wlan0|wi-fi|wifi)$',
        ).hasMatch(interface.toLowerCase())
      ? 0
      : 1;
}

Future<List<LocalAddress>> localAddresses() async => [
  for (final device in await NetworkInterface.list(
    type: InternetAddressType.IPv4,
    includeLoopback: false,
  ))
    for (final address in device.addresses)
      if (isLocalEndpoint(Uri.parse('https://${address.address}:8443')))
        LocalAddress(device.name, address.address),
];

List<LocalAddress> preferredAddresses(List<LocalAddress> addresses) {
  final candidates = addresses
      .where(
        (a) =>
            !a.virtual &&
            a.host != '127.0.0.1' &&
            isLocalEndpoint(Uri.parse('https://${a.host}:8443')),
      )
      .toList();
  candidates.sort((a, b) {
    final order = a.priority.compareTo(b.priority);
    return order != 0
        ? order
        : '${a.interface}:${a.host}'.compareTo('${b.interface}:${b.host}');
  });
  final seen = <String>{};
  return candidates.where((a) => seen.add(a.host)).toList();
}

/// This computer's Tailscale address, if Tailscale is running.
LocalAddress? tailscaleAddress(List<LocalAddress> addresses) {
  for (final address in addresses) {
    if (isTailscaleAddress(address.host)) return address;
  }
  return null;
}
