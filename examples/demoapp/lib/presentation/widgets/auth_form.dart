import 'package:flutter/cupertino.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/palette.dart';
import '../haptics.dart';
import '../state/auth_controller.dart';
import 'pill_button.dart';
import 'pill_field.dart';

class AuthForm extends StatefulWidget {
  const AuthForm({super.key, required this.auth});

  final AuthController auth;

  @override
  StatefulElement createElement() => StatefulElement(this);

  @override
  State<AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends State<AuthForm> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _creating = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    final action = _creating ? widget.auth.signUp : widget.auth.signIn;
    action(_email.text, _password.text);
  }

  void _toggle() {
    Haptics.select();
    widget.auth.clearMessages();
    setState(() => _creating = !_creating);
  }

  @override
  Widget build(BuildContext context) {
    final auth = widget.auth;
    final palette = context.palette;
    return Padding(
      padding: EdgeInsetsGeometry.symmetric(horizontal: 20, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 40),
          Text(
            _creating ? 'Create your account' : 'Welcome back',
            textAlign: TextAlign.start,
            style: GoogleFonts.poppins(
              fontSize: 40,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            'Sign in to chat with your assistant',
            textAlign: TextAlign.start,
            style: GoogleFonts.poppins(color: palette.muted),
          ),
          const SizedBox(height: 26),
          PillField(
            controller: _email,
            placeholder: 'Email',
            keyboard: TextInputType.emailAddress,
          ),
          const SizedBox(height: 14),
          PillField(
            controller: _password,
            placeholder: 'Password',
            obscure: true,
          ),
          const SizedBox(height: 18),
          if (auth.error != null) _Message(auth.error!, palette.danger),
          if (auth.notice != null) _Message(auth.notice!, palette.muted),
          const SizedBox(height: 8),
          PillButton(
            label: _creating ? 'Create account' : 'Sign in',
            busy: auth.busy,
            onPressed: _submit,
          ),
          Center(
            child: CupertinoButton(
              onPressed: _toggle,
              child: Text(
                _creating
                    ? 'I already have an account'
                    : 'New here? Create account',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.ink),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: color, fontSize: 14),
      ),
    );
  }
}
