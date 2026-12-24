import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';

/// Holds the current challenge so the form can send it with its data.
class CaptchaController extends ChangeNotifier {
  String? id;
  final answer = TextEditingController();
  VoidCallback? _reload;

  /// A challenge works only once, so call this after every attempt.
  void reload() => _reload?.call();

  Map<String, Object?> get fields => {'captcha_id': id, 'captcha_answer': answer.text.trim()};

  @override
  void dispose() {
    answer.dispose();
    super.dispose();
  }
}

class CaptchaField extends StatefulWidget {
  const CaptchaField({super.key, required this.controller});
  final CaptchaController controller;

  @override
  State<CaptchaField> createState() => _CaptchaFieldState();
}

class _CaptchaFieldState extends State<CaptchaField> {
  Uint8List? _image;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.controller._reload = _load;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _image = null;
      _error = null;
    });
    widget.controller.id = null;
    widget.controller.answer.clear();
    try {
      final captcha = await context.read<AuthProvider>().api.captcha();
      if (!mounted) return;
      widget.controller.id = captcha.id;
      setState(() => _image = base64Decode(captcha.imageBase64));
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: Container(
            height: 80,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: const Color(0xFFF5F6FB), borderRadius: BorderRadius.circular(14)),
            child: image != null
                ? Image.memory(image, fit: BoxFit.contain, semanticLabel: 'CAPTCHA challenge')
                : _error != null
                    ? Padding(padding: const EdgeInsets.all(8), child: Text(_error!, textAlign: TextAlign.center))
                    : const CircularProgressIndicator(),
          ),
        ),
        IconButton(onPressed: _load, tooltip: 'New CAPTCHA', icon: const Icon(Icons.refresh)),
      ]),
      const SizedBox(height: 8),
      TextFormField(
        controller: widget.controller.answer,
        textCapitalization: TextCapitalization.characters,
        autocorrect: false,
        enableSuggestions: false,
        maxLength: 5,
        decoration: const InputDecoration(labelText: 'Type the characters above', counterText: ''),
        validator: (v) => (v?.trim().length ?? 0) == 5 ? null : 'Enter the 5 characters',
      ),
    ]);
  }
}
