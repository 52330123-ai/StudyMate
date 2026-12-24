<?php
declare(strict_types=1);

// Single entry point of the StudyMate REST API.

ini_set('display_errors', '0');
header('Content-Type: application/json; charset=utf-8');
header('X-Content-Type-Options: nosniff');
header('Cache-Control: no-store');

$src = dirname(__DIR__) . '/src';

try {
    foreach (['bootstrap', 'auth', 'captcha', 'mailer', 'catalog', 'slots', 'reservations', 'admin'] as $file) {
        require "$src/$file.php";
    }

    $origin = env('CORS_ORIGIN');
    if ($origin !== '') {
        header("Access-Control-Allow-Origin: $origin");
        header('Access-Control-Allow-Headers: Authorization, Content-Type');
        header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
    }
    $method = $_SERVER['REQUEST_METHOD'];
    if ($method === 'OPTIONS') {
        http_response_code(204);
        exit;
    }

    // Path relative to this folder, with or without "index.php" in the URL.
    $path = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH) ?: '/';
    if (PHP_SAPI !== 'cli-server') {
        $base = rtrim(str_replace('\\', '/', dirname($_SERVER['SCRIPT_NAME'])), '/');
        if ($base !== '' && str_starts_with($path, $base)) {
            $path = substr($path, strlen($base));
        }
    }
    $path = '/' . trim(preg_replace('#^/?index\.php#', '', $path), '/');

    $routes = [
        ['GET', '/health', function () {
            q('SELECT 1 FROM users LIMIT 1');
            respond(['status' => 'ok', 'database' => 'ok', 'time' => date('c')]);
        }],
        ['GET', '/captcha', 'captcha_create'],
        ['POST', '/auth/register', 'auth_register'],
        ['POST', '/auth/verify', 'auth_verify'],
        ['POST', '/auth/resend', 'auth_resend'],
        ['POST', '/auth/login', 'auth_login'],
        ['POST', '/auth/logout', 'auth_logout'],
        ['GET', '/auth/me', 'auth_me'],
        ['GET', '/subjects', 'subjects_list'],
        ['GET', '/rooms', 'rooms_list'],
        ['GET', '/tutor/profile', 'tutor_profile'],
        ['PUT', '/tutor/profile', 'tutor_profile_update'],
        ['GET', '/tutor/slots', 'tutor_slots_list'],
        ['POST', '/tutor/slots', 'tutor_slot_create'],
        ['PUT', '/tutor/slots/(\d+)', 'tutor_slot_update'],
        ['DELETE', '/tutor/slots/(\d+)', 'tutor_slot_delete'],
        ['GET', '/tutor/sessions', 'tutor_sessions'],
        ['GET', '/slots', 'slots_search'],
        ['GET', '/slots/(\d+)', 'slot_details'],
        ['GET', '/reservations', 'reservations_mine'],
        ['POST', '/reservations', 'reservation_create'],
        ['DELETE', '/reservations/(\d+)', 'reservation_cancel'],
        ['GET', '/reminders', 'reminders'],
        ['GET', '/notifications', 'notifications_list'],
        ['POST', '/notifications/read', 'notifications_read'],
        ['GET', '/admin/stats', 'admin_stats'],
        ['GET', '/admin/tutors', 'admin_tutors'],
        ['GET', '/admin/slots', 'admin_slots'],
        ['GET', '/admin/reservations', 'admin_reservations'],
        ['GET', '/admin/top-helpers', 'admin_top_helpers'],
    ];

    $pathExists = false;
    foreach ($routes as [$routeMethod, $pattern, $handler]) {
        if (preg_match('#^' . $pattern . '$#', $path, $matches)) {
            $pathExists = true;
            if ($routeMethod === $method) {
                $handler(...array_map('intval', array_slice($matches, 1)));
            }
        }
    }
    $pathExists
        ? respond_error(405, 'METHOD_NOT_ALLOWED', 'Method not allowed.')
        : respond_error(404, 'NOT_FOUND', 'Unknown endpoint.');
} catch (Throwable $e) {
    if (class_exists('ApiError', false) && $e instanceof ApiError) {
        respond_error($e->status, $e->errorCode, $e->getMessage(), $e->fields);
    }
    // Details go to the server log only.
    error_log('StudyMate error: ' . $e);
    http_response_code(500);
    echo json_encode(['success' => false, 'error' => ['code' => 'SERVER_ERROR', 'message' => 'Something went wrong on the server.']]);
}
