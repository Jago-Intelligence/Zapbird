import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'project_assets.dart';
import 'source_graph.dart';

final class ProjectSnapshot {
  ProjectSnapshot(this.graph, this.assets);
  final SourceGraph graph;
  final Map<String, Uint8List> assets;
  String get digest {
    final packages = graph.packages.keys.toList()..sort();
    final names = assets.keys.toList()..sort();
    return sha256
        .convert(
          utf8.encode(
            jsonEncode({
              'entrypoint': graph.entrypoint,
              'sources': {
                for (final name in packages)
                  name: {
                    for (final path
                        in graph.packages[name]!.keys.toList()..sort())
                      path: sha256
                          .convert(utf8.encode(graph.packages[name]![path]!))
                          .toString(),
                  },
              },
              'assets': {
                for (final path in names)
                  path: sha256.convert(assets[path]!).toString(),
              },
            }),
          ),
        )
        .toString();
  }

  static Future<ProjectSnapshot> read(
    String root,
    ProjectManifest project, {
    required bool application,
  }) async {
    final graph = await SourceGraph.read(
      root,
      project.name,
      project.entrypoint,
      application ? 'main' : 'createPreview',
    );
    final assets = application
        ? await readProjectAssets(root, project.name)
        : <String, Uint8List>{};
    return ProjectSnapshot(graph, assets);
  }
}
