import '../domain/failures/failure.dart';

abstract final class Validators {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static void email(String value) {
    if (!_email.hasMatch(value.trim())) {
      throw const Failure('Enter a valid email address.');
    }
  }

  static void password(String value) {
    if (value.length < 6) {
      throw const Failure('Use at least 6 characters for the password.');
    }
  }
}
