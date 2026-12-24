<?php
declare(strict_types=1);

// Availability slots: search, tutor management and the scheduling rules.
//
// Two time ranges overlap when: existing_start < new_end AND existing_end > new_start.
// Sessions that only touch (10:00-11:00 and 11:00-12:00) are allowed.

const MIN_SLOT_MINUTES = 30;
const MAX_SLOT_MINUTES = 240;
const MAX_DAYS_AHEAD = 180;

const SLOT_SELECT = "
    SELECT s.id, s.tutor_id, s.subject_id, s.room_id, s.slot_date, s.start_time, s.end_time,
           s.notes, s.status,
           t.full_name AS tutor_name, t.bio AS tutor_bio,
           sb.name AS subject_name,
           rm.name AS room_name, rm.location AS room_location, rm.capacity,
           (SELECT COUNT(*) FROM reservations x WHERE x.slot_id = s.id AND x.status = 'active') AS booked
      FROM availability_slots s
      JOIN users t ON t.id = s.tutor_id
      JOIN subjects sb ON sb.id = s.subject_id
      JOIN rooms rm ON rm.id = s.room_id";

/** upcoming | in_progress | completed */
function time_state(string $date, string $start, string $end): string
{
    $now = time();
    if (strtotime("$date $end") <= $now) {
        return 'completed';
    }
    return strtotime("$date $start") <= $now ? 'in_progress' : 'upcoming';
}

function present_slot(array $row): array
{
    $capacity = (int) $row['capacity'];
    $booked = (int) $row['booked'];
    return [
        'id' => (int) $row['id'],
        'tutor_id' => (int) $row['tutor_id'],
        'tutor_name' => $row['tutor_name'],
        'tutor_bio' => $row['tutor_bio'],
        'subject_id' => (int) $row['subject_id'],
        'subject_name' => $row['subject_name'],
        'room_id' => (int) $row['room_id'],
        'room_name' => $row['room_name'],
        'room_location' => $row['room_location'],
        'capacity' => $capacity,
        'booked' => $booked,
        'remaining' => max(0, $capacity - $booked),
        'date' => $row['slot_date'],
        'start_time' => substr($row['start_time'], 0, 5),
        'end_time' => substr($row['end_time'], 0, 5),
        // full timestamps with offset, so the phone schedules reminders correctly
        'starts_at' => date('c', strtotime($row['slot_date'] . ' ' . $row['start_time'])),
        'ends_at' => date('c', strtotime($row['slot_date'] . ' ' . $row['end_time'])),
        'notes' => $row['notes'],
        'state' => $row['status'] === 'cancelled'
            ? 'cancelled'
            : time_state($row['slot_date'], $row['start_time'], $row['end_time']),
    ];
}

function valid_subject_ids(array $in): array
{
    $ids = $in['subject_ids'] ?? null;
    if (!is_array($ids) || !$ids || count($ids) > 20) {
        invalid('subject_ids', 'Choose at least one subject you can tutor.');
    }
    $ids = array_values(array_unique(array_map('intval', $ids)));
    $marks = implode(',', array_fill(0, count($ids), '?'));
    if ((int) q("SELECT COUNT(*) FROM subjects WHERE id IN ($marks)", $ids)->fetchColumn() !== count($ids)) {
        invalid('subject_ids', 'Unknown subject.');
    }
    return $ids;
}

/** Optional ?subject_id= / ?room_id= / ?tutor_id= / ?date= filters shared by several lists. */
function slot_filters(array &$where, array &$params): void
{
    foreach (['subject_id' => 's.subject_id', 'room_id' => 's.room_id', 'tutor_id' => 's.tutor_id'] as $name => $column) {
        if (($_GET[$name] ?? '') !== '') {
            $where[] = "$column = ?";
            $params[] = int_field($_GET, $name);
        }
    }
    if (($_GET['date'] ?? '') !== '') {
        $where[] = 's.slot_date = ?';
        $params[] = date_field($_GET, 'date');
    }
}

/**
 * Student search: only future, active slots with a free seat that do not clash
 * with a reservation the student already has.
 */
function slots_search(): never
{
    $user = require_user('student');
    $where = ["s.status = 'active'", 'TIMESTAMP(s.slot_date, s.start_time) > ?'];
    $params = [now_sql()];
    slot_filters($where, $params);
    if (($_GET['from'] ?? '') !== '') {
        $where[] = 's.start_time >= ?';
        $params[] = time_field($_GET, 'from');
    }
    if (($_GET['to'] ?? '') !== '') {
        $where[] = 's.end_time <= ?';
        $params[] = time_field($_GET, 'to');
    }
    $where[] = "NOT EXISTS (
        SELECT 1 FROM reservations mine JOIN availability_slots o ON o.id = mine.slot_id
         WHERE mine.student_id = ? AND mine.status = 'active' AND o.slot_date = s.slot_date
           AND o.start_time < s.end_time AND o.end_time > s.start_time)";
    $params[] = $user['id'];

    $rows = q(
        SLOT_SELECT . ' WHERE ' . implode(' AND ', $where)
        . ' HAVING booked < capacity ORDER BY s.slot_date, s.start_time LIMIT 200',
        $params
    )->fetchAll();
    respond(array_map('present_slot', $rows));
}

function find_slot(int $id): array
{
    $row = q(SLOT_SELECT . ' WHERE s.id = ?', [$id])->fetch();
    if (!$row) {
        throw new ApiError(404, 'NOT_FOUND', 'This session does not exist.');
    }
    return $row;
}

function slot_details(int $id): never
{
    $user = require_user('student', 'tutor', 'admin');
    $row = find_slot($id);
    if ($user['role'] === 'tutor' && (int) $row['tutor_id'] !== (int) $user['id']) {
        throw new ApiError(404, 'NOT_FOUND', 'This session does not exist.');
    }
    $slot = present_slot($row);
    if ($user['role'] === 'student') {
        $slot['my_reservation_id'] = (int) q(
            "SELECT id FROM reservations WHERE slot_id = ? AND student_id = ? AND status = 'active'",
            [$id, $user['id']]
        )->fetchColumn() ?: null;
    }
    respond($slot);
}

/** Validate the fields of a new or edited slot. */
function slot_input(): array
{
    $in = body();
    $data = [
        'subject_id' => int_field($in, 'subject_id'),
        'room_id' => int_field($in, 'room_id'),
        'date' => date_field($in, 'date'),
        'start' => time_field($in, 'start_time'),
        'end' => time_field($in, 'end_time'),
        'notes' => str_field($in, 'notes', 300, false),
    ];
    if ($data['end'] <= $data['start']) {
        invalid('end_time', 'End time must be after the start time.');
    }
    $start = strtotime($data['date'] . ' ' . $data['start']);
    $minutes = (strtotime($data['date'] . ' ' . $data['end']) - $start) / 60;
    if ($minutes < MIN_SLOT_MINUTES || $minutes > MAX_SLOT_MINUTES) {
        invalid('end_time', 'A session must last between 30 minutes and 4 hours.');
    }
    if ($start <= time()) {
        invalid('start_time', 'You cannot create a session in the past.');
    }
    if ($start > time() + MAX_DAYS_AHEAD * 86400) {
        invalid('date', 'Sessions can be created up to 180 days ahead.');
    }
    return $data;
}

/** Must be called inside a transaction, after locking the tutor row and the room row. */
function assert_slot_allowed(int $tutorId, array $data, int $ignoreSlotId = 0): void
{
    if (!q('SELECT 1 FROM tutor_subjects WHERE tutor_id = ? AND subject_id = ?', [$tutorId, $data['subject_id']])->fetch()) {
        invalid('subject_id', 'Add this subject to your profile first.');
    }
    $overlap = "SELECT 1 FROM availability_slots
                 WHERE %s = ? AND status = 'active' AND slot_date = ? AND id <> ?
                   AND start_time < ? AND end_time > ? LIMIT 1";
    $tail = [$data['date'], $ignoreSlotId, $data['end'], $data['start']];
    if (q(sprintf($overlap, 'tutor_id'), [$tutorId, ...$tail])->fetch()) {
        throw new ApiError(409, 'TUTOR_OVERLAP', 'You already have a session that overlaps this time.');
    }
    if (q(sprintf($overlap, 'room_id'), [$data['room_id'], ...$tail])->fetch()) {
        throw new ApiError(409, 'ROOM_BOOKED', 'This room is already booked for an overlapping time.');
    }
}

function lock_user(int $id): void
{
    q('SELECT id FROM users WHERE id = ? FOR UPDATE', [$id]);
}

function lock_room(int $id): void
{
    if (!q('SELECT id FROM rooms WHERE id = ? FOR UPDATE', [$id])->fetch()) {
        invalid('room_id', 'Unknown room.');
    }
}

function tutor_slots_list(): never
{
    $user = require_user('tutor');
    $rows = q(
        SLOT_SELECT . " WHERE s.tutor_id = ? AND s.status = 'active' AND TIMESTAMP(s.slot_date, s.end_time) > ?
          ORDER BY s.slot_date, s.start_time",
        [$user['id'], now_sql()]
    )->fetchAll();
    respond(array_map('present_slot', $rows));
}

function tutor_slot_create(): never
{
    $user = require_user('tutor');
    $data = slot_input();
    $tutorId = (int) $user['id'];
    $id = transaction(function () use ($tutorId, $data) {
        lock_user($tutorId);
        lock_room($data['room_id']);
        assert_slot_allowed($tutorId, $data);
        q(
            'INSERT INTO availability_slots (tutor_id, subject_id, room_id, slot_date, start_time, end_time, notes)
             VALUES (?,?,?,?,?,?,?)',
            [$tutorId, $data['subject_id'], $data['room_id'], $data['date'], $data['start'], $data['end'], $data['notes']]
        );
        return (int) db()->lastInsertId();
    });
    respond(present_slot(find_slot($id)), 201);
}

/** Lock a slot the tutor wants to change and check that changing it is safe. */
function lock_own_editable_slot(int $slotId, int $tutorId): void
{
    $slot = q('SELECT * FROM availability_slots WHERE id = ? FOR UPDATE', [$slotId])->fetch();
    if (!$slot || (int) $slot['tutor_id'] !== $tutorId || $slot['status'] !== 'active') {
        throw new ApiError(404, 'NOT_FOUND', 'This session does not exist.');
    }
    if (strtotime($slot['slot_date'] . ' ' . $slot['start_time']) <= time()) {
        throw new ApiError(409, 'SLOT_STARTED', 'A session that already started cannot be changed.');
    }
    if (q("SELECT 1 FROM reservations WHERE slot_id = ? AND status = 'active' LIMIT 1", [$slotId])->fetch()) {
        throw new ApiError(409, 'HAS_RESERVATIONS', 'Students have reserved this session, so it cannot be changed or deleted.');
    }
}

function tutor_slot_update(int $id): never
{
    $user = require_user('tutor');
    $data = slot_input();
    $tutorId = (int) $user['id'];
    transaction(function () use ($id, $tutorId, $data) {
        lock_user($tutorId);
        lock_room($data['room_id']);
        lock_own_editable_slot($id, $tutorId);
        assert_slot_allowed($tutorId, $data, $id);
        q(
            'UPDATE availability_slots
                SET subject_id = ?, room_id = ?, slot_date = ?, start_time = ?, end_time = ?, notes = ?
              WHERE id = ?',
            [$data['subject_id'], $data['room_id'], $data['date'], $data['start'], $data['end'], $data['notes'], $id]
        );
    });
    respond(present_slot(find_slot($id)));
}

/** Slots are marked cancelled (not erased) so earlier reservation history survives. */
function tutor_slot_delete(int $id): never
{
    $user = require_user('tutor');
    $tutorId = (int) $user['id'];
    transaction(function () use ($id, $tutorId) {
        lock_user($tutorId);
        lock_own_editable_slot($id, $tutorId);
        q("UPDATE availability_slots SET status = 'cancelled' WHERE id = ?", [$id]);
    });
    respond(['message' => 'Session deleted.']);
}

/** Sessions that have at least one student, with the list of students. */
function tutor_sessions(): never
{
    $user = require_user('tutor');
    $rows = q(
        SLOT_SELECT . " WHERE s.tutor_id = ? AND s.status = 'active'
          HAVING booked > 0 ORDER BY s.slot_date DESC, s.start_time DESC LIMIT 200",
        [$user['id']]
    )->fetchAll();
    $students = q(
        "SELECT r.slot_id, u.full_name, u.email
           FROM reservations r
           JOIN availability_slots s ON s.id = r.slot_id
           JOIN users u ON u.id = r.student_id
          WHERE s.tutor_id = ? AND r.status = 'active' ORDER BY u.full_name",
        [$user['id']]
    )->fetchAll();
    $bySlot = [];
    foreach ($students as $s) {
        $bySlot[$s['slot_id']][] = ['full_name' => $s['full_name'], 'email' => $s['email']];
    }
    respond(array_map(
        fn ($row) => present_slot($row) + ['students' => $bySlot[$row['id']] ?? []],
        $rows
    ));
}
