import 'package:analyzer/dart/ast/ast.dart';
import 'package:dart_eval/src/eval/compiler/context.dart';
import 'package:dart_eval/src/eval/compiler/errors.dart';
import 'package:dart_eval/src/eval/compiler/model/label.dart';
import 'package:dart_eval/src/eval/compiler/statement/statement.dart';

StatementInfo compileContinueStatement(
  ContinueStatement s,
  CompilerContext ctx,
) {
  if (s.label != null) {
    throw CompileError('Continue labels are not currently supported', s);
  }

  final loopIndex = ctx.labels.lastIndexWhere(
    (label) => label.type == LabelType.loop,
  );
  if (loopIndex == -1) {
    throw CompileError("Cannot use 'continue' outside of a loop", s);
  }

  final currentState = ctx.saveState();
  final label = ctx.labels[loopIndex];
  final offset = label.continueCleanup!(ctx);
  ctx.continueReferences.putIfAbsent(label, () => {}).add(offset);
  ctx.restoreState(currentState);
  return StatementInfo(-1);
}
