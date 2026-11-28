import 'package:flutter/material.dart';

import '../data/famliq_api.dart';
import '../widgets/common.dart';

/// Password reset: the email contains a 6-digit code; the adult enters it here with a new password.
/// Works the same on web, iOS and Android because no deep link is needed.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key, required this.api, required this.email});
  final FamliqApi api;
  final String email;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hidden = true;

  @override
  void dispose() {
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b), () async {
      await widget.api.verifyRecoveryCode(widget.email, _code.text);
      await widget.api.updatePassword(_password.text);
    });
    if (ok && mounted) {
      _password.clear();
      showMessage(context, 'Password updated. You’re signed in.');
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }

  Future<void> _resend() async {
    final ok = await guarded(context, setBusy: (b) => setState(() => _busy = b),
        () => widget.api.resetPassword(widget.email));
    if (ok && mounted) showMessage(context, 'A new code is on its way to ${widget.email}.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: Form(
          key: _form,
          child: PageBody(children: [
            ScreenTitle('Set a new password',
                subtitle: 'If an account exists for ${widget.email}, we sent it a 6-digit code. Enter it below.'),
            TextFormField(
              controller: _code,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              maxLength: 6,
              decoration: const InputDecoration(labelText: '6-digit code', counterText: ''),
              style: const TextStyle(fontSize: 20, letterSpacing: 6, fontWeight: FontWeight.w600),
              validator: (v) => RegExp(r'^\d{6}$').hasMatch((v ?? '').trim()) ? null : 'Enter the 6 digits from the email',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _password,
              obscureText: _hidden,
              autofillHints: const [AutofillHints.newPassword],
              decoration: InputDecoration(
                labelText: 'New password',
                suffixIcon: IconButton(
                  tooltip: _hidden ? 'Show password' : 'Hide password',
                  icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _hidden = !_hidden),
                ),
              ),
              onFieldSubmitted: (_) => _submit(),
              validator: (v) => (v ?? '').length < 8 ? 'Use at least 8 characters' : null,
            ),
            const SizedBox(height: 20),
            BusyButton(label: 'Update password', busy: _busy, onPressed: _submit),
            const SizedBox(height: 8),
            TextButton(onPressed: _busy ? null : _resend, child: const Text('Send a new code')),
          ]),
        ),
      );
}
