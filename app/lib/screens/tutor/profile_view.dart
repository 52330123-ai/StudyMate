import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/models.dart';
import '../../providers/auth_provider.dart';
import '../../utils/validators.dart';
import '../../widgets/async_view.dart';
import '../../widgets/common.dart';
import '../../widgets/subject_picker.dart';
import '../shared/account_card.dart';

/// Profile, supported subjects and logout.
class TutorProfileView extends StatelessWidget {
  const TutorProfileView({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.read<AuthProvider>().api;
    return AsyncView<(TutorProfile, List<Subject>)>(
      load: () async => (await api.tutorProfile(), await api.subjects()),
      builder: (context, data, _) => [
        const AccountCard(),
        const SizedBox(height: 12),
        _ProfileForm(profile: data.$1, subjects: data.$2),
      ],
    );
  }
}

class _ProfileForm extends StatefulWidget {
  const _ProfileForm({required this.profile, required this.subjects});
  final TutorProfile profile;
  final List<Subject> subjects;

  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.user.fullName);
  late final _bio = TextEditingController(text: widget.profile.user.bio);
  late final Set<int> _selected = widget.profile.subjects.map((s) => s.id).toSet();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_selected.isEmpty) {
      showMessage(context, 'Choose at least one subject.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<AuthProvider>().api.updateTutorProfile(
          {'full_name': _name.text.trim(), 'bio': _bio.text.trim(), 'subject_ids': _selected.toList()});
      if (mounted) showMessage(context, 'Profile saved.');
    } catch (e) {
      if (mounted) showMessage(context, '$e', error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Full name'), validator: requiredText),
          const SizedBox(height: 12),
          TextFormField(
            controller: _bio,
            maxLines: 3,
            maxLength: 500,
            decoration: const InputDecoration(labelText: 'Introduction'),
          ),
          const SectionTitle('Supported subjects'),
          SubjectPicker(subjects: widget.subjects, selected: _selected, onChanged: () => setState(() {})),
          const SizedBox(height: 12),
          FilledButton(onPressed: _busy ? null : _save, child: const Text('Save profile')),
        ]),
      );
}
