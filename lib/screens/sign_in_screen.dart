import 'package:flutter/material.dart';

import '../data/famliq_api.dart';
import '../data/format.dart';
import '../widgets/common.dart';
import 'reset_password_screen.dart';

enum AuthMode { signIn, create }

/// ON3 — Sign in, and ON4 — Create account (email).
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.api, required this.mode});
  final FamliqApi api;
  final AuthMode mode;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  late AuthMode _mode = widget.mode;
  bool _busy = false;
  bool _hidden = true;
  String? _sentTo;

  bool get _creating => _mode == AuthMode.create;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final email = _email.text.trim();
    await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
      if (_creating) {
        final needsConfirmation = await widget.api.signUp(email, _password.text);
        _password.clear();
        if (needsConfirmation && mounted) setState(() => _sentTo = email);
      } else {
        await widget.api.signIn(email, _password.text);
        _password.clear();
      }
      // A signed-in session switches the app to the family screens via the auth listener.
      if (mounted && widget.api.user != null) Navigator.of(context).popUntil((route) => route.isFirst);
    });
  }

  Future<void> _forgot() async {
    final email = _email.text.trim();
    if (!looksLikeEmail(email)) {
      showMessage(context, 'Enter your email above first.');
      return;
    }
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b),
        () => widget.api.resetPassword(email));
    if (ok && mounted) {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => ResetPasswordScreen(api: widget.api, email: email),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sentTo;
    return Scaffold(
      appBar: AppBar(),
      body: sent != null ? _checkEmail(sent) : _formBody(),
    );
  }

  Widget _checkEmail(String email) => PageBody(children: [
        const Align(alignment: Alignment.centerLeft, child: IconBadge(Icons.mark_email_read_outlined, size: 64)),
        const SizedBox(height: 18),
        ScreenTitle('Check your inbox',
            subtitle: 'We sent a confirmation link to $email. Open it, then come back and sign in.'),
        FilledButton(
          onPressed: () => setState(() {
            _sentTo = null;
            _mode = AuthMode.signIn;
          }),
          child: const Text('I’ve confirmed — sign in'),
        ),
      ]);

  Widget _formBody() => Form(
        key: _form,
        child: AutofillGroup(
          child: PageBody(children: [
            ScreenTitle(
              _creating ? 'Create your account' : 'Welcome back',
              subtitle: _creating
                  ? 'Use the email your family will invite you with.'
                  : 'Sign in to see what’s happening at home.',
            ),
            TextFormField(
              controller: _email,
              decoration: const InputDecoration(labelText: 'Email'),
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.next,
              validator: (v) => looksLikeEmail(v ?? '') ? null : 'Enter a valid email address',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _password,
              obscureText: _hidden,
              decoration: InputDecoration(
                labelText: 'Password',
                suffixIcon: IconButton(
                  tooltip: _hidden ? 'Show password' : 'Hide password',
                  icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _hidden = !_hidden),
                ),
              ),
              autofillHints: [_creating ? AutofillHints.newPassword : AutofillHints.password],
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              validator: (v) {
                if ((v ?? '').isEmpty) return 'Enter your password';
                if (_creating && v!.length < 8) return 'Use at least 8 characters';
                return null;
              },
            ),
            if (!_creating)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: _busy ? null : _forgot, child: const Text('Forgot password?')),
              ),
            const SizedBox(height: 18),
            BusyButton(label: _creating ? 'Create account' : 'Sign in', busy: _busy, onPressed: _submit),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() => _mode = _creating ? AuthMode.signIn : AuthMode.create),
              child: Text(_creating ? 'Already have an account? Sign in' : 'New to Famliq? Create an account'),
            ),
          ]),
        ),
      );
}
