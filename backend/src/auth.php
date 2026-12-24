<?php
declare(strict_types=1);

// Authentication middleware and account endpoints.

const SESSION_SECONDS = 86400;   // exactly 24 hours, never extended
const CODE_MINUTES = 15;
const MAX_CODE_ATTEMPTS = 5;
const RESEND_COOLDOWN = 60;
const MAX_CODE_SENDS = 5;

function bearer_token(): string
{
    $header = $_SERVER['HTTP_AUTHORIZATION'] ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? '';
    if ($header === '' && function_exists('getallheaders')) {
        $header = array_change_key_case(getallheaders())['authorization'] ?? '';
    }
    return preg_match('/^Bearer\s+([a-f0-9]{64})$/', $header, $m) ? $m[1] : '';
}

/** Return the signed-in user, or stop with 401/403. */
function require_user(string ...$roles): array
{
    $token = bearer_token();
    if ($token === '') {
        throw new ApiError(401, 'UNAUTHENTICATED', 'Please sign in.');
    }
    $user = q(
        'SELECT u.id, u.full_name, u.email, u.role, u.bio, s.id AS session_id, s.expires_at
           FROM auth_sessions s JOIN users u ON u.id = s.user_id
          WHERE s.token_hash = ? AND s.expires_at > ?',
        [hash('sha256', $token), now_sql()]
    )->fetch();
    if (!$user) {
        throw new ApiError(401, 'SESSION_EXPIRED', 'Your session has expired. Please sign in again.');
    }
    if ($roles && !in_array($user['role'], $roles, true)) {
        throw new ApiError(403, 'FORBIDDEN', 'You do not have permission to do this.');
    }
    return $user;
}

function public_user(array $user): array
{
    return [
        'id' => (int) $user['id'],
        'full_name' => $user['full_name'],
        'email' => $user['email'],
        'role' => $user['role'],
        'bio' => $user['bio'],
    ];
}

function valid_email(array $source): string
{
    $email = strtolower(str_field($source, 'email', 190));
    if (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
        invalid('email', 'Enter a valid e-mail address.');
    }
    return $email;
}

function new_code(): string
{
    return str_pad((string) random_int(0, 999999), 6, '0', STR_PAD_LEFT);
}

function send_code(string $email, string $name, string $code): bool
{
    return send_mail(
        $email,
        'Your StudyMate verification code',
        "Hello $name,\n\nYour StudyMate verification code is: $code\n\n"
        . 'It expires in ' . CODE_MINUTES . " minutes. If you did not request it, ignore this message.\n"
    );
}

/**
 * Step 1 of registration: validate, store a PENDING registration and e-mail a code.
 * No account exists until the code is confirmed.
 */
function auth_register(): never
{
    $in = body();
    captcha_verify($in);

    $name = str_field($in, 'full_name', 100);
    if (mb_strlen($name) < 3) {
        invalid('full_name', 'Enter your full name.');
    }
    $email = valid_email($in);
    $password = is_string($in['password'] ?? null) ? $in['password'] : '';
    if (strlen($password) < 8 || strlen($password) > 72
        || !preg_match('/[A-Za-z]/', $password) || !preg_match('/\d/', $password)) {
        invalid('password', 'Password must be 8-72 characters with at least one letter and one number.');
    }
    $role = $in['role'] ?? '';
    if (!in_array($role, ['student', 'tutor'], true)) {
        invalid('role', 'Choose student or peer tutor.');
    }
    $bio = '';
    $subjects = [];
    if ($role === 'tutor') {
        $bio = str_field($in, 'bio', 500, false);
        $subjects = valid_subject_ids($in);
    }
    if (q('SELECT 1 FROM users WHERE email = ?', [$email])->fetch()) {
        throw new ApiError(409, 'EMAIL_TAKEN', 'An account with this e-mail already exists.');
    }

    q('DELETE FROM email_verifications WHERE expires_at < ?', [now_sql(-86400)]);
    $last = q('SELECT MAX(last_sent_at) FROM email_verifications WHERE email = ?', [$email])->fetchColumn();
    if ($last && strtotime($last) > time() - RESEND_COOLDOWN) {
        throw new ApiError(429, 'TOO_SOON', 'A code was just sent to this address. Wait a minute and try again.');
    }

    $token = bin2hex(random_bytes(32));
    $code = new_code();
    q(
        'INSERT INTO email_verifications
           (token_hash, full_name, email, password_hash, role, bio, subject_ids, code_hash, last_sent_at, expires_at)
         VALUES (?,?,?,?,?,?,?,?,?,?)',
        [
            hash('sha256', $token), $name, $email, password_hash($password, PASSWORD_DEFAULT), $role, $bio,
            implode(',', $subjects), secret_hash($code), now_sql(), now_sql(CODE_MINUTES * 60),
        ]
    );
    $id = (int) db()->lastInsertId();
    if (!send_code($email, $name, $code)) {
        q('DELETE FROM email_verifications WHERE id = ?', [$id]);
        throw new ApiError(502, 'EMAIL_FAILED', 'We could not send the verification e-mail. Check the address or try later.');
    }
    respond(['verification_token' => $token, 'email' => $email, 'expires_in' => CODE_MINUTES * 60], 201);
}

function pending_registration(array $in): array
{
    $token = str_field($in, 'verification_token', 64);
    $row = q('SELECT * FROM email_verifications WHERE token_hash = ?', [hash('sha256', $token)])->fetch();
    if (!$row) {
        throw new ApiError(404, 'NOT_FOUND', 'This registration is no longer pending. Please register again.');
    }
    return $row;
}

/** Step 2 of registration: the correct code creates the account. */
function auth_verify(): never
{
    $in = body();
    $pending = pending_registration($in);
    $code = str_field($in, 'code', 6);

    if (strtotime($pending['expires_at']) < time()) {
        throw new ApiError(410, 'CODE_EXPIRED', 'The code has expired. Request a new one.');
    }
    // Count the attempt first (atomically), so the limit also holds for parallel guesses.
    $counted = q(
        'UPDATE email_verifications SET attempts = attempts + 1 WHERE id = ? AND attempts < ?',
        [$pending['id'], MAX_CODE_ATTEMPTS]
    )->rowCount();
    if ($counted === 0) {
        throw new ApiError(429, 'TOO_MANY_ATTEMPTS', 'Too many wrong codes. Request a new one.');
    }
    if (!hash_equals($pending['code_hash'], secret_hash($code))) {
        invalid('code', 'That code is not correct.');
    }

    transaction(function () use ($pending) {
        try {
            q(
                'INSERT INTO users (full_name, email, password_hash, role, bio) VALUES (?,?,?,?,?)',
                [$pending['full_name'], $pending['email'], $pending['password_hash'], $pending['role'], $pending['bio']]
            );
        } catch (PDOException $e) {
            if (($e->errorInfo[1] ?? 0) === 1062) {
                throw new ApiError(409, 'EMAIL_TAKEN', 'An account with this e-mail already exists.');
            }
            throw $e;
        }
        $userId = (int) db()->lastInsertId();
        foreach (array_filter(explode(',', $pending['subject_ids'])) as $subjectId) {
            q('INSERT INTO tutor_subjects (tutor_id, subject_id) VALUES (?,?)', [$userId, (int) $subjectId]);
        }
        q('DELETE FROM email_verifications WHERE email = ?', [$pending['email']]);
    });
    respond(['message' => 'E-mail verified. You can now sign in.'], 201);
}

function auth_resend(): never
{
    $pending = pending_registration(body());
    if (strtotime($pending['last_sent_at']) > time() - RESEND_COOLDOWN) {
        throw new ApiError(429, 'TOO_SOON', 'Please wait a minute before requesting another code.');
    }
    if ($pending['send_count'] >= MAX_CODE_SENDS) {
        throw new ApiError(429, 'TOO_MANY_CODES', 'Too many codes requested. Please register again later.');
    }
    $code = new_code();
    q(
        'UPDATE email_verifications
            SET code_hash = ?, attempts = 0, send_count = send_count + 1, last_sent_at = ?, expires_at = ?
          WHERE id = ?',
        [secret_hash($code), now_sql(), now_sql(CODE_MINUTES * 60), $pending['id']]
    );
    if (!send_code($pending['email'], $pending['full_name'], $code)) {
        throw new ApiError(502, 'EMAIL_FAILED', 'We could not send the verification e-mail. Try again later.');
    }
    respond(['message' => 'A new code was sent.']);
}

function auth_login(): never
{
    $in = body();
    captcha_verify($in);
    $email = valid_email($in);
    $password = is_string($in['password'] ?? null) ? $in['password'] : '';

    $user = q('SELECT * FROM users WHERE email = ?', [$email])->fetch();
    // Verify against a dummy hash for unknown e-mails so both cases take similar time.
    $hash = $user['password_hash'] ?? '$2y$10$ozviSJ4IYLV.G0HuSARR6upZJ4wzI/NTrcw9vqoonH3Wzgo8sLZzO';
    $ok = password_verify($password, $hash);
    if (!$user || !$ok) {
        throw new ApiError(401, 'BAD_CREDENTIALS', 'Wrong e-mail or password.');
    }

    $token = bin2hex(random_bytes(32));
    $expires = time() + SESSION_SECONDS;
    q('DELETE FROM auth_sessions WHERE expires_at <= ?', [now_sql()]);
    q(
        'INSERT INTO auth_sessions (user_id, token_hash, created_at, expires_at) VALUES (?,?,?,?)',
        [$user['id'], hash('sha256', $token), now_sql(), date('Y-m-d H:i:s', $expires)]
    );
    respond(['token' => $token, 'expires_at' => date('c', $expires), 'user' => public_user($user)]);
}

function auth_logout(): never
{
    $user = require_user();
    q('DELETE FROM auth_sessions WHERE id = ?', [$user['session_id']]);
    respond(['message' => 'Signed out.']);
}

function auth_me(): never
{
    $user = require_user();
    respond([
        'user' => public_user($user),
        'expires_at' => date('c', strtotime($user['expires_at'])),
    ]);
}
