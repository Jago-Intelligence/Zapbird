final class PreviewNode {
  PreviewNode.text(String value)
    : type = 'Text',
      text = value,
      child = null,
      depth = 1 {
    if (value.length > 4096) throw StateError('Text limit exceeded');
  }
  PreviewNode.center(PreviewNode value)
    : type = 'Center',
      text = null,
      child = value,
      depth = value.depth + 1 {
    if (depth > 32) throw StateError('Tree depth exceeded');
  }
  final String type;
  final String? text;
  final PreviewNode? child;
  final int depth;
  Map<String, Object?> toJson() => type == 'Text'
      ? {'type': type, 'text': text}
      : {'type': type, 'child': child!.toJson()};
  factory PreviewNode.fromJson(Map<String, Object?> value, [int depth = 0]) {
    if (depth >= 32 || value.length != 2) throw StateError('Invalid preview');
    return switch (value['type']) {
      'Text' => PreviewNode.text(value['text'] as String),
      'Center' => PreviewNode.center(
        PreviewNode.fromJson(value['child'] as Map<String, Object?>, depth + 1),
      ),
      _ => throw StateError('Unsupported widget'),
    };
  }
}
