import 'dart:convert';
import 'contract_exception.dart';
import 'json_fields.dart';

abstract final class EditLimits {
  static const maxFileBytes = 256 * 1024;
  static const maxFiles = 2000;
  static const maxPathLength = 200;
  static const maxBodyBytes = 400 * 1024;
  static const maxDiagnosticsChars = 16 * 1024;
}

abstract final class EditPaths {
  static final _pattern = RegExp(
    r'^lib/(?:[A-Za-z0-9_][A-Za-z0-9_.-]*/)*[A-Za-z0-9_][A-Za-z0-9_.-]*\.dart$',
  );

  static bool valid(String path) {
    return path.length <= EditLimits.maxPathLength &&
        _pattern.hasMatch(path) &&
        !path.contains('..');
  }

  static String check(Object? value) {
    if (value is! String || !valid(value)) {
      throw const ContractException(ContractError.invalidValue);
    }
    return value;
  }
}

final class EditableFile {
  const EditableFile(this.path, this.size, this.digest);

  final String path;
  final int size;
  final String digest;
}

final class FileListing {
  const FileListing(this.files);

  final List<EditableFile> files;

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'files': [
      for (final file in files)
        {'path': file.path, 'size': file.size, 'digest': file.digest},
    ],
  };

  factory FileListing.fromJson(Object? value) {
    final json = objectFields(value, {'schemaVersion', 'files'});
    schemaVersion(json['schemaVersion']);
    final list = json['files'];
    if (list is! List<Object?> || list.length > EditLimits.maxFiles) {
      throw const ContractException(ContractError.limitExceeded);
    }
    return FileListing([
      for (final item in list)
        () {
          final fields = objectFields(item, {'path', 'size', 'digest'});
          return EditableFile(
            EditPaths.check(fields['path']),
            integerField(fields['size'], 0, EditLimits.maxFileBytes),
            stringField(fields['digest'], RegExp(r'^[a-f0-9]{64}$')),
          );
        }(),
    ]);
  }

  factory FileListing.decode(List<int> bytes) {
    return FileListing.fromJson(_decode(bytes, 1024 * 1024));
  }
}

final class FileRef {
  const FileRef(this.path);

  final String path;

  Map<String, Object?> toJson() => {'schemaVersion': 1, 'path': path};

  factory FileRef.decode(List<int> bytes) {
    final json = objectFields(_decode(bytes, 1024), {'schemaVersion', 'path'});
    schemaVersion(json['schemaVersion']);
    return FileRef(EditPaths.check(json['path']));
  }
}

final class FileContent {
  const FileContent(this.path, this.content, this.digest);

  final String path;
  final String content;
  final String digest;

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'path': path,
    'content': content,
    'digest': digest,
  };

  factory FileContent.fromJson(Object? value) {
    final json = objectFields(value, {
      'schemaVersion',
      'path',
      'content',
      'digest',
    });
    schemaVersion(json['schemaVersion']);
    return FileContent(
      EditPaths.check(json['path']),
      _text(json['content']),
      stringField(json['digest'], RegExp(r'^[a-f0-9]{64}$')),
    );
  }

  factory FileContent.decode(List<int> bytes) {
    return FileContent.fromJson(_decode(bytes, EditLimits.maxBodyBytes));
  }
}

final class FileWrite {
  FileWrite(this.path, this.content, this.base);

  final String path;
  final String content;
  final String base;

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'path': path,
    'content': content,
    'base': base,
  };

  factory FileWrite.fromJson(Object? value) {
    final json = objectFields(value, {
      'schemaVersion',
      'path',
      'content',
      'base',
    });
    schemaVersion(json['schemaVersion']);
    return FileWrite(
      EditPaths.check(json['path']),
      _text(json['content']),
      stringField(json['base'], RegExp(r'^([a-f0-9]{64})?$')),
    );
  }

  factory FileWrite.decode(List<int> bytes) {
    return FileWrite.fromJson(_decode(bytes, EditLimits.maxBodyBytes));
  }
}

final class WriteResult {
  const WriteResult(this.digest);

  final String digest;

  Map<String, Object?> toJson() => {'schemaVersion': 1, 'digest': digest};

  factory WriteResult.decode(List<int> bytes) {
    final json = objectFields(_decode(bytes, 1024), {
      'schemaVersion',
      'digest',
    });
    schemaVersion(json['schemaVersion']);
    return WriteResult(stringField(json['digest'], RegExp(r'^[a-f0-9]{64}$')));
  }
}

enum RestartMode { restart, full }

final class RestartRequest {
  const RestartRequest(this.mode);

  final RestartMode mode;

  Map<String, Object?> toJson() => {'schemaVersion': 1, 'mode': mode.name};

  factory RestartRequest.decode(List<int> bytes) {
    final json = objectFields(_decode(bytes, 256), {'schemaVersion', 'mode'});
    schemaVersion(json['schemaVersion']);
    final name = json['mode'];
    final mode = RestartMode.values.asNameMap()[name];
    if (mode == null) throw const ContractException(ContractError.invalidValue);
    return RestartRequest(mode);
  }
}

final class DiagnosticsText {
  DiagnosticsText(String text) : text = _clean(text);

  final String text;

  Map<String, Object?> toJson() => {'schemaVersion': 1, 'text': text};

  factory DiagnosticsText.decode(List<int> bytes) {
    final json = objectFields(
      _decode(bytes, 4 * EditLimits.maxDiagnosticsChars),
      {'schemaVersion', 'text'},
    );
    schemaVersion(json['schemaVersion']);
    final text = json['text'];
    if (text is! String) {
      throw const ContractException(ContractError.invalidValue);
    }
    return DiagnosticsText(text);
  }

  static String _clean(String text) {
    final plain = text.replaceAll(
      RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f]'),
      ' ',
    );
    return plain.length > EditLimits.maxDiagnosticsChars
        ? plain.substring(0, EditLimits.maxDiagnosticsChars)
        : plain;
  }
}

String _text(Object? value) {
  if (value is! String ||
      utf8.encode(value).length > EditLimits.maxFileBytes ||
      value.contains('\x00')) {
    throw const ContractException(ContractError.limitExceeded);
  }
  return value;
}

Object? _decode(List<int> bytes, int limit) {
  if (bytes.isEmpty || bytes.length > limit) {
    throw const ContractException(ContractError.limitExceeded);
  }
  try {
    return jsonDecode(utf8.decode(bytes));
  } on FormatException {
    throw const ContractException(ContractError.invalidJson);
  }
}
