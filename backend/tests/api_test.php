<?php
// End-to-end API tests against a real MySQL database, over real HTTP.
//
//   php tests/api_test.php
//
// Needs TEST_DB_HOST / TEST_DB_PORT / TEST_DB_USER / TEST_DB_PASS (defaults:
// 127.0.0.1, 3306, root, empty). It DROPS AND RECREATES the database
// "studymate_test" - nothing else is touched.
//
// The test sets CAPTCHA answers directly in its own database (it has no way to
// read the image), and reads e-mail codes from the mail log.
declare(strict_types=1);

if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit;
}

$root = dirname(__DIR__);
$dbName = 'studymate_test';
$dbHost = getenv('TEST_DB_HOST') ?: '127.0.0.1';
$dbPort = getenv('TEST_DB_PORT') ?: '3306';
$dbUser = getenv('TEST_DB_USER') ?: 'root';
$dbPass = getenv('TEST_DB_PASS') ?: '';
$secret = 'test-secret-only-for-automated-tests';
$mailLog = sys_get_temp_dir() . '/studymate_test_mail.log';
$timezone = 'Asia/Beirut';
date_default_timezone_set($timezone);

// ---------- database ----------
$pdo = new PDO("mysql:host=$dbHost;port=$dbPort;charset=utf8mb4", $dbUser, $dbPass, [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
$pdo->exec("DROP DATABASE IF EXISTS $dbName");
$pdo->exec("CREATE DATABASE $dbName CHARACTER SET utf8mb4");
$pdo->exec("USE $dbName");

function run_sql_file(PDO $pdo, string $file): void
{
    $sql = preg_replace('/^\s*--.*$/m', '', file_get_contents($file));
    foreach (preg_split('/;\s*[\r\n]+/', $sql) as $statement) {
        if (trim($statement) !== '') {
            $pdo->exec($statement);
        }
    }
}
run_sql_file($pdo, "$root/../database/schema.sql");
run_sql_file($pdo, "$root/../database/seed.sql");
$pdo->exec("SET time_zone = '" . date('P') . "'");

// ---------- servers (several processes, so requests really run in parallel) ----------
@unlink($mailLog);
$env = array_merge(getenv(), [
    'APP_ENV' => 'testing', 'APP_SECRET' => $secret, 'APP_TIMEZONE' => $timezone,
    'DB_HOST' => $dbHost, 'DB_PORT' => $dbPort, 'DB_NAME' => $dbName, 'DB_USER' => $dbUser,
    'DB_PASS' => $dbPass, 'MAIL_DRIVER' => 'log', 'MAIL_LOG_FILE' => $mailLog,
]);
$ports = [8611, 8612, 8613, 8614, 8615, 8616];
$servers = [];
$null = PHP_OS_FAMILY === 'Windows' ? 'NUL' : '/dev/null';
foreach ($ports as $port) {
    $servers[] = proc_open(
        [PHP_BINARY, '-S', "127.0.0.1:$port", '-t', "$root/public", "$root/public/index.php"],
        [0 => ['pipe', 'r'], 1 => ['file', $null, 'w'], 2 => ['file', sys_get_temp_dir() . "/studymate_server_$port.log", 'w']],
        $pipes,
        $root,
        $env,
        ['bypass_shell' => true]
    );
}
register_shutdown_function(function () use ($servers) {
    foreach ($servers as $server) {
        proc_terminate($server);
    }
});
foreach ($ports as $port) {
    for ($i = 0; $i < 50; $i++) {
        if ($s = @fsockopen('127.0.0.1', $port)) {
            fclose($s);
            break;
        }
        usleep(100000);
    }
}

// ---------- helpers ----------
function handle(int $port, string $method, string $path, ?array $body, ?string $token): CurlHandle
{
    $headers = ['Content-Type: application/json'];
    if ($token) {
        $headers[] = "Authorization: Bearer $token";
    }
    $ch = curl_init("http://127.0.0.1:$port$path");
    curl_setopt_array($ch, [
        CURLOPT_CUSTOMREQUEST => $method, CURLOPT_HTTPHEADER => $headers,
        CURLOPT_RETURNTRANSFER => true, CURLOPT_TIMEOUT => 30,
    ]);
    if ($body !== null) {
        curl_setopt($ch, CURLOPT_POSTFIELDS, json_encode($body));
    }
    return $ch;
}

function api(string $method, string $path, ?array $body = null, ?string $token = null): array
{
    global $ports;
    $ch = handle($ports[0], $method, $path, $body, $token);
    $raw = curl_exec($ch);
    return [curl_getinfo($ch, CURLINFO_HTTP_CODE), json_decode((string) $raw, true) ?? ['raw' => $raw]];
}

/** Fire requests at the same moment. Each item: [method, path, body, token] */
function parallel(array $requests): array
{
    global $ports;
    $multi = curl_multi_init();
    $handles = [];
    foreach ($requests as $i => $r) {
        $handles[$i] = handle($ports[$i % count($ports)], ...$r);
        curl_multi_add_handle($multi, $handles[$i]);
    }
    do {
        curl_multi_exec($multi, $running);
        curl_multi_select($multi, 0.05);
    } while ($running);
    return array_map(fn ($h) => [curl_getinfo($h, CURLINFO_HTTP_CODE), json_decode(curl_multi_getcontent($h), true)], $handles);
}

$passed = 0;
$failed = 0;
function check(string $name, bool $ok, mixed $detail = null): void
{
    global $passed, $failed;
    $ok ? $passed++ : $failed++;
    echo ($ok ? '  PASS  ' : '  FAIL  ') . $name . ($ok ? '' : '  -> ' . json_encode($detail)) . "\n";
}
function expect(string $name, array $response, int $status, ?string $code = null): array
{
    [$actual, $json] = $response;
    check($name, $actual === $status && ($code === null || ($json['error']['code'] ?? '') === $code), $response);
    return $json['data'] ?? [];
}
function section(string $title): void
{
    echo "\n== $title ==\n";
}

function captcha(string $answer = 'ACE34'): array
{
    global $pdo, $secret;
    [, $json] = api('GET', '/captcha');
    $id = $json['data']['captcha_id'];
    $pdo->prepare('UPDATE captcha_challenges SET answer_hash = ? WHERE id = ?')
        ->execute([hash_hmac('sha256', $answer, $secret), $id]);
    return ['captcha_id' => $id, 'captcha_answer' => $answer];
}
function last_code(): string
{
    global $mailLog;
    $lines = file($mailLog, FILE_IGNORE_NEW_LINES);
    preg_match('/code is: (\d{6})/', json_decode(end($lines), true)['text'], $m);
    return $m[1];
}
function login(string $email, string $password): string
{
    [$status, $json] = api('POST', '/auth/login', ['email' => $email, 'password' => $password] + captcha());
    if ($status !== 200) {
        throw new RuntimeException("login failed for $email: " . json_encode($json));
    }
    return $json['data']['token'];
}
function day(int $offset): string
{
    return date('Y-m-d', strtotime(sprintf('%+d day', $offset)));
}
function slot(int $subject, int $room, int $offset, string $start, string $end): array
{
    return ['subject_id' => $subject, 'room_id' => $room, 'date' => day($offset), 'start_time' => $start, 'end_time' => $end];
}

// ---------- tests ----------
section('Health and CAPTCHA');
expect('health check', api('GET', '/health'), 200);
[, $json] = api('GET', '/captcha');
$png = base64_decode($json['data']['image']);
check('captcha is a PNG image', str_starts_with($png, "\x89PNG"));
check('captcha response never contains the answer', array_keys($json['data']) === ['captcha_id', 'image', 'expires_in'], $json['data']);
$creds = ['email' => 'sara@studymate.test', 'password' => 'Student@1234'];
expect('login without captcha rejected', api('POST', '/auth/login', $creds), 422, 'CAPTCHA_EXPIRED');
$c = captcha();
expect('wrong captcha rejected', api('POST', '/auth/login', $creds + ['captcha_answer' => 'XXXXX'] + $c), 422, 'CAPTCHA_WRONG');
expect('captcha cannot be retried after a wrong answer', api('POST', '/auth/login', $creds + $c), 422, 'CAPTCHA_EXPIRED');
$c = captcha();
expect('correct captcha accepted', api('POST', '/auth/login', $creds + $c), 200);
expect('captcha replay rejected', api('POST', '/auth/login', $creds + $c), 422, 'CAPTCHA_EXPIRED');
$c = captcha();
$pdo->prepare('UPDATE captcha_challenges SET expires_at = ? WHERE id = ?')->execute([date('Y-m-d H:i:s', time() - 5), $c['captcha_id']]);
expect('expired captcha rejected', api('POST', '/auth/login', $creds + $c), 422, 'CAPTCHA_EXPIRED');

section('Registration and e-mail verification');
$new = ['full_name' => 'Test Student', 'email' => 'new.student@studymate.test', 'password' => 'Passw0rdOk', 'role' => 'student'];
expect('register without captcha rejected', api('POST', '/auth/register', $new), 422);
expect('public admin registration rejected', api('POST', '/auth/register', ['role' => 'admin'] + $new + captcha()), 422, 'VALIDATION_ERROR');
expect('invalid e-mail rejected', api('POST', '/auth/register', ['email' => 'nope'] + $new + captcha()), 422, 'VALIDATION_ERROR');
expect('weak password rejected', api('POST', '/auth/register', ['password' => 'short'] + $new + captcha()), 422, 'VALIDATION_ERROR');
expect('tutor without subjects rejected', api('POST', '/auth/register', ['role' => 'tutor'] + $new + captcha()), 422, 'VALIDATION_ERROR');
$reg = expect('registration creates a pending request', api('POST', '/auth/register', $new + captcha()), 201);
$count = fn () => (int) $pdo->query("SELECT COUNT(*) FROM users WHERE email = 'new.student@studymate.test'")->fetchColumn();
check('no account exists before verification', $count() === 0);
expect('cannot log in before verification', api('POST', '/auth/login', ['email' => $new['email'], 'password' => $new['password']] + captcha()), 401, 'BAD_CREDENTIALS');
$code = last_code();
$wrong = $code === '000000' ? '000001' : '000000';
expect('wrong code rejected', api('POST', '/auth/verify', ['verification_token' => $reg['verification_token'], 'code' => $wrong]), 422);
expect('immediate resend blocked', api('POST', '/auth/resend', ['verification_token' => $reg['verification_token']]), 429, 'TOO_SOON');
expect('correct code creates the account', api('POST', '/auth/verify', ['verification_token' => $reg['verification_token'], 'code' => $code]), 201);
check('account exists after verification', $count() === 1);
$hash = $pdo->query("SELECT password_hash FROM users WHERE email = 'new.student@studymate.test'")->fetchColumn();
check('password stored as a hash', $hash !== $new['password'] && password_verify($new['password'], $hash));
expect('duplicate e-mail rejected', api('POST', '/auth/register', $new + captcha()), 409, 'EMAIL_TAKEN');
$reg2 = expect('second pending registration', api('POST', '/auth/register', ['email' => 'guess@studymate.test'] + $new + captcha()), 201);
$code = last_code();
$wrong = $code === '000000' ? '000001' : '000000';
for ($i = 0; $i < 5; $i++) {
    api('POST', '/auth/verify', ['verification_token' => $reg2['verification_token'], 'code' => $wrong]);
}
expect('code locked after 5 wrong attempts', api('POST', '/auth/verify', ['verification_token' => $reg2['verification_token'], 'code' => $code]), 429, 'TOO_MANY_ATTEMPTS');
$reg3 = expect('third pending registration', api('POST', '/auth/register', ['email' => 'late@studymate.test'] + $new + captcha()), 201);
$pdo->exec("UPDATE email_verifications SET expires_at = '2000-01-01' WHERE email = 'late@studymate.test'");
expect('expired code rejected', api('POST', '/auth/verify', ['verification_token' => $reg3['verification_token'], 'code' => last_code()]), 410, 'CODE_EXPIRED');
$regT = expect('tutor registration', api('POST', '/auth/register', ['email' => 'new.tutor@studymate.test', 'role' => 'tutor', 'subject_ids' => [1, 2]] + $new + captcha()), 201);
expect('tutor verification', api('POST', '/auth/verify', ['verification_token' => $regT['verification_token'], 'code' => last_code()]), 201);

section('Login, sessions and roles');
expect('wrong password rejected', api('POST', '/auth/login', ['email' => 'sara@studymate.test', 'password' => 'Wrong1234'] + captcha()), 401, 'BAD_CREDENTIALS');
$sara = login('sara@studymate.test', 'Student@1234');
$maya = login('maya@studymate.test', 'Tutor@1234');
$karim = login('karim@studymate.test', 'Tutor@1234');
$lina = login('lina@studymate.test', 'Tutor@1234');
$admin = login('admin@studymate.test', 'Admin@1234');
expect('session works on repeat requests', api('GET', '/auth/me', null, $sara), 200);
$life = $pdo->query('SELECT MIN(TIMESTAMPDIFF(SECOND, created_at, expires_at)), MAX(TIMESTAMPDIFF(SECOND, created_at, expires_at)) FROM auth_sessions')->fetch(PDO::FETCH_NUM);
check('sessions last exactly 24 hours', $life[0] == 86400 && $life[1] == 86400, $life);
check('only a hash of the token is stored', !$pdo->query("SELECT 1 FROM auth_sessions WHERE token_hash = '$sara'")->fetch());
$temp = login('omar@studymate.test', 'Student@1234');
$pdo->prepare('UPDATE auth_sessions SET expires_at = ? WHERE token_hash = ?')->execute([date('Y-m-d H:i:s', time() - 1), hash('sha256', $temp)]);
expect('expired session rejected', api('GET', '/auth/me', null, $temp), 401, 'SESSION_EXPIRED');
$temp = login('omar@studymate.test', 'Student@1234');
expect('logout', api('POST', '/auth/logout', null, $temp), 200);
expect('token unusable after logout', api('GET', '/auth/me', null, $temp), 401);
expect('no token rejected', api('GET', '/slots'), 401, 'UNAUTHENTICATED');
expect('student cannot use admin stats', api('GET', '/admin/stats', null, $sara), 403, 'FORBIDDEN');
expect('student cannot create slots', api('POST', '/tutor/slots', slot(2, 3, 20, '10:00', '11:00'), $sara), 403);
expect('tutor cannot reserve', api('POST', '/reservations', ['slot_id' => 10], $maya), 403);
expect('admin cannot reserve', api('POST', '/reservations', ['slot_id' => 10], $admin), 403);
expect('SQL injection in a filter is rejected', api('GET', '/slots?subject_id=' . urlencode('1 OR 1=1'), null, $sara), 422);
expect('SQL injection in e-mail is rejected', api('POST', '/auth/login', ['email' => "' OR 1=1 --", 'password' => 'x'] + captcha()), 422);
expect('unknown endpoint', api('GET', '/nope'), 404);
expect('wrong method', api('PATCH', '/subjects'), 405);

section('Tutor availability rules');
$created = expect('create slot', api('POST', '/tutor/slots', slot(2, 3, 20, '10:00', '11:00'), $maya), 201);
$mine = $created['id'];
expect('tutor overlap rejected', api('POST', '/tutor/slots', slot(3, 1, 20, '10:30', '11:30'), $maya), 409, 'TUTOR_OVERLAP');
expect('room conflict rejected', api('POST', '/tutor/slots', slot(1, 3, 20, '10:59', '12:00'), $karim), 409, 'ROOM_BOOKED');
expect('containing interval rejected', api('POST', '/tutor/slots', slot(1, 3, 20, '09:00', '12:00'), $karim), 409, 'ROOM_BOOKED');
expect('adjacent session, same room, allowed', api('POST', '/tutor/slots', slot(1, 3, 20, '11:00', '12:00'), $karim), 201);
expect('adjacent session, same tutor, allowed', api('POST', '/tutor/slots', slot(2, 1, 20, '09:00', '10:00'), $maya), 201);
expect('end before start rejected', api('POST', '/tutor/slots', slot(2, 1, 21, '11:00', '10:00'), $maya), 422);
expect('zero length rejected', api('POST', '/tutor/slots', slot(2, 1, 21, '11:00', '11:00'), $maya), 422);
expect('past slot rejected', api('POST', '/tutor/slots', slot(2, 1, -1, '10:00', '11:00'), $maya), 422);
expect('unsupported subject rejected', api('POST', '/tutor/slots', slot(4, 1, 21, '10:00', '11:00'), $maya), 422);
expect('invalid time text rejected', api('POST', '/tutor/slots', slot(2, 1, 21, '25:00', '26:00'), $maya), 422);
expect('edit own empty slot', api('PUT', "/tutor/slots/$mine", slot(3, 3, 20, '10:00', '11:00'), $maya), 200);
expect('edit cannot create an overlap', api('PUT', "/tutor/slots/$mine", slot(3, 3, 20, '09:30', '10:30'), $maya), 409, 'TUTOR_OVERLAP');
expect('another tutor cannot edit it', api('PUT', "/tutor/slots/$mine", slot(1, 3, 20, '10:00', '11:00'), $karim), 404);
expect('another tutor cannot delete it', api('DELETE', "/tutor/slots/$mine", null, $karim), 404);
expect('delete own empty slot', api('DELETE', "/tutor/slots/$mine", null, $maya), 200);
expect('deleted slot frees the room', api('POST', '/tutor/slots', slot(1, 3, 20, '10:00', '11:00'), $karim), 201);
expect('slot with reservations cannot be edited', api('PUT', '/tutor/slots/10', slot(2, 3, 1, '10:00', '11:00'), $maya), 409, 'HAS_RESERVATIONS');
expect('slot with reservations cannot be deleted', api('DELETE', '/tutor/slots/10', null, $maya), 409, 'HAS_RESERVATIONS');
expect('subject with upcoming slots cannot be removed', api('PUT', '/tutor/profile', ['full_name' => 'Maya Haddad', 'subject_ids' => [2]], $maya), 409, 'SUBJECT_IN_USE');
$profile = expect('profile update', api('PUT', '/tutor/profile', ['full_name' => 'Maya Haddad', 'bio' => 'Hi', 'subject_ids' => [2, 3, 4]], $maya), 200);
check('profile lists three subjects', count($profile['subjects']) === 3, $profile);
$sessions = expect('booked sessions', api('GET', '/tutor/sessions', null, $maya), 200);
$ten = array_values(array_filter($sessions, fn ($s) => $s['id'] === 10))[0] ?? null;
check('booked session lists its students', $ten && count($ten['students']) === 2, $ten);

section('Student search and reservations');
$found = expect('search by subject', api('GET', '/slots?subject_id=2', null, $sara), 200);
check('subject filter is exact', $found && !array_filter($found, fn ($s) => $s['subject_id'] !== 2), $found);
$found = expect('search by date', api('GET', '/slots?date=' . day(2), null, $sara), 200);
check('date filter is exact', $found && !array_filter($found, fn ($s) => $s['date'] !== day(2)), $found);
$found = expect('search by time window', api('GET', '/slots?from=12:00&to=15:00', null, $sara), 200);
check('time window filter', $found && !array_filter($found, fn ($s) => $s['start_time'] < '12:00' || $s['end_time'] > '15:00'), $found);
$all = expect('search all', api('GET', '/slots', null, $sara), 200);
$ids = array_column($all, 'id');
check('past slots are never offered', !array_intersect($ids, range(1, 9)), $ids);
check('already reserved slot not offered', !in_array(10, $ids), $ids);
check('clashing slot not offered', !in_array(12, $ids), $ids);
check('full slot not offered', !in_array(13, $ids), $ids);
$detail = expect('slot details', api('GET', '/slots/11', null, $sara), 200);
check('details show room, capacity, remaining', $detail['room_name'] === 'Study Room A101' && $detail['capacity'] === 4 && $detail['remaining'] === 4, $detail);
expect('duplicate reservation rejected', api('POST', '/reservations', ['slot_id' => 10], $sara), 409, 'DUPLICATE');
expect('overlapping reservation rejected', api('POST', '/reservations', ['slot_id' => 12], $sara), 409, 'STUDENT_OVERLAP');
expect('full session rejected', api('POST', '/reservations', ['slot_id' => 13], $sara), 409, 'SLOT_FULL');
expect('past session rejected', api('POST', '/reservations', ['slot_id' => 1], $sara), 409, 'SLOT_EXPIRED');
expect('deleted session rejected', api('POST', '/reservations', ['slot_id' => $mine], $sara), 409, 'SLOT_UNAVAILABLE');
expect('unknown session rejected', api('POST', '/reservations', ['slot_id' => 99999], $sara), 404);
$res = expect('back-to-back reservation allowed', api('POST', '/reservations', ['slot_id' => 11], $sara), 201);
check('remaining seats decrease', $res['slot']['remaining'] === 3, $res);
$omar = login('omar@studymate.test', 'Student@1234');
expect("cannot cancel another student's reservation", api('DELETE', "/reservations/{$res['reservation_id']}", null, $omar), 404);

section('Notifications, reminders and cancellation');
$rem = expect('student reminder data', api('GET', '/reminders', null, $sara), 200);
check('reminders include the new booking', in_array(11, array_column($rem, 'slot_id')), $rem);
check('reminder times carry a time-zone offset', (bool) preg_match('/[+-]\d\d:\d\d$/', $rem[0]['starts_at']), $rem);
$dupes = $pdo->query("SELECT COUNT(*) FROM notifications WHERE type = 'reminder' GROUP BY user_id, slot_id HAVING COUNT(*) > 1")->fetch();
check('no duplicate reminders', !$dupes);
$gap = $pdo->query("SELECT TIMESTAMPDIFF(MINUTE, n.visible_at, TIMESTAMP(s.slot_date, s.start_time)) FROM notifications n JOIN availability_slots s ON s.id = n.slot_id WHERE n.type = 'reminder' AND n.slot_id = 11 LIMIT 1")->fetchColumn();
check('reminder is due exactly 1 hour before', (int) $gap === 60, $gap);
$notes = expect('notification list', api('GET', '/notifications', null, $sara), 200);
check('future reminders are not shown early', !array_filter($notes, fn ($n) => strtotime($n['time']) > time()), $notes);
expect('mark notifications read', api('POST', '/notifications/read', null, $sara), 200);
expect('cancel reservation', api('DELETE', "/reservations/{$res['reservation_id']}", null, $sara), 200);
check('cancel removes both reminders', !$pdo->query("SELECT 1 FROM notifications WHERE type = 'reminder' AND slot_id = 11")->fetch());
expect('cannot cancel twice', api('DELETE', "/reservations/{$res['reservation_id']}", null, $sara), 409, 'CANNOT_CANCEL');
expect('can reserve again after cancelling', api('POST', '/reservations', ['slot_id' => 11], $sara), 201);
$history = expect('history', api('GET', '/reservations?scope=history', null, $sara), 200);
check('history has completed and cancelled entries', !array_diff(['completed', 'cancelled'], array_column($history, 'status')), $history);
$upcoming = expect('upcoming', api('GET', '/reservations', null, $sara), 200);
check('upcoming has only active future entries', $upcoming && !array_diff(array_column($upcoming, 'status'), ['upcoming', 'in_progress']), $upcoming);

section('Concurrency');
// Room 2 has 2 seats; six students try to take them at the same instant.
$seatSlot = expect('slot with 2 seats', api('POST', '/tutor/slots', slot(2, 2, 30, '10:00', '11:00'), $maya), 201)['id'];
$students = [];
foreach (['sara', 'omar', 'nour', 'jad', 'rami', 'hana'] as $name) {
    $students[] = login("$name@studymate.test", 'Student@1234');
}
for ($round = 1; $round <= 5; $round++) {
    $pdo->exec("DELETE FROM reservations WHERE slot_id = $seatSlot");
    $out = parallel(array_map(fn ($t) => ['POST', '/reservations', ['slot_id' => $seatSlot], $t], $students));
    $codes = array_count_values(array_column($out, 0));
    $booked = (int) $pdo->query("SELECT COUNT(*) FROM reservations WHERE slot_id = $seatSlot AND status = 'active'")->fetchColumn();
    check("round $round: 6 racing requests, exactly 2 seats sold", $booked === 2 && ($codes[201] ?? 0) === 2 && ($codes[409] ?? 0) === 4, $codes);
}
$a = expect('overlap pair A', api('POST', '/tutor/slots', slot(2, 3, 31, '10:00', '11:00'), $maya), 201)['id'];
$b = expect('overlap pair B', api('POST', '/tutor/slots', slot(1, 5, 31, '10:30', '11:30'), $karim), 201)['id'];
for ($round = 1; $round <= 5; $round++) {
    $pdo->exec("DELETE FROM reservations WHERE slot_id IN ($a, $b)");
    $out = parallel([
        ['POST', '/reservations', ['slot_id' => $a], $students[0]], ['POST', '/reservations', ['slot_id' => $b], $students[0]],
        ['POST', '/reservations', ['slot_id' => $a], $students[0]], ['POST', '/reservations', ['slot_id' => $b], $students[0]],
    ]);
    $n = (int) $pdo->query("SELECT COUNT(*) FROM reservations WHERE slot_id IN ($a, $b) AND status = 'active'")->fetchColumn();
    check("round $round: one student racing overlaps/duplicates gets one seat", $n === 1, array_column($out, 0));
}
for ($round = 1; $round <= 5; $round++) {
    $out = parallel([
        ['POST', '/tutor/slots', slot(2, 4, 40 + $round, '10:00', '11:00'), $maya],
        ['POST', '/tutor/slots', slot(1, 4, 40 + $round, '10:00', '11:00'), $karim],
        ['POST', '/tutor/slots', slot(5, 4, 40 + $round, '10:30', '11:30'), $lina],
    ]);
    $codes = array_count_values(array_column($out, 0));
    check("round $round: three tutors racing for one room, one wins", ($codes[201] ?? 0) === 1 && ($codes[409] ?? 0) === 2, $codes);
}

section('Admin and analytics');
$stats = expect('statistics', api('GET', '/admin/stats', null, $admin), 200);
$db = fn (string $sql) => (int) $pdo->query($sql)->fetchColumn();
check('student count matches database', $stats['students'] === $db("SELECT COUNT(*) FROM users WHERE role='student'"), $stats);
check('tutor count matches database', $stats['tutors'] === $db("SELECT COUNT(*) FROM users WHERE role='tutor'"), $stats);
check('reservation count matches database', $stats['reservations_total'] === $db('SELECT COUNT(*) FROM reservations'), $stats);
check('completed sessions = 9 seeded past sessions', $stats['completed_sessions'] === 9, $stats);
check('per-subject totals add up to active reservations', array_sum(array_column($stats['reservations_per_subject'], 'count')) === $db("SELECT COUNT(*) FROM reservations WHERE status='active'"), $stats);
$top = expect('top helpers', api('GET', '/admin/top-helpers', null, $admin), 200);
check('top helper is Maya: 4 sessions, 9 students, 4.5 h', $top[0]['full_name'] === 'Maya Haddad' && $top[0]['completed_sessions'] === 4 && $top[0]['students_helped'] === 9 && $top[0]['hours'] == 4.5, $top);
check('ranking order', array_column($top, 'full_name') === ['Maya Haddad', 'Karim Nassar', 'Lina Farah'], $top);
$tutors = expect('tutor directory', api('GET', '/admin/tutors', null, $admin), 200);
check('directory lists all tutors with subjects', count($tutors) === 4 && $tutors[0]['subjects'], $tutors);
$list = expect('availability by room', api('GET', '/admin/slots?room_id=3', null, $admin), 200);
check('availability room filter', $list && !array_filter($list, fn ($s) => $s['room_id'] !== 3), $list);
$list = expect('active reservations by subject', api('GET', '/admin/reservations?status=active&subject_id=2', null, $admin), 200);
check('active filter', $list && !array_filter($list, fn ($r) => $r['slot']['subject_id'] !== 2 || !in_array($r['status'], ['upcoming', 'in_progress'])), $list);
$list = expect('reservation history', api('GET', '/admin/reservations?status=history', null, $admin), 200);
check('history filter', $list && !array_filter($list, fn ($r) => !in_array($r['status'], ['completed', 'cancelled'])), $list);

echo "\n$passed passed, $failed failed\n";
exit($failed ? 1 : 0);
