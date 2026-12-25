import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../application/usecases/sign_in.dart';
import '../../application/usecases/sign_out.dart';
import '../../application/usecases/sign_up.dart';
import '../../application/usecases/watch_session.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/failures/failure.dart';

class AuthController extends ChangeNotifier {
  AuthController({
    required SignIn signIn,
    required SignUp signUp,
    required SignOut signOut,
    required WatchSession watchSession,
  }) : _signIn = signIn,
       _signUp = signUp,
       _signOut = signOut,
       _user = watchSession.current {
    _subscription = watchSession().listen(_onUser);
  }

  final SignIn _signIn;
  final SignUp _signUp;
  final SignOut _signOut;
  late final StreamSubscription<AppUser?> _subscription;

  AppUser? _user;
  bool _busy = false;
  String? _error;
  String? _notice;

  AppUser? get user => _user;
  bool get busy => _busy;
  String? get error => _error;
  String? get notice => _notice;

  Future<void> signIn(String email, String password) {
    return _run(() async => _user = await _signIn(email, password));
  }

  Future<void> signUp(String email, String password) {
    return _run(() async {
      final user = await _signUp(email, password);
      if (user == null) _notice = 'Check your email to confirm your account.';
      _user = user ?? _user;
    });
  }

  Future<void> signOut() => _run(_signOut.call);

  void clearMessages() {
    _error = null;
    _notice = null;
    notifyListeners();
  }

  void _onUser(AppUser? user) {
    _user = user;
    notifyListeners();
  }

  Future<void> _run(Future<void> Function() action) async {
    _busy = true;
    _error = null;
    _notice = null;
    notifyListeners();
    try {
      await action();
    } on Failure catch (failure) {
      _error = failure.message;
    } on Object {
      _error = 'Something went wrong. Try again.';
    }
    _busy = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
