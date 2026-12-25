# Flutter bindings source

Vendored flutter_eval 0.8.2, BSD-3-Clause. Copyright and license remain in LICENSE.
UPSTREAM.json records the verified pub.dev archive and local patch. The local patches add the Container.isAntiAlias host getter and forward
Scaffold background, layout, drawer and footer arguments in compiler metadata
and runtime construction. Alignment types in Align, FittedBox and
FractionallySizedBox now match AlignmentGeometry; Align keeps its optional default. The workspace
manifest pins dependencies and marks the local build 0.8.2+zapbird.4.

Do not edit the shared package cache. Follow-up patches require compatibility tests
and an updated provenance record. This dependency is not published by Zapbird.

The next patch adds list options and separated builders, text field arguments,
controller repairs and EdgeInsets.zero. The stub exports include the owned scroll
and input bindings. Each change is listed in UPSTREAM.json and covered by adapter tests.
