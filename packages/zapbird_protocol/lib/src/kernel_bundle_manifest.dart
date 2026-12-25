import 'contract_exception.dart';
import 'json_fields.dart';
import 'protocol_limits.dart';
import 'runtime_descriptor.dart';

/// One file of a compiled Flutter project, addressed by content.
final class BundleFile {
  const BundleFile._(this.path, this.digest, this.size);
  final String path;
  final String digest;
  final int size;

  factory BundleFile.fromJson(Object? input) {
    final json = objectFields(input, {'path', 'digest', 'size'});
    final path = bundlePath(json['path']);
    return BundleFile._(
      path,
      stringField(json['digest'], RegExp(r'^[a-f0-9]{64}$')),
      integerField(json['size'], 0, ProtocolLimits.maxBundleFileBytes),
    );
  }

  Map<String, Object?> toJson() => {
    'path': path,
    'digest': digest,
    'size': size,
  };
}

/// A relative path inside the bundle. No traversal, no empty or dotted
/// segments, no separators other than `/`, no control characters.
String bundlePath(Object? input) {
  if (input is! String ||
      input.isEmpty ||
      input.length > ProtocolLimits.maxBundlePathLength ||
      input.startsWith('/') ||
      input.endsWith('/') ||
      RegExp(r'[\x00-\x1f\x7f-\x9f\\:]').hasMatch(input)) {
    throw const ContractException(ContractError.invalidValue);
  }
  for (final segment in input.split('/')) {
    if (segment.isEmpty || segment == '.' || segment == '..') {
      throw const ContractException(ContractError.invalidValue);
    }
  }
  return input;
}

/// Describes the compiled Flutter project a runner should start: the Flutter
/// build it was made with and the files of its asset bundle, which includes
/// the kernel program. Files are fetched by digest so unchanged ones are not
/// sent again.
final class KernelBundleManifest {
  const KernelBundleManifest._(
    this.digest,
    this.runtime,
    this.flutterVersion,
    this.engineRevision,
    this.dartVersion,
    this.files,
  );
  final String digest;
  final RuntimeDescriptor runtime;
  final String flutterVersion;
  final String engineRevision;

  /// The Dart version of the SDK that compiled the program. A runner built
  /// with a different one cannot load it.
  final String dartVersion;
  final List<BundleFile> files;

  /// The file every bundle must contain.
  static const kernelPath = 'kernel_blob.bin';

  factory KernelBundleManifest.decode(List<int> bytes) =>
      KernelBundleManifest.fromJson(decodeBundleManifest(bytes));

  factory KernelBundleManifest.fromJson(Object? input) {
    final json = objectFields(input, {
      'schemaVersion',
      'digest',
      'runtime',
      'flutter',
      'files',
    });
    schemaVersion(json['schemaVersion']);
    final flutter = objectFields(json['flutter'], {
      'version',
      'engine',
      'dart',
    });
    final list = json['files'];
    if (list is! List<Object?>) {
      throw const ContractException(ContractError.invalidShape);
    }
    if (list.isEmpty || list.length > ProtocolLimits.maxBundleFiles) {
      throw const ContractException(ContractError.limitExceeded);
    }
    final files = [for (final item in list) BundleFile.fromJson(item)];
    final paths = <String>{};
    var total = 0;
    for (final file in files) {
      if (!paths.add(file.path)) {
        throw const ContractException(ContractError.invalidValue);
      }
      total += file.size;
    }
    if (total > ProtocolLimits.maxBundleBytes) {
      throw const ContractException(ContractError.limitExceeded);
    }
    if (!paths.contains(kernelPath)) {
      throw const ContractException(ContractError.invalidValue);
    }
    return KernelBundleManifest._(
      stringField(json['digest'], RegExp(r'^[a-f0-9]{64}$')),
      RuntimeDescriptor.fromJson(json['runtime']),
      stringField(flutter['version'], RegExp(r'^[0-9A-Za-z.+_-]{1,40}$')),
      stringField(flutter['engine'], RegExp(r'^[a-f0-9]{40}$')),
      stringField(flutter['dart'], RegExp(r'^[0-9A-Za-z.+_-]{1,40}$')),
      List.unmodifiable(files),
    );
  }

  BundleFile? file(String digest) {
    for (final candidate in files) {
      if (candidate.digest == digest) return candidate;
    }
    return null;
  }

  Map<String, Object?> toJson() => {
    'schemaVersion': ProtocolLimits.schemaVersion,
    'digest': digest,
    'runtime': runtime.toJson(),
    'flutter': {
      'version': flutterVersion,
      'engine': engineRevision,
      'dart': dartVersion,
    },
    'files': [for (final file in files) file.toJson()],
  };
}
