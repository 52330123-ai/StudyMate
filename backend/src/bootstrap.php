<?php
declare(strict_types=1);

// Core helpers: configuration, database, JSON responses and input validation.

/** Read a setting from the real environment first, then from backend/.env. */
function env(string $key, string $default = ''): string
{
    static $file = null;
    $real = getenv($key);
    if ($real !== false && $real !== '') {
        return $real;
    }
    if ($file === null) {
        $file = [];
        $path = getenv('STUDYMATE_ENV_FILE') ?: dirname(__DIR__) . '/.env';
        if (is_file($path)) {
            foreach (file($path, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES) as $line) {
                $line = trim($line);
                if ($line === '' || $line[0] === '#' || !str_contains($line, '=')) {
                    continue;
                }
                [$name, $value] = explode('=', $line, 2);
                $file[trim($name)] = trim(trim($value), "\"'");
            }
        }
    }
    return $file[$key] ?? $default;
}

date_default_timezone_set(env('APP_TIMEZONE', 'Asia/Beirut'));

/** Secret used to hash CAPTCHA answers and e-mail codes. */
function app_secret(): string
{
    $secret = env('APP_SECRET');
    if (strlen($secret) < 16) {
        throw new RuntimeException('APP_SECRET is missing or shorter than 16 characters.');
    }
    return $secret;
}

function secret_hash(string $value): string
{
    return hash_hmac('sha256', $value, app_secret());
}

function db(): PDO
{
    static $pdo = null;
    if ($pdo === null) {
        $dsn = sprintf(
            'mysql:host=%s;port=%s;dbname=%s;charset=utf8mb4',
            env('DB_HOST', '127.0.0.1'),
            env('DB_PORT', '3306'),
            env('DB_NAME', 'studymate')
        );
        $pdo = new PDO($dsn, env('DB_USER'), env('DB_PASS'), [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
        ]);
        // Keep MySQL's clock in the same time zone as PHP.
        $pdo->prepare('SET time_zone = ?')->execute([date('P')]);
    }
    return $pdo;
}

/** Run a prepared statement. */
function q(string $sql, array $params = []): PDOStatement
{
    $stmt = db()->prepare($sql);
    $stmt->execute($params);
    return $stmt;
}

function now_sql(int $offsetSeconds = 0): string
{
    return date('Y-m-d H:i:s', time() + $offsetSeconds);
}

/**
 * Run $work inside a transaction. Used by every operation that must check for
 * conflicts and then write. Retries if MySQL reports a deadlock or lock timeout.
 */
function transaction(callable $work): mixed
{
    $pdo = db();
    for ($attempt = 1; ; $attempt++) {
        $pdo->exec('SET TRANSACTION ISOLATION LEVEL READ COMMITTED');
        $pdo->beginTransaction();
        try {
            $result = $work();
            $pdo->commit();
            return $result;
        } catch (Throwable $e) {
            if ($pdo->inTransaction()) {
                $pdo->rollBack();
            }
            $deadlock = $e instanceof PDOException && in_array($e->errorInfo[1] ?? 0, [1205, 1213], true);
            if (!$deadlock || $attempt >= 3) {
                throw $e;
            }
            usleep(50000 * $attempt);
        }
    }
}

/** An error that is safe to show to the client. */
class ApiError extends Exception
{
    public function __construct(
        public int $status,
        public string $errorCode,
        string $message,
        public array $fields = []
    ) {
        parent::__construct($message);
    }
}

function respond(mixed $data = null, int $status = 200): never
{
    http_response_code($status);
    echo json_encode(['success' => true, 'data' => $data], JSON_UNESCAPED_UNICODE);
    exit;
}

function respond_error(int $status, string $code, string $message, array $fields = []): never
{
    http_response_code($status);
    $error = ['code' => $code, 'message' => $message];
    if ($fields) {
        $error['fields'] = $fields;
    }
    echo json_encode(['success' => false, 'error' => $error], JSON_UNESCAPED_UNICODE);
    exit;
}

function body(): array
{
    static $body = null;
    if ($body === null) {
        $raw = file_get_contents('php://input', false, null, 0, 65536);
        if ($raw === '' || $raw === false) {
            return $body = [];
        }
        $decoded = json_decode($raw, true);
        if (!is_array($decoded)) {
            throw new ApiError(400, 'BAD_JSON', 'The request body must be a JSON object.');
        }
        $body = $decoded;
    }
    return $body;
}

function invalid(string $field, string $message): never
{
    throw new ApiError(422, 'VALIDATION_ERROR', $message, [$field => $message]);
}

function str_field(array $source, string $name, int $max, bool $required = true): string
{
    $value = $source[$name] ?? '';
    if (!is_string($value)) {
        invalid($name, "$name must be text.");
    }
    $value = trim($value);
    if ($value === '' && $required) {
        invalid($name, "$name is required.");
    }
    if (mb_strlen($value) > $max) {
        invalid($name, "$name may not be longer than $max characters.");
    }
    return $value;
}

function int_field(array $source, string $name): int
{
    $value = filter_var($source[$name] ?? null, FILTER_VALIDATE_INT, ['options' => ['min_range' => 1]]);
    if ($value === false) {
        invalid($name, "$name is required.");
    }
    return $value;
}

function date_field(array $source, string $name): string
{
    $value = str_field($source, $name, 10);
    $date = DateTime::createFromFormat('!Y-m-d', $value);
    if (!$date || $date->format('Y-m-d') !== $value) {
        invalid($name, "$name must be a valid date (YYYY-MM-DD).");
    }
    return $value;
}

/** Returns HH:MM:00 */
function time_field(array $source, string $name): string
{
    $value = str_field($source, $name, 8);
    if (!preg_match('/^([01]\d|2[0-3]):[0-5]\d(:00)?$/', $value)) {
        invalid($name, "$name must be a valid time (HH:MM).");
    }
    return substr($value, 0, 5) . ':00';
}
