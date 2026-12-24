<?php
// Create an administrator or reset the password of an existing one (command line only).
//   php scripts/create_admin.php "Full Name" admin@example.com
// The password is read from the ADMIN_PASSWORD environment variable or typed at the prompt.
declare(strict_types=1);

if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit;
}
require dirname(__DIR__) . '/src/bootstrap.php';

[$name, $email] = [$argv[1] ?? '', strtolower($argv[2] ?? '')];
if ($name === '' || !filter_var($email, FILTER_VALIDATE_EMAIL)) {
    exit("Usage: php scripts/create_admin.php \"Full Name\" email@example.com\n");
}
$password = getenv('ADMIN_PASSWORD') ?: '';
if ($password === '') {
    echo 'Password (min 10 characters): ';
    $password = trim((string) fgets(STDIN));
}
if (strlen($password) < 10) {
    exit("Password is too short.\n");
}
$existing = q('SELECT role FROM users WHERE email = ?', [$email])->fetch();
if ($existing && $existing['role'] !== 'admin') {
    exit("That e-mail belongs to a {$existing['role']} account.\n");
}
q(
    "INSERT INTO users (full_name, email, password_hash, role) VALUES (?,?,?,'admin')
     ON DUPLICATE KEY UPDATE full_name = VALUES(full_name), password_hash = VALUES(password_hash)",
    [$name, $email, password_hash($password, PASSWORD_DEFAULT)]
);
echo "Administrator saved: $email\n";
