<?php
// Optional backup for phone reminders: e-mails each reminder once, one hour before.
// Schedule it every 5 minutes on the host (cron / scheduled task):
//   php /path/to/backend/scripts/send_reminders.php
declare(strict_types=1);

if (PHP_SAPI !== 'cli') {
    http_response_code(404);
    exit;
}
require dirname(__DIR__) . '/src/bootstrap.php';
require dirname(__DIR__) . '/src/mailer.php';

$rows = q(
    "SELECT n.id, n.title, n.message, u.email
       FROM notifications n
       JOIN users u ON u.id = n.user_id
       JOIN availability_slots s ON s.id = n.slot_id
      WHERE n.type = 'reminder' AND n.emailed_at IS NULL AND n.visible_at <= ?
        AND TIMESTAMP(s.slot_date, s.start_time) > ?",
    [now_sql(), now_sql()]
)->fetchAll();

$sent = 0;
foreach ($rows as $row) {
    // Claim the row first so two overlapping runs never send it twice.
    if (q('UPDATE notifications SET emailed_at = ? WHERE id = ? AND emailed_at IS NULL', [now_sql(), $row['id']])->rowCount() !== 1) {
        continue;
    }
    if (send_mail($row['email'], 'StudyMate: ' . $row['title'], $row['message'] . "\n")) {
        $sent++;
    } else {
        q('UPDATE notifications SET emailed_at = NULL WHERE id = ?', [$row['id']]);
    }
}
echo "Reminders sent: $sent\n";
