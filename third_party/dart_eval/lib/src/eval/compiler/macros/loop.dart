import 'package:dart_eval/src/eval/compiler/context.dart';
import 'package:dart_eval/src/eval/compiler/macros/macro.dart';
import 'package:dart_eval/src/eval/compiler/model/label.dart';
import 'package:dart_eval/src/eval/compiler/statement/statement.dart';
import 'package:dart_eval/src/eval/compiler/type.dart';
import 'package:dart_eval/src/eval/compiler/variable.dart';
import 'package:dart_eval/src/eval/runtime/runtime.dart';

StatementInfo macroLoop(
  CompilerContext ctx,
  AlwaysReturnType? expectedReturnType, {
  required MacroStatementClosure body,
  MacroClosure? initialization,
  MacroVariableClosure? condition,
  MacroClosure? update,
  MacroClosure? after,
  bool alwaysLoopOnce = false,
  bool updateBeforeBody = false,
}) {
  final outerDepth = ctx.allocNest.length;
  ctx.beginAllocScope();

  if (initialization != null) {
    initialization(ctx);
  }

  /// Make a save-state of the box/unbox status of all locals
  final save = ctx.saveState();

  JumpIfFalse? rewriteCond;
  int? rewritePos;
  Variable? conditionResult;
  ContextSaveState? conditionSaveState;
  var loopStart = ctx.out.length;

  ctx.beginAllocScope();
  final iterationDepth = ctx.allocNest.length;

  if (!alwaysLoopOnce && condition != null) {
    conditionResult = condition(ctx).unboxIfNeeded(ctx);
    conditionSaveState = ctx.saveState();
    rewriteCond = JumpIfFalse.make(conditionResult.scopeFrameOffset, -1);
    rewritePos = ctx.pushOp(rewriteCond, JumpIfFalse.LEN);
  }

  var pops = ctx.peekAllocPops();

  if (update != null && updateBeforeBody) {
    update(ctx);
  }

  final label = CompilerLabel(
    LabelType.loop,
    loopStart,
    (ctx) {
      // `break` leaves every scope the loop opened, however many blocks and
      // branches are open around it.
      ctx.popN(ctx.allocNest.skip(outerDepth).fold(0, (a, b) => a + b));

      /// Box/unbox variables that were declared outside the loop and changed in
      /// the loop body to match the save state
      ctx.resolveBranchStateDiscontinuity(save);

      if (conditionSaveState != null) {
        ctx.restoreBoxingState(conditionSaveState);
        ctx.resolveBranchStateDiscontinuity(save);
      }

      return ctx.pushOp(JumpConstant.make(-1), JumpConstant.LEN);
    },
    continueCleanup: (ctx) {
      // `continue` stays inside the iteration scope and jumps to the end of the
      // body. Release whatever the enclosing blocks and branches allocated and
      // match the boxing state.
      ctx.popN(ctx.allocNest.skip(iterationDepth).fold(0, (a, b) => a + b));
      ctx.resolveBranchStateDiscontinuity(save);
      return ctx.pushOp(JumpConstant.make(-1), JumpConstant.LEN);
    },
  );

  ctx.labels.add(label);
  final statementResult = body(ctx, expectedReturnType);
  ctx.labels.removeLast();

  final bodyFallsThrough =
      !(statementResult.willAlwaysThrow || statementResult.willAlwaysReturn);
  final hasContinue = ctx.continueReferences.containsKey(label);

  if (bodyFallsThrough || hasContinue) {
    if (hasContinue) {
      // Every path into the join point leaves locals in the loop's entry state.
      if (bodyFallsThrough) {
        ctx.resolveBranchStateDiscontinuity(save);
      } else {
        ctx.restoreBoxingState(save);
      }
      ctx.resolveContinue(label);
    }
    if (update != null && !updateBeforeBody) {
      update(ctx);
    }

    /// For do-while type loops, execute the condition check after the body
    if (alwaysLoopOnce && condition != null) {
      conditionResult = condition(ctx).unboxIfNeeded(ctx);
      rewriteCond = JumpIfFalse.make(conditionResult.scopeFrameOffset, -1);
      rewritePos = ctx.pushOp(rewriteCond, JumpIfFalse.LEN);
    }

    ctx.endAllocScope();

    /// Box/unbox variables that were declared outside the loop and changed in
    /// the loop body to match the save state
    ctx.resolveBranchStateDiscontinuity(save);

    ctx.pushOp(JumpConstant.make(loopStart), JumpConstant.LEN);
  } else {
    pops = 0;
  }

  if (rewritePos != null) {
    ctx.rewriteOp(
      rewritePos,
      JumpIfFalse.make(conditionResult!.scopeFrameOffset, ctx.out.length),
      0,
    );
  }

  if (conditionSaveState != null) {
    ctx.restoreBoxingState(conditionSaveState);
    ctx.resolveBranchStateDiscontinuity(save);
  }

  if (after != null) {
    after(ctx);
  }

  ctx.endAllocScope(popAdjust: pops);
  ctx.resolveLabel(label);

  return statementResult;
}
