-- StudyMate demonstration data.
-- WARNING: this DELETES all existing rows first. Run it on a demo database only.
-- All dates are relative to the moment of import, so re-import it on the demo day.
--
-- Demo accounts (change or remove them on a public server):
--   Admin    admin@studymate.test     Admin@1234
--   Tutors   maya@ / karim@ / lina@studymate.test     Tutor@1234
--   Students sara@ / omar@ / nour@ / jad@ / rami@ / hana@studymate.test   Student@1234

SET NAMES utf8mb4;
-- Keep CURDATE()/NOW() in campus time; must match APP_TIMEZONE.
SET time_zone = '+02:00';

DELETE FROM notifications;
DELETE FROM reservations;
DELETE FROM availability_slots;
DELETE FROM tutor_subjects;
DELETE FROM auth_sessions;
DELETE FROM email_verifications;
DELETE FROM captcha_challenges;
DELETE FROM rooms;
DELETE FROM subjects;
DELETE FROM users;

INSERT INTO subjects (id, name) VALUES
  (1,'Mathematics'),(2,'Programming'),(3,'Database Systems'),(4,'Networking'),(5,'English'),(6,'Physics');

INSERT INTO rooms (id, name, location, capacity) VALUES
  (1,'Study Room A101','Block A, 1st floor',4),
  (2,'Study Room A102','Block A, 1st floor',2),
  (3,'Computer Lab B201','Block B, 2nd floor',8),
  (4,'Library Pod L1','Library, ground floor',3),
  (5,'Seminar Room C301','Block C, 3rd floor',12);

INSERT INTO users (id, full_name, email, password_hash, role, bio) VALUES
  (1,'Campus Admin','admin@studymate.test','$2y$10$ozviSJ4IYLV.G0HuSARR6upZJ4wzI/NTrcw9vqoonH3Wzgo8sLZzO','admin',''),
  (2,'Maya Haddad','maya@studymate.test','$2y$10$f4zptayh.MsPXDfn1ynks.vdoUNzbioV.vzwk5LJS01FkR.Jd6fgy','tutor','Third-year CS student. I enjoy explaining programming and databases.'),
  (3,'Karim Nassar','karim@studymate.test','$2y$10$f4zptayh.MsPXDfn1ynks.vdoUNzbioV.vzwk5LJS01FkR.Jd6fgy','tutor','Math and physics helper. Bring your problem sets.'),
  (4,'Lina Farah','lina@studymate.test','$2y$10$f4zptayh.MsPXDfn1ynks.vdoUNzbioV.vzwk5LJS01FkR.Jd6fgy','tutor','Networking labs and English writing support.'),
  (5,'Sara Khoury','sara@studymate.test','$2y$10$8dh4vN9U2BuxXPSOl6wJIOICeKTSvdR5dzXnMGdZqP5SstxhC0uqS','student',''),
  (6,'Omar Saleh','omar@studymate.test','$2y$10$8dh4vN9U2BuxXPSOl6wJIOICeKTSvdR5dzXnMGdZqP5SstxhC0uqS','student',''),
  (7,'Nour Aziz','nour@studymate.test','$2y$10$8dh4vN9U2BuxXPSOl6wJIOICeKTSvdR5dzXnMGdZqP5SstxhC0uqS','student',''),
  (8,'Jad Mansour','jad@studymate.test','$2y$10$8dh4vN9U2BuxXPSOl6wJIOICeKTSvdR5dzXnMGdZqP5SstxhC0uqS','student',''),
  (9,'Rami Daher','rami@studymate.test','$2y$10$8dh4vN9U2BuxXPSOl6wJIOICeKTSvdR5dzXnMGdZqP5SstxhC0uqS','student',''),
  (10,'Hana Saab','hana@studymate.test','$2y$10$8dh4vN9U2BuxXPSOl6wJIOICeKTSvdR5dzXnMGdZqP5SstxhC0uqS','student','');

INSERT INTO tutor_subjects (tutor_id, subject_id) VALUES
  (2,2),(2,3),(3,1),(3,6),(4,4),(4,5);

-- Past sessions (feed history and the top-helper analytics)
INSERT INTO availability_slots (id, tutor_id, subject_id, room_id, slot_date, start_time, end_time, notes) VALUES
  (1,2,2,3, CURDATE() - INTERVAL 14 DAY,'10:00','11:00','Loops and functions'),
  (2,2,3,1, CURDATE() - INTERVAL 10 DAY,'12:00','13:00','ER diagrams'),
  (3,2,2,3, CURDATE() - INTERVAL 7 DAY,'14:00','15:00','Object-oriented basics'),
  (4,2,3,1, CURDATE() - INTERVAL 3 DAY,'10:00','11:30','SQL joins'),
  (5,3,1,4, CURDATE() - INTERVAL 12 DAY,'09:00','10:00','Integration'),
  (6,3,6,1, CURDATE() - INTERVAL 6 DAY,'11:00','12:00','Kinematics'),
  (7,3,1,4, CURDATE() - INTERVAL 2 DAY,'09:00','10:00','Linear algebra'),
  (8,4,4,3, CURDATE() - INTERVAL 9 DAY,'15:00','16:00','Subnetting'),
  (9,4,5,2, CURDATE() - INTERVAL 4 DAY,'13:00','14:00','Essay structure');

-- Upcoming sessions
INSERT INTO availability_slots (id, tutor_id, subject_id, room_id, slot_date, start_time, end_time, notes) VALUES
  (10,2,2,3, CURDATE() + INTERVAL 1 DAY,'10:00','11:00','Debugging clinic'),
  (11,2,3,1, CURDATE() + INTERVAL 1 DAY,'11:00','12:00','Normalization (back to back with the clinic)'),
  (12,3,1,4, CURDATE() + INTERVAL 1 DAY,'10:00','11:00','Derivatives review'),
  (13,4,4,2, CURDATE() + INTERVAL 1 DAY,'14:00','15:00','Routing basics (2 seats)'),
  (14,3,6,5, CURDATE() + INTERVAL 2 DAY,'09:00','10:30','Exam preparation'),
  (15,4,5,1, CURDATE() + INTERVAL 2 DAY,'12:00','13:00','Presentation practice'),
  (16,2,2,3, CURDATE() + INTERVAL 4 DAY,'16:00','17:30','Flutter and Dart help'),
  (17,3,1,4, CURDATE() + INTERVAL 5 DAY,'13:00','14:00','Probability');

INSERT INTO reservations (slot_id, student_id) VALUES
  (1,5),(1,6),(1,7),(2,8),(2,9),(3,5),(3,10),(4,6),(4,7),
  (5,8),(5,9),(6,10),(7,5),
  (8,6),(8,7),(9,9),
  (10,5),(10,6),(12,7),(13,8),(13,9),(16,10);

-- A session starting in about 70 minutes, to demonstrate the 1-hour reminder
-- (skipped only if you import between about 21:30 and midnight).
SET @soon := DATE_ADD(NOW(), INTERVAL 70 MINUTE);
SET @soon := DATE_SUB(@soon, INTERVAL SECOND(@soon) SECOND);

INSERT INTO availability_slots (id, tutor_id, subject_id, room_id, slot_date, start_time, end_time, notes)
SELECT 18,2,2,5, DATE(@soon), TIME(@soon), ADDTIME(TIME(@soon),'01:00:00'), 'Reminder demo session'
FROM DUAL WHERE DATE(@soon) = CURDATE() AND TIME(@soon) <= '22:30:00';

INSERT INTO reservations (slot_id, student_id)
SELECT id, 5 FROM availability_slots WHERE id = 18;

-- Reminders (visible one hour before the session) for all upcoming reservations
INSERT INTO notifications (user_id, slot_id, type, title, message, visible_at, dedup_key)
SELECT r.student_id, s.id, 'reminder', 'Session in 1 hour',
       CONCAT(sb.name, ' with ', t.full_name, ' in ', rm.name, ' at ', TIME_FORMAT(s.start_time,'%H:%i')),
       TIMESTAMP(s.slot_date, s.start_time) - INTERVAL 1 HOUR,
       CONCAT('reminder:', r.student_id, ':', s.id)
FROM reservations r
JOIN availability_slots s ON s.id = r.slot_id
JOIN users t ON t.id = s.tutor_id
JOIN subjects sb ON sb.id = s.subject_id
JOIN rooms rm ON rm.id = s.room_id
WHERE r.status = 'active' AND TIMESTAMP(s.slot_date, s.start_time) > NOW();

INSERT INTO notifications (user_id, slot_id, type, title, message, visible_at, dedup_key)
SELECT DISTINCT s.tutor_id, s.id, 'reminder', 'Session in 1 hour',
       CONCAT(sb.name, ' tutoring in ', rm.name, ' at ', TIME_FORMAT(s.start_time,'%H:%i')),
       TIMESTAMP(s.slot_date, s.start_time) - INTERVAL 1 HOUR,
       CONCAT('reminder:', s.tutor_id, ':', s.id)
FROM availability_slots s
JOIN reservations r ON r.slot_id = s.id AND r.status = 'active'
JOIN subjects sb ON sb.id = s.subject_id
JOIN rooms rm ON rm.id = s.room_id
WHERE TIMESTAMP(s.slot_date, s.start_time) > NOW();
