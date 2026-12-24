// Form checks for quick feedback. The PHP API repeats all of them.

String? validateEmail(String? value) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value?.trim() ?? '') ? null : 'Enter a valid e-mail address';

String? validatePassword(String? value) {
  final v = value ?? '';
  if (v.length < 8) return 'At least 8 characters';
  if (!RegExp(r'[A-Za-z]').hasMatch(v) || !RegExp(r'\d').hasMatch(v)) return 'Use letters and at least one number';
  return null;
}

String? requiredText(String? value) => (value?.trim().length ?? 0) < 3 ? 'Enter at least 3 characters' : null;
