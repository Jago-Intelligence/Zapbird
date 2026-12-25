import 'contract_exception.dart';
import 'json_fields.dart';
import 'kernel_bundle_manifest.dart' show BundleFile;
import 'protocol_limits.dart';

/// The assets of a project that runs as bytecode: its images, fonts, data files
/// and the manifests Flutter reads them through. Files are fetched by digest, so
/// the ones an edit did not touch are not sent again.
final class AssetBundleManifest {
  const AssetBundleManifest._(this.digest, this.files);
  final String digest;
  final List<BundleFile> files;

  factory AssetBundleManifest.decode(List<int> bytes) =>
      AssetBundleManifest.fromJson(decodeBundleManifest(bytes));

  factory AssetBundleManifest.fromJson(Object? input) {
    final json = objectFields(input, {'schemaVersion', 'digest', 'files'});
    schemaVersion(json['schemaVersion']);
    final list = json['files'];
    if (list is! List<Object?>) {
      throw const ContractException(ContractError.invalidShape);
    }
    if (list.length > ProtocolLimits.maxAssetFiles) {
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
    if (total > ProtocolLimits.maxAssetBytes) {
      throw const ContractException(ContractError.limitExceeded);
    }
    return AssetBundleManifest._(
      stringField(json['digest'], RegExp(r'^[a-f0-9]{64}$')),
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
    'files': [for (final file in files) file.toJson()],
  };
}
