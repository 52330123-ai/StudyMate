import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../utils/validators.dart';
import '../../widgets/captcha_field.dart';
import '../../widgets/common.dart';
import '../../widgets/subject_picker.dart';
import 'verify_email_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _bio = TextEditingController();
  final _captcha = CaptchaController();
  String _role = 'student';
  final Set<int> _subjects = {};
  late Future<List<Subject>> _catalog;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _catalog = context.read<AuthProvider>().api.subjects();
  }

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _bio]) {
      c.dispose();
    }
    _captcha.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_role == 'tutor' && _subjects.isEmpty) {
      showMessage(context, 'Choose at least one subject you can tutor.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final token = await context.read<AuthProvider>().api.register({
        'full_name': _name.text.trim(),
        'email': _email.text.trim(),
        'password': _password.text,
        'role': _role,
        if (_role == 'tutor') 'bio': _bio.text.trim(),
        if (_role == 'tutor') 'subject_ids': _subjects.toList(),
        ..._captcha.fields,
      });
      if (!mounted) return;
      await Navigator.pushReplacement(context,
          MaterialPageRoute<void>(builder: (_) => VerifyEmailScreen(token: token, email: _email.text.trim())));
    } catch (e) {
      if (!mounted) return;
      showMessage(context, '$e', error: true);
      _captcha.reload();
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Create account')),
        body: Form(
          key: _form,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'student', label: Text('Student'), icon: Icon(Icons.person)),
                  ButtonSegment(value: 'tutor', label: Text('Peer tutor'), icon: Icon(Icons.co_present)),
                ],
                selected: {_role},
                onSelectionChanged: (s) => setState(() => _role = s.first),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Full name', counterText: ''),
                validator: requiredText,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'E-mail', helperText: 'A verification code is sent here'),
                validator: validateEmail,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password', helperText: '8+ characters, letters and numbers'),
                validator: validatePassword,
              ),
              if (_role == 'tutor') ...[
                const SizedBox(height: 16),
                const SectionTitle('Subjects you can tutor'),
                FutureBuilder<List<Subject>>(
                  future: _catalog,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return TextButton.icon(
                        onPressed: () => setState(() => _catalog = context.read<AuthProvider>().api.subjects()),
                        icon: const Icon(Icons.refresh),
                        label: Text('${snapshot.error} Tap to retry.'),
                      );
                    }
                    if (!snapshot.hasData) return const LinearProgressIndicator();
                    return SubjectPicker(subjects: snapshot.data!, selected: _subjects, onChanged: () => setState(() {}));
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _bio,
                  maxLength: 500,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Short introduction (optional)'),
                ),
              ],
              const SizedBox(height: 16),
              CaptchaField(controller: _captcha),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Send verification code'),
              ),
            ]),
          ),
        ),
      );
}
