import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:studymate/core/api_client.dart';
import 'package:studymate/providers/auth_provider.dart';
import 'package:studymate/screens/auth/register_screen.dart';
import 'package:studymate/services/studymate_api.dart';

const _png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

void main() {
  testWidgets('register sends the form with the CAPTCHA, then verifies the e-mail code', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sent = <String, Map<String, dynamic>>{};

    final client = ApiClient(
      baseUrl: 'https://example.test',
      client: MockClient((request) async {
        if (request.method == 'POST') {
          sent[request.url.path] = jsonDecode(request.body) as Map<String, dynamic>;
        }
        final Object data = switch (request.url.path) {
          '/captcha' => {'captcha_id': 'c1', 'image': _png, 'expires_in': 180},
          '/subjects' => [{'id': 1, 'name': 'Mathematics'}],
          '/auth/register' => {'verification_token': 't1'},
          _ => {'message': 'ok'},
        };
        return http.Response(jsonEncode({'success': true, 'data': data}), 200);
      }),
    );
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => AuthProvider(StudyMateApi(client), remindersEnabled: false),
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const RegisterScreen())),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Peer tutor'));
    await tester.pumpAndSettle();
    Finder field(String label) => find.widgetWithText(TextFormField, label);
    await tester.enterText(field('Full name'), 'New Tutor');
    await tester.enterText(field('E-mail'), 'new@x.test');
    await tester.enterText(field('Password'), 'Passw0rdOk');
    await tester.tap(find.text('Mathematics'));
    await tester.ensureVisible(field('Type the characters above'));
    await tester.enterText(field('Type the characters above'), 'ACE34');
    await tester.ensureVisible(find.text('Send verification code'));
    await tester.tap(find.text('Send verification code'));
    await tester.pumpAndSettle();

    expect(sent['/auth/register'], containsPair('role', 'tutor'));
    expect(sent['/auth/register'], containsPair('subject_ids', [1]));
    expect(sent['/auth/register'], containsPair('captcha_id', 'c1'));

    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Verify and create account'));
    await tester.pumpAndSettle();
    expect(sent['/auth/verify'], {'verification_token': 't1', 'code': '123456'});
    expect(find.text('open'), findsOneWidget); // back where we started
  });
}
