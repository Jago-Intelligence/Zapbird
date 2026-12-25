# Interpreter source

Vendored dart_eval 0.8.5, BSD-3-Clause. Copyright and license remain in LICENSE.
UPSTREAM.json records the verified pub.dev archive, the local patches and a hash
of every file. Only `lib` is kept; tests, examples and the command line tool are
not part of the build.

The patches fix compiler and runtime gaps that blocked real packages: `Object()`,
generic type parameters, list mutation through parameters, `Comparable` numbers,
`continue`, scope handling for `break`, and boxing of assignments and arguments. Each has a test in
`packages/zapbird_runtime/test/compiler_gaps_test.dart`.

Do not edit the shared package cache. Further patches need a test and an updated
provenance record. This dependency is not published by Zapbird.
