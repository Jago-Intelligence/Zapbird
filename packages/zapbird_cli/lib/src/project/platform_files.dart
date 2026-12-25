/// Small, careful edits to `Info.plist` and `AndroidManifest.xml`.
///
/// Both are kept as text so every other line, comment and the file's own
/// indentation stay exactly as the developer wrote them. Only the top-level
/// entries Zapbird manages are read or changed.
library;

String _escape(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _unescape(String text) => text
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');

/// An XML property list, as Xcode writes `Info.plist`.
final class InfoPlist {
  InfoPlist(this.text);
  String text;

  static RegExp _keyed(String key, String value) =>
      RegExp('<key>${RegExp.escape(key)}</key>\\s*$value', dotAll: true);

  String get _indent {
    final match = RegExp(r'\n([ \t]+)<key>').firstMatch(text);
    return match?.group(1) ?? '\t';
  }

  /// Where a new top-level entry goes: before the dictionary's end.
  int get _end {
    final close = text.lastIndexOf('</dict>');
    if (close < 0) throw const FormatException('Info.plist has no <dict>');
    // Back up over the line's indentation, so the entry lines up.
    var start = close;
    while (start > 0 && (text[start - 1] == ' ' || text[start - 1] == '\t')) {
      start--;
    }
    return start;
  }

  bool has(String key) => text.contains('<key>$key</key>');

  /// The text of a string entry; null when absent or not a string.
  String? string(String key) {
    final empty = _keyed(key, r'<string\s*/>').firstMatch(text);
    if (empty != null) return '';
    final match = _keyed(key, r'<string>(.*?)</string>').firstMatch(text);
    return match == null ? null : _unescape(match.group(1)!);
  }

  void setString(String key, String value) {
    final entry = '<key>$key</key>';
    final full = _keyed(key, r'(<string>.*?</string>|<string\s*/>)');
    final match = full.firstMatch(text);
    if (match != null) {
      text = text.replaceRange(
        match.start,
        match.end,
        '$entry\n$_indent<string>${_escape(value)}</string>',
      );
      return;
    }
    final at = _end;
    text = text.replaceRange(
      at,
      at,
      '$_indent$entry\n$_indent<string>${_escape(value)}</string>\n',
    );
  }

  void setBool(String key, bool value) {
    final full = _keyed(key, r'<(true|false)\s*/>');
    final element = value ? '<true/>' : '<false/>';
    final match = full.firstMatch(text);
    if (match != null) {
      text = text.replaceRange(
        match.start,
        match.end,
        '<key>$key</key>\n$_indent$element',
      );
      return;
    }
    final at = _end;
    text = text.replaceRange(
      at,
      at,
      '$_indent<key>$key</key>\n$_indent$element\n',
    );
  }

  bool? boolean(String key) {
    final match = _keyed(key, r'<(true|false)\s*/>').firstMatch(text);
    return match == null ? null : match.group(1) == 'true';
  }

  /// Removes a string or boolean entry and the line it was on.
  void remove(String key) {
    final pattern = RegExp(
      '[ \\t]*<key>${RegExp.escape(key)}</key>\\s*'
      '(<string>.*?</string>|<string\\s*/>|<true\\s*/>|<false\\s*/>)[ \\t]*\\n?',
      dotAll: true,
    );
    text = text.replaceFirst(pattern, '');
  }

  /// The strings of an array entry; null when absent.
  List<String>? array(String key) {
    final match = _keyed(key, r'<array>(.*?)</array>').firstMatch(text);
    if (match == null) {
      return _keyed(key, r'<array\s*/>').hasMatch(text) ? [] : null;
    }
    return [
      for (final item in RegExp(
        r'<string>(.*?)</string>',
        dotAll: true,
      ).allMatches(match.group(1)!))
        _unescape(item.group(1)!),
    ];
  }

  void setArray(String key, List<String> values) {
    final inner = '$_indent$_indent';
    final body = values.isEmpty
        ? '<array/>'
        : '<array>\n${values.map((v) => '$inner<string>${_escape(v)}</string>\n').join()}$_indent</array>';
    final full = _keyed(key, r'(<array>.*?</array>|<array\s*/>)');
    final match = full.firstMatch(text);
    if (match != null) {
      text = text.replaceRange(
        match.start,
        match.end,
        '<key>$key</key>\n$_indent$body',
      );
      return;
    }
    final at = _end;
    text = text.replaceRange(
      at,
      at,
      '$_indent<key>$key</key>\n$_indent$body\n',
    );
  }

  void removeArray(String key) {
    text = text.replaceFirst(
      RegExp(
        '[ \\t]*<key>${RegExp.escape(key)}</key>\\s*(<array>.*?</array>|<array\\s*/>)[ \\t]*\\n?',
        dotAll: true,
      ),
      '',
    );
  }
}

/// `AndroidManifest.xml`: its `uses-permission` lines and the app's label.
final class AndroidManifest {
  AndroidManifest(this.text);
  String text;

  static final _permission = RegExp(
    r'''[ \t]*<uses-permission\s+android:name\s*=\s*"([^"]+)"[^>]*/>[ \t]*\n?''',
  );

  Set<String> get permissions => {
    for (final match in _permission.allMatches(text)) match.group(1)!,
  };

  void addPermission(String name) {
    if (permissions.contains(name)) return;
    final open = RegExp(r'<manifest\b[^>]*>').firstMatch(text);
    if (open == null) {
      throw const FormatException('AndroidManifest.xml has no <manifest>');
    }
    // After the other permissions when there are some, else at the top.
    final existing = _permission.allMatches(text).toList();
    final at = existing.isNotEmpty ? existing.last.end : open.end;
    final indent = RegExp(r'\n([ \t]+)<').firstMatch(text)?.group(1) ?? '    ';
    final line = '$indent<uses-permission android:name="$name" />\n';
    final before = text.substring(0, at);
    text = text.replaceRange(at, at, before.endsWith('\n') ? line : '\n$line');
  }

  void removePermission(String name) {
    text = text.replaceAllMapped(
      _permission,
      (match) => match.group(1) == name ? '' : match.group(0)!,
    );
  }

  static final _label = RegExp(
    r'(<application\b[^>]*?android:label\s*=\s*")([^"]*)(")',
  );

  String? get label {
    final match = _label.firstMatch(text);
    return match == null ? null : _unescape(match.group(2)!);
  }

  void setLabel(String value) {
    final match = _label.firstMatch(text);
    if (match != null) {
      text = text.replaceRange(
        match.start,
        match.end,
        '${match.group(1)}${_escape(value)}${match.group(3)}',
      );
      return;
    }
    final open = RegExp(r'<application\b').firstMatch(text);
    if (open == null) {
      throw const FormatException('AndroidManifest.xml has no <application>');
    }
    text = text.replaceRange(
      open.end,
      open.end,
      '\n        android:label="${_escape(value)}"',
    );
  }
}
