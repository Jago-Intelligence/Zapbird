import 'package:test/test.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

void main() {
  test('the attempt limit refuses the next load without increasing totals', () {
    final budget = BytecodeLoadBudget(maxAttempts: 2);
    budget.reserve(3);
    budget.reserve(4);
    expect(budget.exhausted, isTrue);
    expect(() => budget.reserve(1), throwsA(isA<BytecodeRestartRequired>()));
    expect(budget.attempts, 2);
    expect(budget.bytes, 7);
  });

  test('crossing the byte limit blocks further interpreter loads', () {
    final budget = BytecodeLoadBudget(maxBytes: 5);
    budget.reserve(4);
    expect(() => budget.reserve(2), throwsA(isA<BytecodeRestartRequired>()));
    expect(budget.exhausted, isTrue);
    expect(budget.bytes, 4);
    expect(() => budget.reserve(1), throwsA(isA<BytecodeRestartRequired>()));
  });

  test('invalid limits and negative sizes are rejected', () {
    expect(() => BytecodeLoadBudget(maxAttempts: 0), throwsArgumentError);
    expect(() => BytecodeLoadBudget(maxBytes: 0), throwsArgumentError);
    final budget = BytecodeLoadBudget();
    expect(() => budget.reserve(-1), throwsArgumentError);
    expect(budget.attempts, 0);
  });
}
