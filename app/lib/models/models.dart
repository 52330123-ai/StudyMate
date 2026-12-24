// Plain data classes matching the JSON returned by the PHP API.

typedef Json = Map<String, dynamic>;

List<T> listOf<T>(dynamic data, T Function(Json) convert) =>
    (data as List).map((e) => convert(e as Json)).toList();

class AppUser {
  const AppUser({required this.id, required this.fullName, required this.email, required this.role, this.bio = ''});

  final int id;
  final String fullName;
  final String email;
  final String role; // student | tutor | admin
  final String bio;

  String get firstName => fullName.split(' ').first;

  factory AppUser.fromJson(Json j) => AppUser(
        id: j['id'] as int,
        fullName: j['full_name'] as String,
        email: j['email'] as String,
        role: j['role'] as String,
        bio: j['bio'] as String? ?? '',
      );

  Json toJson() => {'id': id, 'full_name': fullName, 'email': email, 'role': role, 'bio': bio};
}

class Subject {
  const Subject(this.id, this.name);
  final int id;
  final String name;
  factory Subject.fromJson(Json j) => Subject(j['id'] as int, j['name'] as String);
}

class Room {
  const Room(this.id, this.name, this.location, this.capacity);
  final int id;
  final String name;
  final String location;
  final int capacity;
  factory Room.fromJson(Json j) =>
      Room(j['id'] as int, j['name'] as String, j['location'] as String, j['capacity'] as int);
}

class TutorProfile {
  const TutorProfile(this.user, this.subjects);
  final AppUser user;
  final List<Subject> subjects;
  factory TutorProfile.fromJson(Json j) => TutorProfile(AppUser.fromJson(j), listOf(j['subjects'], Subject.fromJson));
}

class Student {
  const Student(this.fullName, this.email);
  final String fullName;
  final String email;
  factory Student.fromJson(Json j) => Student(j['full_name'] as String, j['email'] as String);
}

class Slot {
  Slot.fromJson(Json j)
      : id = j['id'] as int,
        tutorName = j['tutor_name'] as String,
        tutorBio = j['tutor_bio'] as String? ?? '',
        subjectId = j['subject_id'] as int,
        subjectName = j['subject_name'] as String,
        roomId = j['room_id'] as int,
        roomName = j['room_name'] as String,
        roomLocation = j['room_location'] as String? ?? '',
        capacity = j['capacity'] as int,
        booked = j['booked'] as int,
        remaining = j['remaining'] as int,
        date = j['date'] as String,
        startTime = j['start_time'] as String,
        endTime = j['end_time'] as String,
        notes = j['notes'] as String? ?? '',
        state = j['state'] as String,
        myReservationId = j['my_reservation_id'] as int?,
        students = j['students'] == null ? const [] : listOf(j['students'], Student.fromJson);

  final int id;
  final String tutorName;
  final String tutorBio;
  final int subjectId;
  final String subjectName;
  final int roomId;
  final String roomName;
  final String roomLocation;
  final int capacity;
  final int booked;
  final int remaining;
  final String date; // campus local date, YYYY-MM-DD
  final String startTime; // HH:MM
  final String endTime;
  final String notes;
  final String state;
  final int? myReservationId;
  final List<Student> students;
}

class Reservation {
  Reservation.fromJson(Json j)
      : id = j['reservation_id'] as int,
        status = j['status'] as String,
        studentName = j['student_name'] as String,
        slot = Slot.fromJson(j['slot'] as Json);

  final int id;
  final String status; // upcoming | in_progress | completed | cancelled
  final String studentName;
  final Slot slot;
}

class Notice {
  Notice.fromJson(Json j)
      : id = j['id'] as int,
        type = j['type'] as String,
        title = j['title'] as String,
        message = j['message'] as String,
        time = DateTime.parse(j['time'] as String),
        read = j['read'] as bool;

  final int id;
  final String type;
  final String title;
  final String message;
  final DateTime time;
  final bool read;
}

class Reminder {
  const Reminder({required this.slotId, required this.startsAt, required this.title, required this.message});

  final int slotId;
  final DateTime startsAt;
  final String title;
  final String message;

  factory Reminder.fromJson(Json j) => Reminder(
        slotId: j['slot_id'] as int,
        startsAt: DateTime.parse(j['starts_at'] as String),
        title: j['title'] as String,
        message: j['message'] as String,
      );
}

class TutorEntry {
  TutorEntry.fromJson(Json j)
      : id = j['id'] as int,
        fullName = j['full_name'] as String,
        email = j['email'] as String,
        bio = j['bio'] as String? ?? '',
        subjects = (j['subjects'] as List).cast<String>(),
        upcomingSlots = j['upcoming_slots'] as int;

  final int id;
  final String fullName;
  final String email;
  final String bio;
  final List<String> subjects;
  final int upcomingSlots;
}

class TopHelper {
  TopHelper.fromJson(Json j)
      : fullName = j['full_name'] as String,
        completedSessions = j['completed_sessions'] as int,
        studentsHelped = j['students_helped'] as int,
        hours = (j['hours'] as num).toDouble();

  final String fullName;
  final int completedSessions;
  final int studentsHelped;
  final double hours;
}

class AdminStats {
  AdminStats.fromJson(Json j)
      : students = j['students'] as int,
        tutors = j['tutors'] as int,
        reservationsTotal = j['reservations_total'] as int,
        reservationsCancelled = j['reservations_cancelled'] as int,
        upcomingSessions = j['upcoming_sessions'] as int,
        completedSessions = j['completed_sessions'] as int,
        perSubject = {
          for (final row in j['reservations_per_subject'] as List) row['subject'] as String: row['count'] as int
        },
        topHelpers = listOf(j['top_helpers'], TopHelper.fromJson);

  final int students;
  final int tutors;
  final int reservationsTotal;
  final int reservationsCancelled;
  final int upcomingSessions;
  final int completedSessions;
  final Map<String, int> perSubject;
  final List<TopHelper> topHelpers;
}

class Captcha {
  Captcha.fromJson(Json j)
      : id = j['captcha_id'] as String,
        imageBase64 = j['image'] as String;
  final String id;
  final String imageBase64;
}
