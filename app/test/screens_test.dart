import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:studymate/core/api_client.dart';
import 'package:studymate/providers/auth_provider.dart';
import 'package:studymate/screens/admin/admin_home.dart';
import 'package:studymate/screens/auth/login_screen.dart';
import 'package:studymate/screens/student/student_home.dart';
import 'package:studymate/services/studymate_api.dart';
import 'package:studymate/theme/app_theme.dart';
import 'package:studymate/widgets/async_view.dart';

// A 1x1 PNG standing in for the CAPTCHA picture.
const _png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

final _slot = {
  'id': 1, 'tutor_id': 2, 'tutor_name': 'Maya Haddad', 'tutor_bio': '', 'subject_id': 2,
  'subject_name': 'Programming', 'room_id': 3, 'room_name': 'Computer Lab B201', 'room_location': 'Block B',
  'capacity': 8, 'booked': 2, 'remaining': 6, 'date': '2030-01-07', 'start_time': '10:00', 'end_time': '11:00',
  'starts_at': '2030-01-07T10:00:00+02:00', 'ends_at': '2030-01-07T11:00:00+02:00', 'notes': '', 'state': 'upcoming',
};

Widget app(Widget home) {
  final responses = <String, Object>{
    '/captcha': {'captcha_id': 'abc', 'image': _png, 'expires_in': 180},
    '/reservations': [
      {'reservation_id': 9, 'status': 'upcoming', 'student_name': 'Sara', 'student_email': 's@x.test', 'slot': _slot},
    ],
    '/admin/stats': {
      'students': 6, 'tutors': 3, 'reservations_total': 22, 'reservations_cancelled': 0,
      'upcoming_sessions': 5, 'completed_sessions': 9,
      'reservations_per_subject': [{'subject': 'Programming', 'count': 8}, {'subject': 'Physics', 'count': 1}],
      'top_helpers': <Object>[],
    },
  };
  final client = ApiClient(
    baseUrl: 'https://example.test',
    client: MockClient((request) async {
      final data = responses[request.url.path];
      return http.Response(
        jsonEncode(data == null
            ? {'success': false, 'error': {'code': 'X', 'message': 'Server is down.'}}
            : {'success': true, 'data': data}),
        data == null ? 500 : 200,
      );
    }),
  );
  return ChangeNotifierProvider(
    create: (_) => AuthProvider(StudyMateApi(client), remindersEnabled: false),
    child: MaterialApp(theme: buildTheme(), home: home),
  );
}

/// A small phone, so layout overflows would fail the test.
void usePhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('login validates the form and shows a CAPTCHA', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(app(const LoginScreen()));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    await tester.ensureVisible(find.text('Sign in'));
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid e-mail address'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
    expect(find.text('Enter the 5 characters'), findsOneWidget);
  });

  testWidgets('student dashboard shows the next session and its own navigation', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(app(const StudentHome()));
    await tester.pumpAndSettle();
    expect(find.text('Search'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Programming'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Programming'), findsOneWidget);
  });

  testWidgets('admin dashboard shows statistics and the subject chart', (tester) async {
    usePhone(tester);
    await tester.pumpWidget(app(const AdminHome()));
    await tester.pumpAndSettle();
    expect(find.text('Completed sessions'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Physics'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Physics'), findsOneWidget);
  });

  testWidgets('a failed load offers Retry and then recovers', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AsyncView<String>(
          load: () async => ++attempts == 1 ? throw ApiException('Offline') : 'loaded',
          builder: (_, data, _) => [Text(data)],
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Offline'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('loaded'), findsOneWidget);
  });
}
