import '../core/api_client.dart';
import '../models/models.dart';

/// One method per REST endpoint.
class StudyMateApi {
  StudyMateApi(this.client);

  final ApiClient client;

  // ---- authentication ----
  Future<Captcha> captcha() async => Captcha.fromJson(await client.get('/captcha') as Json);

  Future<String> register(Json form) async =>
      (await client.post('/auth/register', form) as Json)['verification_token'] as String;

  Future<void> verifyEmail(String token, String code) =>
      client.post('/auth/verify', {'verification_token': token, 'code': code});

  Future<void> resendCode(String token) => client.post('/auth/resend', {'verification_token': token});

  Future<Json> login(Json form) async => await client.post('/auth/login', form) as Json;

  Future<void> logout() => client.post('/auth/logout');

  Future<AppUser> me() async => AppUser.fromJson((await client.get('/auth/me') as Json)['user'] as Json);

  // ---- catalog ----
  Future<List<Subject>> subjects() async => listOf(await client.get('/subjects'), Subject.fromJson);
  Future<List<Room>> rooms() async => listOf(await client.get('/rooms'), Room.fromJson);

  // ---- student ----
  Future<List<Slot>> searchSlots(Map<String, String> filters) async =>
      listOf(await client.get('/slots', filters), Slot.fromJson);

  Future<Slot> slot(int id) async => Slot.fromJson(await client.get('/slots/$id') as Json);

  Future<void> reserve(int slotId) => client.post('/reservations', {'slot_id': slotId});

  Future<void> cancelReservation(int id) => client.delete('/reservations/$id');

  Future<List<Reservation>> reservations({bool history = false}) async => listOf(
      await client.get('/reservations', {'scope': history ? 'history' : 'upcoming'}), Reservation.fromJson);

  // ---- tutor ----
  Future<TutorProfile> tutorProfile() async => TutorProfile.fromJson(await client.get('/tutor/profile') as Json);

  Future<TutorProfile> updateTutorProfile(Json form) async =>
      TutorProfile.fromJson(await client.put('/tutor/profile', form) as Json);

  Future<List<Slot>> mySlots() async => listOf(await client.get('/tutor/slots'), Slot.fromJson);

  Future<void> saveSlot(Json form, {int? id}) =>
      id == null ? client.post('/tutor/slots', form) : client.put('/tutor/slots/$id', form);

  Future<void> deleteSlot(int id) => client.delete('/tutor/slots/$id');

  Future<List<Slot>> bookedSessions() async => listOf(await client.get('/tutor/sessions'), Slot.fromJson);

  // ---- notifications ----
  Future<List<Notice>> notifications() async => listOf(await client.get('/notifications'), Notice.fromJson);

  Future<void> markNotificationsRead() => client.post('/notifications/read');

  Future<List<Reminder>> reminders() async => listOf(await client.get('/reminders'), Reminder.fromJson);

  // ---- admin ----
  Future<AdminStats> adminStats() async => AdminStats.fromJson(await client.get('/admin/stats') as Json);

  Future<List<TutorEntry>> adminTutors() async => listOf(await client.get('/admin/tutors'), TutorEntry.fromJson);

  Future<List<Slot>> adminSlots(Map<String, String> filters) async =>
      listOf(await client.get('/admin/slots', filters), Slot.fromJson);

  Future<List<Reservation>> adminReservations(Map<String, String> filters) async =>
      listOf(await client.get('/admin/reservations', filters), Reservation.fromJson);

  Future<List<TopHelper>> topHelpers() async => listOf(await client.get('/admin/top-helpers'), TopHelper.fromJson);
}
