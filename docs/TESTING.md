# Test record (24 December 2026)

## Automated
| Suite | Result |
|---|---|
| `backend/tests/api_test.php` on MySQL 8.0.46 | 142 passed, 0 failed |
| Same suite on MariaDB 10.4.27 | 142 passed, 0 failed |
| `backend/tests/smtp_test.php` (fake SMTP server) | 5 passed |
| `flutter analyze` | no issues |
| `flutter test` | 17 passed |
| `flutter build apk --release` | built |

The API suite covers registration, verification, CAPTCHA (wrong, expired, replayed), login,
24-hour expiry, logout, role checks, every overlap and capacity rule, adjacent sessions, edit and
delete restrictions, search filters, reminders, analytics, and concurrent requests
(6 students for 2 seats; one student booking overlapping slots; 3 tutors for one room; 5 rounds each).

## Manual, on an Android 17 emulator (release build, local test API)
| Check | Result |
|---|---|
| Sign in as student, tutor, admin | pass |
| Session kept after closing the app | pass |
| Search hides clashing and full sessions; reserve a seat | pass |
| Reminder notification with the app closed, exactly 1 hour before | pass |
| Logout cancels scheduled reminders | pass |
| Background task schedules a tutor's reminder for a booking made while the app was closed | pass |
| Tutor creates a slot; overlapping slot shows an error | pass |
| Admin dashboard, subject chart, top-helper charts, active reservations | pass |
| Build without a server address shows a clear message | pass |

## Also checked
Apache with the shipped `.htaccess`: URL rewriting, `Authorization` header, and `403` for
`.env`, source, log, test and script files.

## Not tested yet
- A physical phone.
- The hosted API, HTTPS, and delivery of real e-mail through an SMTP provider.
- In the running app: registration and e-mail verification (covered by API and widget tests),
  editing and deleting a slot, cancelling a reservation (covered by API tests).
- Reminders after a phone reboot.
