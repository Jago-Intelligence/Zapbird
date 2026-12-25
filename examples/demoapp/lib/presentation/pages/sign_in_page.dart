import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';

import '../state/auth_controller.dart';
import '../widgets/auth_form.dart';

class SignInPage extends StatelessWidget {
  const SignInPage({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    return CupertinoPageScaffold(
      child: SafeArea(child: AuthForm(auth: auth)),
    );
  }
}
