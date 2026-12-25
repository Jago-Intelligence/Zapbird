import 'package:demoapp/application/usecases/sign_in.dart';
import 'package:demoapp/application/usecases/sign_out.dart';
import 'package:demoapp/application/usecases/sign_up.dart';
import 'package:demoapp/application/usecases/watch_session.dart';
import 'package:demoapp/domain/failures/failure.dart';
import 'package:demoapp/presentation/state/auth_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  late FakeAuthRepository repository;
  late AuthController auth;

  setUp(() {
    repository = FakeAuthRepository();
    auth = AuthController(
      signIn: SignIn(repository),
      signUp: SignUp(repository),
      signOut: SignOut(repository),
      watchSession: WatchSession(repository),
    );
  });

  tearDown(() => auth.dispose());

  test('starts signed out', () {
    expect(auth.user, isNull);
  });

  test('signing in sets the user', () async {
    await auth.signIn('me@example.com', 'secret1');
    expect(auth.user?.email, 'me@example.com');
    expect(auth.busy, isFalse);
  });

  test('a rejected sign in shows its message', () async {
    repository.failure = const Failure('Invalid login credentials');
    await auth.signIn('me@example.com', 'secret1');
    expect(auth.error, 'Invalid login credentials');
    expect(auth.user, isNull);
  });

  test('a bad email is explained without a server call', () async {
    await auth.signIn('nope', 'secret1');
    expect(auth.error, contains('valid email'));
  });

  test('sign up that needs confirmation says so', () async {
    repository.needsConfirmation = true;
    await auth.signUp('me@example.com', 'secret1');
    expect(auth.notice, contains('confirm'));
    expect(auth.user, isNull);
  });

  test('signing out clears the user', () async {
    await auth.signIn('me@example.com', 'secret1');
    await auth.signOut();
    await Future<void>.delayed(Duration.zero);
    expect(auth.user, isNull);
  });

  test('the session changing elsewhere is followed', () async {
    repository.changes.add(testUser);
    await Future<void>.delayed(Duration.zero);
    expect(auth.user, testUser);
  });
}
