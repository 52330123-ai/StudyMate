<?php
declare(strict_types=1);

// Subjects, rooms and the tutor's own profile.

function subjects_list(): never
{
    // Public: tutors pick their subjects while registering.
    $rows = q('SELECT id, name FROM subjects ORDER BY name')->fetchAll();
    respond(array_map(fn ($r) => ['id' => (int) $r['id'], 'name' => $r['name']], $rows));
}

function rooms_list(): never
{
    require_user();
    $rows = q('SELECT id, name, location, capacity FROM rooms ORDER BY name')->fetchAll();
    respond(array_map(fn ($r) => [
        'id' => (int) $r['id'],
        'name' => $r['name'],
        'location' => $r['location'],
        'capacity' => (int) $r['capacity'],
    ], $rows));
}

function profile_payload(int $tutorId): array
{
    $user = q('SELECT id, full_name, email, role, bio FROM users WHERE id = ?', [$tutorId])->fetch();
    $subjects = q(
        'SELECT s.id, s.name FROM tutor_subjects ts JOIN subjects s ON s.id = ts.subject_id
          WHERE ts.tutor_id = ? ORDER BY s.name',
        [$tutorId]
    )->fetchAll();
    return public_user($user) + [
        'subjects' => array_map(fn ($r) => ['id' => (int) $r['id'], 'name' => $r['name']], $subjects),
    ];
}

function tutor_profile(): never
{
    $user = require_user('tutor');
    respond(profile_payload((int) $user['id']));
}

function tutor_profile_update(): never
{
    $user = require_user('tutor');
    $tutorId = (int) $user['id'];
    $in = body();
    $name = str_field($in, 'full_name', 100);
    $bio = str_field($in, 'bio', 500, false);
    $subjects = valid_subject_ids($in);

    transaction(function () use ($tutorId, $name, $bio, $subjects) {
        lock_user($tutorId);
        $inUse = q(
            "SELECT DISTINCT s.subject_id, sb.name FROM availability_slots s JOIN subjects sb ON sb.id = s.subject_id
              WHERE s.tutor_id = ? AND s.status = 'active' AND TIMESTAMP(s.slot_date, s.end_time) > ?",
            [$tutorId, now_sql()]
        )->fetchAll();
        foreach ($inUse as $row) {
            if (!in_array((int) $row['subject_id'], $subjects, true)) {
                throw new ApiError(409, 'SUBJECT_IN_USE', "You have upcoming {$row['name']} sessions. Delete them before removing the subject.");
            }
        }
        q('UPDATE users SET full_name = ?, bio = ? WHERE id = ?', [$name, $bio, $tutorId]);
        q('DELETE FROM tutor_subjects WHERE tutor_id = ?', [$tutorId]);
        foreach ($subjects as $subjectId) {
            q('INSERT INTO tutor_subjects (tutor_id, subject_id) VALUES (?,?)', [$tutorId, $subjectId]);
        }
    });
    respond(profile_payload($tutorId));
}
