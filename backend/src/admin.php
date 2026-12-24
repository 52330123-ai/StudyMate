<?php
declare(strict_types=1);

// Administrator: directory, availability, reservations and analytics.
//
// A "completed session" is an active slot whose end time has passed and that had
// at least one reservation that was not cancelled.
//
// TOP HELPER metric: tutors are ranked by
//   1) number of completed sessions,
//   2) then total students helped in those sessions,
//   3) then total hours taught.
// Cancelled and future reservations never count.

function admin_tutors(): never
{
    require_user('admin');
    $tutors = q("SELECT id, full_name, email, bio FROM users WHERE role = 'tutor' ORDER BY full_name")->fetchAll();
    $subjects = [];
    foreach (q('SELECT ts.tutor_id, s.name FROM tutor_subjects ts JOIN subjects s ON s.id = ts.subject_id ORDER BY s.name') as $row) {
        $subjects[$row['tutor_id']][] = $row['name'];
    }
    $counts = q(
        "SELECT tutor_id, COUNT(*) AS n FROM availability_slots
          WHERE status = 'active' AND TIMESTAMP(slot_date, start_time) > ? GROUP BY tutor_id",
        [now_sql()]
    )->fetchAll(PDO::FETCH_KEY_PAIR);
    respond(array_map(fn ($t) => [
        'id' => (int) $t['id'],
        'full_name' => $t['full_name'],
        'email' => $t['email'],
        'bio' => $t['bio'],
        'subjects' => $subjects[$t['id']] ?? [],
        'upcoming_slots' => (int) ($counts[$t['id']] ?? 0),
    ], $tutors));
}

/** All tutor availability; filters: tutor_id, subject_id, room_id, date, scope=upcoming|all */
function admin_slots(): never
{
    require_user('admin');
    $where = ["s.status = 'active'"];
    $params = [];
    slot_filters($where, $params);
    if (($_GET['scope'] ?? 'upcoming') !== 'all' && ($_GET['date'] ?? '') === '') {
        $where[] = 'TIMESTAMP(s.slot_date, s.end_time) > ?';
        $params[] = now_sql();
    }
    $rows = q(
        SLOT_SELECT . ' WHERE ' . implode(' AND ', $where) . ' ORDER BY s.slot_date, s.start_time LIMIT 300',
        $params
    )->fetchAll();
    respond(array_map('present_slot', $rows));
}

/** status=active|history|all plus the same filters as above */
function admin_reservations(): never
{
    require_user('admin');
    $where = ['1 = 1'];
    $params = [];
    slot_filters($where, $params);
    $status = $_GET['status'] ?? 'all';
    if ($status === 'active') {
        $where[] = "r.status = 'active' AND TIMESTAMP(s.slot_date, s.end_time) > ?";
        $params[] = now_sql();
    } elseif ($status === 'history') {
        $where[] = "(r.status = 'cancelled' OR TIMESTAMP(s.slot_date, s.end_time) <= ?)";
        $params[] = now_sql();
    }
    $rows = q(
        RESERVATION_SELECT . ' WHERE ' . implode(' AND ', $where)
        . ' ORDER BY s.slot_date DESC, s.start_time DESC LIMIT 300',
        $params
    )->fetchAll();
    respond(array_map('present_reservation', $rows));
}

function top_helpers_data(int $limit = 10): array
{
    $rows = q(
        "SELECT u.id, u.full_name,
                COUNT(*) AS completed_sessions,
                SUM(x.students) AS students_helped,
                SUM(TIME_TO_SEC(TIMEDIFF(s.end_time, s.start_time))) / 3600 AS hours
           FROM availability_slots s
           JOIN (SELECT slot_id, COUNT(*) AS students FROM reservations
                  WHERE status = 'active' GROUP BY slot_id) x ON x.slot_id = s.id
           JOIN users u ON u.id = s.tutor_id
          WHERE s.status = 'active' AND TIMESTAMP(s.slot_date, s.end_time) <= ?
          GROUP BY u.id, u.full_name
          ORDER BY completed_sessions DESC, students_helped DESC, hours DESC, u.full_name
          LIMIT " . $limit,
        [now_sql()]
    )->fetchAll();
    return array_map(fn ($r) => [
        'tutor_id' => (int) $r['id'],
        'full_name' => $r['full_name'],
        'completed_sessions' => (int) $r['completed_sessions'],
        'students_helped' => (int) $r['students_helped'],
        'hours' => round((float) $r['hours'], 1),
    ], $rows);
}

function admin_top_helpers(): never
{
    require_user('admin');
    respond(top_helpers_data());
}

function admin_stats(): never
{
    require_user('admin');
    $count = fn (string $sql, array $p = []) => (int) q($sql, $p)->fetchColumn();
    $booked = "FROM availability_slots s WHERE s.status = 'active'
               AND EXISTS (SELECT 1 FROM reservations r WHERE r.slot_id = s.id AND r.status = 'active')";
    $perSubject = q(
        "SELECT sb.name, COUNT(r.id) AS n
           FROM subjects sb
           LEFT JOIN availability_slots s ON s.subject_id = sb.id
           LEFT JOIN reservations r ON r.slot_id = s.id AND r.status = 'active'
          GROUP BY sb.id, sb.name ORDER BY n DESC, sb.name"
    )->fetchAll();
    respond([
        'students' => $count("SELECT COUNT(*) FROM users WHERE role = 'student'"),
        'tutors' => $count("SELECT COUNT(*) FROM users WHERE role = 'tutor'"),
        'reservations_total' => $count('SELECT COUNT(*) FROM reservations'),
        'reservations_cancelled' => $count("SELECT COUNT(*) FROM reservations WHERE status = 'cancelled'"),
        'upcoming_sessions' => $count("SELECT COUNT(*) $booked AND TIMESTAMP(s.slot_date, s.start_time) > ?", [now_sql()]),
        'completed_sessions' => $count("SELECT COUNT(*) $booked AND TIMESTAMP(s.slot_date, s.end_time) <= ?", [now_sql()]),
        'reservations_per_subject' => array_map(
            fn ($r) => ['subject' => $r['name'], 'count' => (int) $r['n']],
            $perSubject
        ),
        'top_helpers' => top_helpers_data(5),
    ]);
}
