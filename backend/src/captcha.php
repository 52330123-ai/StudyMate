<?php
declare(strict_types=1);

// Image CAPTCHA drawn in pure PHP (no GD extension needed). The answer never
// leaves the server: the client only receives a PNG and a challenge id.

const CAPTCHA_SECONDS = 180;
const CAPTCHA_LENGTH = 5;

/** 5x7 bitmap font; look-alike characters (0/O, 1/I, 2/Z, ...) are left out. */
function captcha_font(): array
{
    return [
        'A' => ['01110','10001','10001','11111','10001','10001','10001'],
        'C' => ['01110','10001','10000','10000','10000','10001','01110'],
        'E' => ['11111','10000','10000','11110','10000','10000','11111'],
        'F' => ['11111','10000','10000','11110','10000','10000','10000'],
        'H' => ['10001','10001','10001','11111','10001','10001','10001'],
        'K' => ['10001','10010','10100','11000','10100','10010','10001'],
        'L' => ['10000','10000','10000','10000','10000','10000','11111'],
        'M' => ['10001','11011','10101','10101','10001','10001','10001'],
        'P' => ['11110','10001','10001','11110','10000','10000','10000'],
        'R' => ['11110','10001','10001','11110','10100','10010','10001'],
        'T' => ['11111','00100','00100','00100','00100','00100','00100'],
        'X' => ['10001','10001','01010','00100','01010','10001','10001'],
        'Y' => ['10001','10001','01010','00100','00100','00100','00100'],
        '3' => ['11110','00001','00001','01110','00001','00001','11110'],
        '4' => ['00010','00110','01010','10010','11111','00010','00010'],
        '7' => ['11111','00001','00010','00100','01000','01000','01000'],
    ];
}

function captcha_png(string $text): string
{
    $width = 220;
    $height = 80;
    $background = "\xF5\xF6\xFB";
    $rows = array_fill(0, $height, str_repeat($background, $width));
    $set = function (int $x, int $y, string $rgb) use (&$rows, $width, $height) {
        if ($x >= 0 && $x < $width && $y >= 0 && $y < $height) {
            $rows[$y] = substr_replace($rows[$y], $rgb, $x * 3, 3);
        }
    };
    $colour = fn () => chr(random_int(20, 110)) . chr(random_int(20, 110)) . chr(random_int(80, 180));

    $font = captcha_font();
    $x0 = random_int(8, 18);
    foreach (str_split($text) as $char) {
        $rgb = $colour();
        $y0 = random_int(8, 24);
        $slant = random_int(-30, 30) / 100;
        foreach ($font[$char] as $gy => $line) {
            foreach (str_split($line) as $gx => $bit) {
                if ($bit !== '1') {
                    continue;
                }
                for ($dy = 0; $dy < 6; $dy++) {
                    for ($dx = 0; $dx < 6; $dx++) {
                        $py = $y0 + $gy * 6 + $dy;
                        $set($x0 + $gx * 6 + $dx + (int) round($slant * ($py - $y0 - 21)), $py, $rgb);
                    }
                }
            }
        }
        $x0 += random_int(38, 42);
    }
    // noise: lines and dots
    for ($i = 0; $i < 3; $i++) {
        $rgb = $colour();
        $y1 = random_int(0, $height);
        $y2 = random_int(0, $height);
        for ($x = 0; $x < $width; $x++) {
            $y = (int) ($y1 + ($y2 - $y1) * $x / $width);
            $set($x, $y, $rgb);
        }
    }
    for ($i = 0; $i < 300; $i++) {
        $set(random_int(0, $width - 1), random_int(0, $height - 1), $colour());
    }

    $chunk = fn (string $type, string $data) =>
        pack('N', strlen($data)) . $type . $data . pack('N', crc32($type . $data));
    $raw = '';
    foreach ($rows as $row) {
        $raw .= "\x00" . $row;
    }
    return "\x89PNG\r\n\x1a\n"
        . $chunk('IHDR', pack('NNCCCCC', $width, $height, 8, 2, 0, 0, 0))
        . $chunk('IDAT', gzcompress($raw))
        . $chunk('IEND', '');
}

function captcha_create(): never
{
    q('DELETE FROM captcha_challenges WHERE expires_at <= ?', [now_sql()]);
    $alphabet = implode('', array_map('strval', array_keys(captcha_font())));
    $text = '';
    for ($i = 0; $i < CAPTCHA_LENGTH; $i++) {
        $text .= $alphabet[random_int(0, strlen($alphabet) - 1)];
    }
    $id = bin2hex(random_bytes(16));
    q(
        'INSERT INTO captcha_challenges (id, answer_hash, expires_at) VALUES (?,?,?)',
        [$id, secret_hash($text), now_sql(CAPTCHA_SECONDS)]
    );
    respond([
        'captcha_id' => $id,
        'image' => base64_encode(captcha_png($text)),
        'expires_in' => CAPTCHA_SECONDS,
    ]);
}

/** Check and consume a challenge. Each challenge can be tried exactly once. */
function captcha_verify(array $in): void
{
    $id = is_string($in['captcha_id'] ?? null) ? $in['captcha_id'] : '';
    $answer = is_string($in['captcha_answer'] ?? null) ? strtoupper(trim($in['captcha_answer'])) : '';
    $row = q('SELECT answer_hash, expires_at FROM captcha_challenges WHERE id = ?', [$id])->fetch();
    // Only the request that manages to delete the row may use it (prevents replay).
    $consumed = $row && q('DELETE FROM captcha_challenges WHERE id = ?', [$id])->rowCount() === 1;
    if (!$consumed || strtotime($row['expires_at']) <= time()) {
        throw new ApiError(422, 'CAPTCHA_EXPIRED', 'The CAPTCHA expired. Enter the new one.');
    }
    if (!hash_equals($row['answer_hash'], secret_hash($answer))) {
        throw new ApiError(422, 'CAPTCHA_WRONG', 'The CAPTCHA answer is wrong.');
    }
}
