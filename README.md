# StudyMate

Peer Study & Tutoring Slot Reservation System — CSCI 410 Project 2 (Version 1).

Students search for peer tutors and reserve seats in study sessions; peer tutors publish
availability; an administrator monitors reservations and sees top-helper analytics.

| Part | Technology | Folder |
|---|---|---|
| Android app | Flutter / Dart | `app/` |
| REST API | PHP 8 (no framework, PDO) | `backend/` |
| Database | MySQL 8 or MariaDB 10.4+ | `database/` |

## Features
- **Student:** dashboard, search by subject / date / time window, slot details, reservation
  confirmation, upcoming reservations, history, cancel, notifications, profile.
- **Peer tutor:** dashboard, profile and subjects, create / edit / delete availability, booked
  sessions with student names, notifications.
- **Admin:** statistics, tutor directory, availability, active and past reservations filtered by
  subject / room / date, top-helper charts.
- **Security:** e-mail verification before an account exists, server-checked single-use CAPTCHA,
  hashed passwords, 24-hour sessions, role checks on every endpoint, prepared statements.
- **Rules enforced by the server:** no overlapping tutor slots, room bookings or student
  reservations; no duplicates, past slots or over-capacity; safe under concurrent requests.
- **Reminders:** Android notification one hour before each reserved or booked session.

## Run it locally (development only)
The course requires the final API and database to be **hosted online** — see
[docs/DEPLOYMENT.md](docs/DEPLOYMENT.md). For development:

1. Create a database, then import `database/schema.sql` and `database/seed.sql`.
2. Copy `backend/.env.example` to `backend/.env`; set `APP_ENV=development`, `APP_SECRET`,
   the `DB_*` values and `MAIL_DRIVER=log` (codes are written to `backend/storage/mail.log`).
3. `cd backend` then `php -S 127.0.0.1:8000 -t public public/index.php`
4. `cd app` then `flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000`
   (`10.0.2.2` is your computer as seen from the Android emulator; plain http works in debug only).

## Tests
```
cd backend
php tests/api_test.php     # API and scheduling rules, needs MySQL (drops/recreates studymate_test)
php tests/smtp_test.php    # e-mail client
cd ../app
flutter analyze
flutter test
```
Results and what has not been tested: [docs/TESTING.md](docs/TESTING.md).

## Demo accounts (from `seed.sql`)
| Role | E-mail | Password |
|---|---|---|
| Admin | admin@studymate.test | Admin@1234 |
| Tutor | maya@studymate.test (also karim@, lina@) | Tutor@1234 |
| Student | sara@studymate.test (also omar@, nour@, jad@, rami@, hana@) | Student@1234 |

These passwords are public. On the hosted server reset the admin password with
`php scripts/create_admin.php`, or remove the demo accounts after the presentation.

## Documentation
- [Project guide](docs/PROJECT_GUIDE.md) — architecture, database, flows, code tour
- [Deployment](docs/DEPLOYMENT.md) — hosting, e-mail, APK, phone
- [Testing](docs/TESTING.md)
