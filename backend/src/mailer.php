<?php
declare(strict_types=1);

// Minimal SMTP client (works with Gmail app passwords, Brevo, hosting mailboxes).
// MAIL_DRIVER=smtp sends real mail. MAIL_DRIVER=log writes to a file and is
// accepted only for development and automated tests.

function send_mail(string $to, string $subject, string $text): bool
{
    try {
        $driver = env('MAIL_DRIVER', 'smtp');
        if ($driver === 'log') {
            if (env('APP_ENV', 'production') === 'production') {
                throw new RuntimeException('MAIL_DRIVER=log is not allowed when APP_ENV=production.');
            }
            $file = env('MAIL_LOG_FILE', dirname(__DIR__) . '/storage/mail.log');
            $entry = json_encode(['to' => $to, 'subject' => $subject, 'text' => $text]) . "\n";
            return file_put_contents($file, $entry, FILE_APPEND | LOCK_EX) !== false;
        }
        smtp_send($to, $subject, $text);
        return true;
    } catch (Throwable $e) {
        error_log('StudyMate mail error: ' . $e->getMessage());
        return false;
    }
}

function smtp_send(string $to, string $subject, string $text): void
{
    $host = env('SMTP_HOST');
    $port = (int) env('SMTP_PORT', '587');
    $secure = env('SMTP_SECURE', 'tls'); // tls (STARTTLS), ssl, or none
    $from = env('MAIL_FROM', env('SMTP_USER'));
    $fromName = env('MAIL_FROM_NAME', 'StudyMate');
    if ($host === '' || $from === '') {
        throw new RuntimeException('SMTP is not configured.');
    }

    $socket = @stream_socket_client(($secure === 'ssl' ? 'ssl://' : 'tcp://') . "$host:$port", $errno, $error, 15);
    if (!$socket) {
        throw new RuntimeException("Cannot reach SMTP server: $error");
    }
    stream_set_timeout($socket, 15);

    $expect = function (int $code) use ($socket): void {
        do {
            $line = fgets($socket, 1024);
            if ($line === false) {
                throw new RuntimeException('SMTP connection closed.');
            }
        } while (isset($line[3]) && $line[3] === '-');
        if ((int) substr($line, 0, 3) !== $code) {
            throw new RuntimeException('SMTP said: ' . trim($line));
        }
    };
    $send = function (string $command, int $code) use ($socket, $expect): void {
        fwrite($socket, $command . "\r\n");
        $expect($code);
    };

    $expect(220);
    $send('EHLO studymate', 250);
    if ($secure === 'tls') {
        $send('STARTTLS', 220);
        if (!stream_socket_enable_crypto($socket, true, STREAM_CRYPTO_METHOD_TLS_CLIENT)) {
            throw new RuntimeException('STARTTLS failed.');
        }
        $send('EHLO studymate', 250);
    }
    if (env('SMTP_USER') !== '') {
        $send('AUTH LOGIN', 334);
        $send(base64_encode(env('SMTP_USER')), 334);
        $send(base64_encode(env('SMTP_PASS')), 235);
    }
    $send("MAIL FROM:<$from>", 250);
    $send("RCPT TO:<$to>", 250);
    $send('DATA', 354);
    $message = implode("\r\n", [
        'Date: ' . date('r'),
        "From: $fromName <$from>",
        "To: <$to>",
        "Subject: $subject",
        'MIME-Version: 1.0',
        'Content-Type: text/plain; charset=UTF-8',
        'Content-Transfer-Encoding: base64',
        '',
        chunk_split(base64_encode($text)),
    ]);
    $send($message . "\r\n.", 250);
    fwrite($socket, "QUIT\r\n");
    fclose($socket);
}
