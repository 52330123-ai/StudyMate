# StudyMate project guide

## 1. Objective
Let students who need help (Help-Seekers) reserve study sessions offered by more experienced
students (Peer Tutors), without time clashes or overfull rooms.

## 2. Roles
| Role | Can | Cannot |
|---|---|---|
| Student | search, reserve, cancel, see reminders | create slots, see admin data |
| Peer tutor | manage own subjects and slots, see own booked students | edit other tutors' slots, reserve |
| Admin | read everything, analytics | register publicly (created by script/seed) |

## 3. Architecture
```
Flutter app  --HTTPS + JSON-->  PHP REST API  --PDO-->  MySQL
  screens -> AuthProvider / StudyMateApi -> ApiClient        public/index.php -> src/*.php
  ReminderService -> Android scheduled notifications
```
Every answer has one shape: `{"success":true,"data":...}` or
`{"success":false,"error":{"code","message","fields"}}` with a matching HTTP status
(401 not signed in, 403 wrong role, 409 rule conflict, 422 invalid input, 429 too many tries).

## 4. Database
- `users` 1—* `availability_slots` (as tutor) and 1—* `reservations` (as student)
- `users` *—* `subjects` through `tutor_subjects`
- `rooms` 1—* `availability_slots`; a room has a `capacity`
- `availability_slots` 1—* `reservations`
- `users` 1—* `auth_sessions`, `notifications`
- `email_verifications`: registrations waiting for their code
- `captcha_challenges`: open CAPTCHA puzzles

The schema is normalised: room capacity is stored once (in `rooms`), and free seats are
*counted* from reservations rather than stored, so they can never drift.

## 5. Authentication flow
1. `GET /captcha` returns a PNG and an id. Only a keyed hash of the answer is stored.
2. `POST /auth/register` checks the CAPTCHA and input, stores a **pending** registration and
   e-mails a 6-digit code (15 minutes, 5 attempts).
3. `POST /auth/verify` with the correct code creates the user. Before this there is no account.
4. `POST /auth/login` checks CAPTCHA and `password_verify`, then issues a random token.
   The server stores only its SHA-256 and `expires_at = login time + 24 h` (never extended).
5. The app keeps the token in encrypted storage (`flutter_secure_storage`), sends it as
   `Authorization: Bearer ...`, and returns to the login screen when it expires or on logout.

A CAPTCHA row is deleted on its first use, right or wrong, so it cannot be replayed.

## 6. Reservation workflow
Search → slot details → confirm → `POST /reservations`. The server, inside one transaction:
1. locks the student's row, then the slot row (`SELECT ... FOR UPDATE`);
2. rejects: missing or cancelled slot, already started, duplicate, overlap with another of the
   student's reservations, full room;
3. inserts the reservation, the notifications and the reminders.

A student can cancel until the session starts.

## 7. Scheduling conflicts
Overlap test: `existing_start < new_end AND existing_end > new_start`.
So 10:00–11:00 and 11:00–12:00 are allowed, 10:59–12:00 is not.
It is applied to a tutor's slots, to a room's slots and to a student's reservations.

**Why locks are needed:** without them two phones could both read "1 seat left" and both book it.
`FOR UPDATE` makes the second request wait until the first has committed, then it counts again.
Creating a slot locks the tutor row and the room row the same way. A unique key on
`(student_id, slot_id, active_key)` is a second barrier against duplicates.

**Capacity** means student seats: the tutor is not counted.

Slots with active reservations cannot be edited or deleted. Deleting marks a slot `cancelled`
so history is kept.

## 8. Reminders
- The server stores one reminder row per user per session (`dedup_key` is unique); it appears
  in the in-app list from one hour before.
- The phone calls `GET /reminders` and schedules a local notification at `start − 1 h`, using the
  slot id as notification id, so repeating the sync never duplicates. Cancelled sessions are removed.
- Booked less than an hour ahead: shown immediately, once.
- A background task (WorkManager, about every 15 minutes) syncs while the app is closed, so a
  tutor learns about new bookings.
- Optional backup: `scripts/send_reminders.php` e-mails reminders from a server scheduled task.

**Android limits:** the background task needs internet and a valid session, so more than 24 hours
after the last login no *new* bookings reach the phone (already scheduled reminders still fire).
Some phone brands stop background work to save battery: allow StudyMate to run in the background.
Force-stopping the app in Settings removes its alarms until it is opened again.

## 9. Analytics
A *completed session* is a non-cancelled slot whose end time passed and had at least one active
reservation. **Top helpers** are ranked by completed sessions, then students helped, then hours.
Cancelled and future bookings never count. All numbers are SQL queries in `backend/src/admin.php`.

## 10. Code tour (what to open when asked)
| Question | File |
|---|---|
| How are URLs routed and errors hidden? | `backend/public/index.php` |
| Database connection, transactions, validation | `backend/src/bootstrap.php` |
| Register, verify, login, sessions, roles | `backend/src/auth.php` |
| CAPTCHA image and check | `backend/src/captcha.php` |
| Overlap and room rules | `backend/src/slots.php` (`assert_slot_allowed`) |
| Capacity and student overlap | `backend/src/reservations.php` (`reservation_create`) |
| Charts data | `backend/src/admin.php` |
| App start and role routing | `app/lib/main.dart` |
| HTTP calls and errors | `app/lib/core/api_client.dart`, `services/studymate_api.dart` |
| Session handling | `app/lib/providers/auth_provider.dart`, `services/session_store.dart` |
| Reminders | `app/lib/services/reminder_service.dart`, `background_sync.dart` |
| Loading / error / empty / retry | `app/lib/widgets/async_view.dart` |

State management is `provider` with one `AuthProvider`; screens load their own data through
`AsyncView`. There is no other layer to explain.

## 11. Suggested demo (5 minutes)
1. Re-import `seed.sql` (fresh dates and a session about 70 minutes ahead).
2. Register a new student with a real e-mail and enter the code.
3. Sara: search by subject and date, reserve; show that the clashing session is not offered.
4. Maya: create a slot, then try an overlapping one and a room already taken.
5. Admin: dashboard, filters, top-helper charts.
6. Show the reminder notification.
