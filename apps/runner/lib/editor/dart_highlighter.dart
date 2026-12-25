import 'package:flutter/material.dart';

/// A text field controller that colours Dart as it is typed: comments, strings,
/// numbers, keywords and type names. It is a cheap tokenizer, not a parser, so it
/// can be wrong in odd places, and it is switched off for very large files.
class DartCodeController extends TextEditingController {
  DartCodeController({super.text});

  static const maxHighlighted = 40 * 1024;

  static const keywords = {
    'abstract',
    'as',
    'assert',
    'async',
    'await',
    'break',
    'case',
    'catch',
    'class',
    'const',
    'continue',
    'covariant',
    'default',
    'deferred',
    'do',
    'dynamic',
    'else',
    'enum',
    'export',
    'extends',
    'extension',
    'external',
    'factory',
    'false',
    'final',
    'finally',
    'for',
    'get',
    'hide',
    'if',
    'implements',
    'import',
    'in',
    'interface',
    'is',
    'late',
    'library',
    'mixin',
    'new',
    'null',
    'on',
    'operator',
    'part',
    'required',
    'rethrow',
    'return',
    'sealed',
    'set',
    'show',
    'static',
    'super',
    'switch',
    'sync',
    'this',
    'throw',
    'true',
    'try',
    'typedef',
    'var',
    'void',
    'when',
    'while',
    'with',
    'yield',
  };

  static final _token = RegExp(
    r'(//[^\n]*)|(/\*[\s\S]*?\*/)'
    r'''|('{3}[\s\S]*?'{3}|"{3}[\s\S]*?"{3}|'(?:\\.|[^'\\\n])*'|"(?:\\.|[^"\\\n])*")'''
    r'|\b(\d+(?:\.\d+)?)\b|\b([A-Z][A-Za-z0-9_]*)\b|\b([a-z_][A-Za-z0-9_]*)\b',
  );

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (text.length > maxHighlighted) {
      return TextSpan(style: style, text: text);
    }
    return highlight(text, style, Theme.of(context).brightness);
  }

  static TextSpan highlight(String text, TextStyle? style, Brightness mode) {
    final dark = mode == Brightness.dark;
    final comment = dark ? const Color(0xFF7F8C8D) : const Color(0xFF6A737D);
    final string = dark ? const Color(0xFF9ECE6A) : const Color(0xFF22863A);
    final number = dark ? const Color(0xFFFF9E64) : const Color(0xFFB45309);
    final keyword = dark ? const Color(0xFFBB9AF7) : const Color(0xFF7C3AED);
    final type = dark ? const Color(0xFF7DCFFF) : const Color(0xFF0369A1);
    final spans = <TextSpan>[];
    var index = 0;
    for (final match in _token.allMatches(text)) {
      if (match.start > index) {
        spans.add(TextSpan(text: text.substring(index, match.start)));
      }
      final piece = match.group(0)!;
      Color? color;
      if (match.group(1) != null || match.group(2) != null) {
        color = comment;
      } else if (match.group(3) != null) {
        color = string;
      } else if (match.group(4) != null) {
        color = number;
      } else if (match.group(5) != null) {
        color = type;
      } else if (keywords.contains(piece)) {
        color = keyword;
      }
      spans.add(
        color == null
            ? TextSpan(text: piece)
            : TextSpan(
                text: piece,
                style: TextStyle(
                  color: color,
                  fontStyle: color == comment ? FontStyle.italic : null,
                ),
              ),
      );
      index = match.end;
    }
    if (index < text.length) spans.add(TextSpan(text: text.substring(index)));
    return TextSpan(style: style, children: spans);
  }
}
