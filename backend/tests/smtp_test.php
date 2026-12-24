<?php
// Checks the built-in SMTP client against a tiny fake SMTP server on this machine.
//   php tests/smtp_test.php
declare(strict_types=1);

if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit;
}

if (($argv[1] ?? '') === 'server') {
    $server = stream_socket_server('tcp://127.0.0.1:8625');
    $client = stream_socket_accept($server, 15);
    $log = fopen($argv[2], 'w');
    fwrite($client, "220 fake ready\r\n");
    $inData = false;
    while (($line = fgets($client)) !== false) {
        fwrite($log, $line);
        if ($inData) {
            if ($line === ".\r\n") {
                $inData = false;
                fwrite($client, "250 queued\r\n");
            }
            continue;
        }
        $reply = match (true) {
            str_starts_with($line, 'EHLO') => "250-fake\r\n250 AUTH LOGIN",
            str_starts_with($line, 'AUTH') => '334 VXNlcm5hbWU6',
            $line === base64_encode('mailer@example.test') . "\r\n" => '334 UGFzc3dvcmQ6',
            $line === base64_encode('mail-secret') . "\r\n" => '235 ok',
            str_starts_with($line, 'MAIL'), str_starts_with($line, 'RCPT') => '250 ok',
            str_starts_with($line, 'DATA') => '354 go',
            str_starts_with($line, 'QUIT') => '221 bye',
            default => '500 unknown',
        };
        $inData = str_starts_with($line, 'DATA');
        fwrite($client, "$reply\r\n");
    }
    exit;
}

$record = tempnam(sys_get_temp_dir(), 'smtp');
$server = proc_open([PHP_BINARY, __FILE__, 'server', $record], [], $pipes, null, null, ['bypass_shell' => true]);
usleep(700000);
foreach ([
    'MAIL_DRIVER' => 'smtp', 'SMTP_HOST' => '127.0.0.1', 'SMTP_PORT' => '8625', 'SMTP_SECURE' => 'none',
    'SMTP_USER' => 'mailer@example.test', 'SMTP_PASS' => 'mail-secret', 'MAIL_FROM' => 'mailer@example.test',
] as $key => $value) {
    putenv("$key=$value");
}
require dirname(__DIR__) . '/src/bootstrap.php';
require dirname(__DIR__) . '/src/mailer.php';

$sent = send_mail('someone@example.test', 'Your code', "code is: 123456\n");
proc_close($server);
$got = file_get_contents($record);
unlink($record);

$checks = [
    'message accepted' => $sent,
    'recipient sent' => str_contains($got, 'RCPT TO:<someone@example.test>'),
    'subject sent' => str_contains($got, 'Subject: Your code'),
    'body sent (base64)' => str_contains($got, base64_encode("code is: 123456\n")),
];
putenv('MAIL_DRIVER=log');
putenv('APP_ENV=production');
$checks['log driver refused in production'] = send_mail('someone@example.test', 'x', 'y') === false;

foreach ($checks as $name => $ok) {
    echo ($ok ? '  PASS  ' : '  FAIL  ') . $name . "\n";
}
exit(in_array(false, $checks, true) ? 1 : 0);
