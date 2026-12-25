import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';

import '../state/auth_controller.dart';
import 'home_shell.dart';
import 'sign_in_page.dart';

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.select<AuthController, Object?>((a) => a.user);
    return user == null ? const SignInPage() : const HomeShell();
  }
}
