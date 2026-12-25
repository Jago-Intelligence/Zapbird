import 'json_fields.dart';

final class Entrypoint {
  const Entrypoint._(this.library, this.function);
  final String library;
  final String function;

  factory Entrypoint.fromJson(Object? input) {
    final json = objectFields(input, {'library', 'function'});
    return Entrypoint._(
      stringField(
        json['library'],
        RegExp(
          r'^package:[a-z][a-z0-9_]{0,63}/(?:[a-z][a-z0-9_]{0,63}/)*[a-z][a-z0-9_]{0,63}\.dart$',
        ),
      ),
      stringField(json['function'], RegExp(r'^[a-zA-Z_][a-zA-Z0-9_]{0,63}$')),
    );
  }

  Map<String, Object?> toJson() => {'library': library, 'function': function};
}
