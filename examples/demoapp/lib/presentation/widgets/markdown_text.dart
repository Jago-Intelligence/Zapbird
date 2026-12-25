import 'package:flutter/cupertino.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../core/theme/palette.dart';

class MarkdownText extends StatelessWidget {
  const MarkdownText({super.key, required this.data});

  final String data;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final base = MarkdownStyleSheet.fromCupertinoTheme(
      CupertinoTheme.of(context),
    );
    final text = TextStyle(color: palette.ink, fontSize: 16, height: 1.4);
    final heading = text.copyWith(fontWeight: FontWeight.w700);
    final code = TextStyle(
      color: palette.ink,
      fontFamily: 'Menlo',
      fontSize: 13.5,
      backgroundColor: palette.line,
    );
    return MarkdownBody(
      data: data,
      styleSheet: base.copyWith(
        p: text,
        strong: text.copyWith(fontWeight: FontWeight.w700),
        em: text.copyWith(fontStyle: FontStyle.italic),
        h1: heading.copyWith(fontSize: 22),
        h2: heading.copyWith(fontSize: 19),
        h3: heading.copyWith(fontSize: 17),
        listBullet: text,
        code: code,
        codeblockPadding: const EdgeInsets.all(12),
        codeblockDecoration: BoxDecoration(
          color: palette.background,
          borderRadius: BorderRadius.circular(12),
        ),
        blockquote: text.copyWith(color: palette.muted),
        blockquoteDecoration: BoxDecoration(
          border: Border(left: BorderSide(color: palette.muted, width: 3)),
        ),
        horizontalRuleDecoration: BoxDecoration(
          border: Border(top: BorderSide(color: palette.line)),
        ),
        blockSpacing: 10,
      ),
    );
  }
}
