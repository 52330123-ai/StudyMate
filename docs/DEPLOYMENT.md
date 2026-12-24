# Deployment

The specification forbids local servers for the final submission: host both the PHP API and MySQL.

## 1. What you must provide
1. A PHP 8.1+ and MySQL/MariaDB hosting account with HTTPS.
2. An SMTP sender for verification codes (for example a Gmail address with an *app password*,
   or a Brevo SMTP key).
3. A GitHub repository.

## 2. Choosing a host
`alwaysdata.net` has a free plan with PHP and MySQL-compatible databases and is a reasonable first
choice. Check its current limits (and that outgoing SMTP works) before relying on it. Any cPanel
host works too. Avoid free hosts that put a browser "anti-bot" page in front of every request
(InfinityFree is known for this): a phone app cannot pass it.

## 3. Database
1. Create a database and a database user in the host's panel.
2. In phpMyAdmin select the database and import `database/schema.sql`, then `database/seed.sql`.
   `seed.sql` **deletes all rows first**. Its dates are relative to the import moment, so import it
   again on demonstration day. In summer change `SET time_zone = '+02:00'` to `'+03:00'`.

## 4. API
1. Upload the `backend` folder **without** `.env`, `tests` or log files.
2. Point the site (or a sub-path such as `/api`) at `backend/public`. Only `public` should be
   reachable; the other folders also carry `.htaccess` files that deny access.
3. Create `backend/.env` from `.env.example` on the server (or set the same environment variables
   in the panel):
   - `APP_ENV=production`
   - `APP_SECRET` = 64 random hex characters (`php -r "echo bin2hex(random_bytes(32));"`)
   - `DB_HOST`, `DB_NAME`, `DB_USER`, `DB_PASS`
   - `MAIL_DRIVER=smtp`, `SMTP_HOST`, `SMTP_PORT=587`, `SMTP_SECURE=tls`, `SMTP_USER`,
     `SMTP_PASS`, `MAIL_FROM`
4. Turn on HTTPS (a certificate is normally automatic; force https in the panel).
5. Verify in a browser: `https://YOUR-HOST/api/health` must show
   `{"success":true,"data":{"status":"ok","database":"ok",...}}`.
   Also check that `https://YOUR-HOST/.env` and `.../api/.env` do **not** download anything.
6. Change the public demo admin password (on the server):
   `php scripts/create_admin.php "Campus Admin" admin@studymate.test`
7. Optional: schedule `php /path/backend/scripts/send_reminders.php` every 5 minutes.
8. Register with your own e-mail in the app to confirm that real mail arrives.

If the host has no URL rewriting, use `https://YOUR-HOST/api/index.php` as the base URL.

## 5. APK
```powershell
cd app
.\build_apk.ps1 -ApiUrl https://YOUR-HOST/api
```
The script checks `/health`, builds, and copies the APK to `dist\StudyMate.apk`.
It is signed with the debug key, which is fine for a demonstration but not for an app store.

## 6. Physical phone
1. Phone: Settings → About phone → tap *Build number* seven times → Developer options →
   enable *USB debugging*. Connect by cable and accept the prompt.
2. `adb devices` must list it, then `adb install -r dist\StudyMate.apk`
   (or copy the APK to the phone and open it, allowing installation from that source).
3. Check on the phone:
   - [ ] register with a real e-mail, verify, log in
   - [ ] close and reopen: still signed in
   - [ ] allow notifications; reserve a session; reminder arrives one hour before
   - [ ] tutor: create, edit, delete a slot; booked sessions
   - [ ] admin: dashboard and charts
   - [ ] airplane mode: an error with *Retry* appears
   - [ ] set battery usage for StudyMate to *Unrestricted*

## 7. GitHub
Create an empty repository on github.com, then:
```powershell
git remote add origin https://github.com/YOUR-NAME/studymate.git
```
```powershell
git push -u origin main
```

## 8. Google Classroom
1. `database/schema.sql`
2. `https://YOUR-HOST/api`
3. your GitHub repository address
