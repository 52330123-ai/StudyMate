import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

/// The account is created only after the e-mailed code is entered here.
class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key, required this.token, required this.email});

  final String token;
  final String email;

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  final _code = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) showMessage(context, '$e', error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _verify() => _run(() async {
        if (_code.text.trim().length != 6) {
          showMessage(context, 'Enter the 6-digit code.', error: true);
          return;
        }
        await context.read<AuthProvider>().api.verifyEmail(widget.token, _code.text.trim());
        if (!mounted) return;
        showMessage(context, 'E-mail verified. You can now sign in.');
        Navigator.pop(context);
      });

  Future<void> _resend() => _run(() async {
        await context.read<AuthProvider>().api.resendCode(widget.token);
        if (mounted) showMessage(context, 'A new code was sent.');
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Verify your e-mail')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Icon(Icons.mark_email_unread_outlined, size: 64, color: AppColors.indigo),
            const SizedBox(height: 16),
            Text('We sent a 6-digit code to ${widget.email}.\nYour account is created after you enter it.',
                textAlign: TextAlign.center),
            const SizedBox(height: 20),
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              maxLength: 6,
              style: const TextStyle(fontSize: 26, letterSpacing: 8),
              decoration: const InputDecoration(labelText: 'Verification code', counterText: ''),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _busy ? null : _verify, child: const Text('Verify and create account')),
            TextButton(onPressed: _busy ? null : _resend, child: const Text('Send a new code')),
          ]),
        ),
      );
}
