<?php
declare(strict_types=1);

// Student reservations, in-app notifications and reminder data.

function add_notification(int $userId, ?int $slotId, string $type, string $title, string $message, int $visibleAt, ?string $dedup = null): void
{
    // INSERT IGNORE: the unique dedup_key means a reminder is created only once.
    q(
        'INSERT IGNORE INTO notifications (user_id, slot_id, type, title, message, visible_at, dedup_key)
         VALUES (?,?,?,?,?,?,?)',
        [$userId, $slotId, $type, $title, $message, date('Y-m-d H:i:s', $visibleAt), $dedup]
    );
}

/**
 * Reserve one seat. Locks the student row (so one student cannot race himself
 * into two overlapping sessions) and then the slot row (so two students cannot
 * take the last seat).
 */
function reservation_create(): never
{
    $user = require_user('student');
    $slotId = int_field(body(), 'slot_id');
    $studentId = (int) $user['id'];

    $reservationId = transaction(function () use ($slotId, $studentId, $user) {
        lock_user($studentId);
        $locked = q('SELECT * FROM availability_slots WHERE id = ? FOR UPDATE', [$slotId])->fetch();
        if (!$locked) {
            throw new ApiError(404, 'NOT_FOUND', 'This session does not exist.');
        }
        if ($locked['status'] !== 'active') {
            throw new ApiError(409, 'SLOT_UNAVAILABLE', 'This session is no longer available.');
        }
        $start = strtotime($locked['slot_date'] . ' ' . $locked['start_time']);
        if ($start <= time()) {
            throw new ApiError(409, 'SLOT_EXPIRED', 'This session has already started.');
        }
        if (q("SELECT 1 FROM reservations WHERE student_id = ? AND slot_id = ? AND status = 'active'", [$studentId, $slotId])->fetch()) {
            throw new ApiError(409, 'DUPLICATE', 'You have already reserved this session.');
        }
        $clash = q(
            "SELECT 1 FROM reservations r JOIN availability_slots o ON o.id = r.slot_id
              WHERE r.student_id = ? AND r.status = 'active' AND o.slot_date = ?
                AND o.start_time < ? AND o.end_time > ? LIMIT 1",
            [$studentId, $locked['slot_date'], $locked['end_time'], $locked['start_time']]
        )->fetch();
        if ($clash) {
            throw new ApiError(409, 'STUDENT_OVERLAP', 'You already have a reservation that overlaps this time.');
        }
        $slot = find_slot($slotId);
        if ((int) $slot['booked'] >= (int) $slot['capacity']) {
            throw new ApiError(409, 'SLOT_FULL', 'This session is full.');
        }

        q('INSERT INTO reservations (slot_id, student_id) VALUES (?,?)', [$slotId, $studentId]);
        $id = (int) db()->lastInsertId();

        $when = date('D j M, H:i', $start);
        $what = $slot['subject_name'];
        $tutorId = (int) $slot['tutor_id'];
        add_notification($studentId, $slotId, 'booking', 'Reservation confirmed',
            "$what with {$slot['tutor_name']}, $when, {$slot['room_name']}", time());
        add_notification($tutorId, $slotId, 'booking', 'New reservation',
            "{$user['full_name']} reserved your $what session on $when", time());
        add_notification($studentId, $slotId, 'reminder', 'Session in 1 hour',
            "$what with {$slot['tutor_name']} in {$slot['room_name']} at " . date('H:i', $start),
            $start - 3600, "reminder:$studentId:$slotId");
        add_notification($tutorId, $slotId, 'reminder', 'Session in 1 hour',
            "$what tutoring in {$slot['room_name']} at " . date('H:i', $start),
            $start - 3600, "reminder:$tutorId:$slotId");
        return $id;
    });
    respond(['reservation_id' => $reservationId, 'slot' => present_slot(find_slot($slotId))], 201);
}

function reservation_cancel(int $id): never
{
    $user = require_user('student');
    $studentId = (int) $user['id'];
    transaction(function () use ($id, $studentId, $user) {
        lock_user($studentId);
        $res = q('SELECT * FROM reservations WHERE id = ? AND student_id = ?', [$id, $studentId])->fetch();
        if (!$res) {
            throw new ApiError(404, 'NOT_FOUND', 'Reservation not found.');
        }
        $slotId = (int) $res['slot_id'];
        q('SELECT id FROM availability_slots WHERE id = ? FOR UPDATE', [$slotId]);
        $slot = find_slot($slotId);
        $start = strtotime($slot['slot_date'] . ' ' . $slot['start_time']);
        if ($res['status'] !== 'active' || $start <= time()) {
            throw new ApiError(409, 'CANNOT_CANCEL', 'This reservation can no longer be cancelled.');
        }
        q("UPDATE reservations SET status = 'cancelled', cancelled_at = ? WHERE id = ?", [now_sql(), $id]);
        q('DELETE FROM notifications WHERE dedup_key = ?', ["reminder:$studentId:$slotId"]);
        $tutorId = (int) $slot['tutor_id'];
        // The tutor keeps the reminder only while another student is still booked.
        if (!q("SELECT 1 FROM reservations WHERE slot_id = ? AND status = 'active' LIMIT 1", [$slotId])->fetch()) {
            q('DELETE FROM notifications WHERE dedup_key = ?', ["reminder:$tutorId:$slotId"]);
        }
        add_notification($tutorId, $slotId, 'cancellation', 'Reservation cancelled',
            "{$user['full_name']} cancelled the {$slot['subject_name']} session on " . date('D j M, H:i', $start), time());
    });
    respond(['message' => 'Reservation cancelled.']);
}

const RESERVATION_SELECT = "
    SELECT r.id AS reservation_id, r.status AS reservation_status, r.created_at AS reserved_at,
           s.id, s.tutor_id, s.subject_id, s.room_id, s.slot_date, s.start_time, s.end_time, s.notes, s.status,
           t.full_name AS tutor_name, t.bio AS tutor_bio, sb.name AS subject_name,
           rm.name AS room_name, rm.location AS room_location, rm.capacity,
           st.full_name AS student_name, st.email AS student_email,
           (SELECT COUNT(*) FROM reservations x WHERE x.slot_id = s.id AND x.status = 'active') AS booked
      FROM reservations r
      JOIN availability_slots s ON s.id = r.slot_id
      JOIN users t ON t.id = s.tutor_id
      JOIN users st ON st.id = r.student_id
      JOIN subjects sb ON sb.id = s.subject_id
      JOIN rooms rm ON rm.id = s.room_id";

function present_reservation(array $row): array
{
    $status = $row['reservation_status'] === 'cancelled'
        ? 'cancelled'
        : time_state($row['slot_date'], $row['start_time'], $row['end_time']);
    return [
        'reservation_id' => (int) $row['reservation_id'],
        'status' => $status,
        'student_name' => $row['student_name'],
        'student_email' => $row['student_email'],
        'slot' => present_slot($row),
    ];
}

/** ?scope=upcoming (default) or history */
function reservations_mine(): never
{
    $user = require_user('student');
    $history = ($_GET['scope'] ?? 'upcoming') === 'history';
    $condition = $history
        ? "(r.status = 'cancelled' OR TIMESTAMP(s.slot_date, s.end_time) <= ?)"
        : "r.status = 'active' AND TIMESTAMP(s.slot_date, s.end_time) > ?";
    $order = $history ? 'DESC' : 'ASC';
    $rows = q(
        RESERVATION_SELECT . " WHERE r.student_id = ? AND $condition
          ORDER BY s.slot_date $order, s.start_time $order LIMIT 200",
        [$user['id'], now_sql()]
    )->fetchAll();
    respond(array_map('present_reservation', $rows));
}

/** Upcoming booked sessions of the signed-in user; the phone schedules local reminders from this. */
function reminders(): never
{
    $user = require_user('student', 'tutor');
    $condition = $user['role'] === 'student'
        ? "EXISTS (SELECT 1 FROM reservations r WHERE r.slot_id = s.id AND r.student_id = ? AND r.status = 'active')"
        : "s.tutor_id = ? AND EXISTS (SELECT 1 FROM reservations r WHERE r.slot_id = s.id AND r.status = 'active')";
    $rows = q(
        SLOT_SELECT . " WHERE s.status = 'active' AND TIMESTAMP(s.slot_date, s.start_time) > ? AND $condition
          ORDER BY s.slot_date, s.start_time LIMIT 50",
        [now_sql(), $user['id']]
    )->fetchAll();
    respond(array_map(function ($row) use ($user) {
        $slot = present_slot($row);
        $with = $user['role'] === 'student' ? "with {$slot['tutor_name']}" : "tutoring ({$slot['booked']} booked)";
        return [
            'slot_id' => $slot['id'],
            'starts_at' => $slot['starts_at'],
            'title' => 'Session in 1 hour',
            'message' => "{$slot['subject_name']} $with in {$slot['room_name']} at {$slot['start_time']}",
        ];
    }, $rows));
}

function notifications_list(): never
{
    $user = require_user();
    $rows = q(
        'SELECT id, type, title, message, visible_at, read_at FROM notifications
          WHERE user_id = ? AND visible_at <= ? ORDER BY visible_at DESC, id DESC LIMIT 100',
        [$user['id'], now_sql()]
    )->fetchAll();
    respond(array_map(fn ($n) => [
        'id' => (int) $n['id'],
        'type' => $n['type'],
        'title' => $n['title'],
        'message' => $n['message'],
        'time' => date('c', strtotime($n['visible_at'])),
        'read' => $n['read_at'] !== null,
    ], $rows));
}

function notifications_read(): never
{
    $user = require_user();
    q(
        'UPDATE notifications SET read_at = ? WHERE user_id = ? AND read_at IS NULL AND visible_at <= ?',
        [now_sql(), $user['id'], now_sql()]
    );
    respond(['message' => 'Marked as read.']);
}
