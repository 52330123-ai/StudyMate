import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:studymate/core/api_client.dart';
import 'package:studymate/models/models.dart';
import 'package:studymate/services/reminder_service.dart';
import 'package:studymate/services/session_store.dart';
import 'package:studymate/utils/validators.dart';

ApiClient clientReturning(int status, Object body) => ApiClient(
      baseUrl: 'https://example.test/api/',
      client: MockClient((_) async => http.Response(body is String ? body : jsonEncode(body), status)),
    );

void main() {
  group('reminder scheduling', () {
    final now = DateTime.parse('2026-03-01T10:00:00+02:00');

    test('is due exactly one hour before the session', () {
      expect(reminderTime(now), now.subtract(const Duration(hours: 1)));
    });

    test('schedules when the session is more than an hour away', () {
      expect(
        decideReminder(startsAt: now.add(const Duration(hours: 2)), now: now, alreadyHandled: false),
        ReminderAction.schedule,
      );
    });

    test('shows at once when booked less than an hour before, but only once', () {
      final startsAt = now.add(const Duration(minutes: 30));
      expect(decideReminder(startsAt: startsAt, now: now, alreadyHandled: false), ReminderAction.showNow);
      expect(decideReminder(startsAt: startsAt, now: now, alreadyHandled: true), ReminderAction.nothing);
    });

    test('ignores sessions that already started', () {
      expect(decideReminder(startsAt: now, now: now, alreadyHandled: false), ReminderAction.nothing);
    });

    test('a moved session gets a new key; the same session keeps its key', () {
      Reminder at(String time) => Reminder(slotId: 5, startsAt: DateTime.parse(time), title: '', message: '');
      expect(reminderKey(at('2026-03-01T12:00:00+02:00')), reminderKey(at('2026-03-01T10:00:00Z')));
      expect(reminderKey(at('2026-03-01T12:00:00+02:00')), isNot(reminderKey(at('2026-03-01T13:00:00+02:00'))));
    });
  });

  group('API client', () {
    test('returns the data of a successful answer', () async {
      final client = clientReturning(200, {'success': true, 'data': {'x': 1}});
      expect(await client.get('/health'), {'x': 1});
    });

    test('turns an error answer into ApiException with the server message', () async {
      final client = clientReturning(409, {'success': false, 'error': {'code': 'SLOT_FULL', 'message': 'Full.'}});
      await expectLater(
        client.post('/reservations', {'slot_id': 1}),
        throwsA(isA<ApiException>()
            .having((e) => e.code, 'code', 'SLOT_FULL')
            .having((e) => e.status, 'status', 409)
            .having((e) => e.message, 'message', 'Full.')),
      );
    });

    test('reports a network failure in plain words', () async {
      final client = ApiClient(
        baseUrl: 'https://example.test',
        client: MockClient((_) async => throw http.ClientException('offline')),
      );
      await expectLater(client.get('/slots'),
          throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('Cannot reach'))));
    });

    test('survives a non-JSON error page', () async {
      final client = clientReturning(500, '<html>oops</html>');
      await expectLater(
          client.get('/slots'), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'BAD_RESPONSE')));
    });

    test('announces an expired session only when a token was sent', () async {
      var expired = 0;
      final client = clientReturning(401, {'success': false, 'error': {'code': 'SESSION_EXPIRED', 'message': 'x'}})
        ..onSessionExpired = (_) => expired++;
      await expectLater(client.get('/auth/me'), throwsA(isA<ApiException>()));
      expect(expired, 0);
      client.token = 'abc';
      await expectLater(client.get('/auth/me'), throwsA(isA<ApiException>()));
      expect(expired, 1);
    });
  });

  test('a stored session expires at its expiry time', () {
    const user = AppUser(id: 1, fullName: 'A B', email: 'a@b.co', role: 'student');
    expect(StoredSession('t', DateTime.now().add(const Duration(hours: 24)), user).isExpired, isFalse);
    expect(StoredSession('t', DateTime.now().subtract(const Duration(seconds: 1)), user).isExpired, isTrue);
  });

  test('form validators', () {
    expect(validateEmail('a@b.com'), isNull);
    expect(validateEmail('a@b'), isNotNull);
    expect(validatePassword('abc12345'), isNull);
    expect(validatePassword('abcdefgh'), isNotNull);
    expect(validatePassword('a1'), isNotNull);
  });
}
