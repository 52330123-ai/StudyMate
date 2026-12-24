-- StudyMate - Peer Study & Tutoring Slot Reservation System
-- CSCI 410 Project 2 (Version 1) - table creation script (MySQL 8 / MariaDB 10.4+)
--
-- Import into an EMPTY database that you have already selected, for example:
--   mysql -u USER -p DATABASE_NAME < schema.sql
-- (or phpMyAdmin > choose the database > Import)

SET NAMES utf8mb4;

CREATE TABLE users (
  id            INT UNSIGNED NOT NULL AUTO_INCREMENT,
  full_name     VARCHAR(100) NOT NULL,
  email         VARCHAR(190) NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  role          ENUM('student','tutor','admin') NOT NULL,
  bio           VARCHAR(500) NOT NULL DEFAULT '',
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_users_email (email),
  KEY idx_users_role (role)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Pending registrations. A row in `users` is created only after the e-mailed code is confirmed.
CREATE TABLE email_verifications (
  id            INT UNSIGNED NOT NULL AUTO_INCREMENT,
  token_hash    CHAR(64) NOT NULL,
  full_name     VARCHAR(100) NOT NULL,
  email         VARCHAR(190) NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  role          ENUM('student','tutor') NOT NULL,
  bio           VARCHAR(500) NOT NULL DEFAULT '',
  subject_ids   VARCHAR(255) NOT NULL DEFAULT '',
  code_hash     CHAR(64) NOT NULL,
  attempts      TINYINT UNSIGNED NOT NULL DEFAULT 0,
  send_count    TINYINT UNSIGNED NOT NULL DEFAULT 1,
  last_sent_at  DATETIME NOT NULL,
  expires_at    DATETIME NOT NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_verif_token (token_hash),
  KEY idx_verif_email (email),
  KEY idx_verif_expires (expires_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE auth_sessions (
  id         INT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id    INT UNSIGNED NOT NULL,
  token_hash CHAR(64) NOT NULL,
  created_at DATETIME NOT NULL,
  expires_at DATETIME NOT NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_session_token (token_hash),
  KEY idx_session_user (user_id),
  KEY idx_session_expires (expires_at),
  CONSTRAINT fk_session_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE captcha_challenges (
  id          CHAR(32) NOT NULL,
  answer_hash CHAR(64) NOT NULL,
  expires_at  DATETIME NOT NULL,
  PRIMARY KEY (id),
  KEY idx_captcha_expires (expires_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE subjects (
  id   INT UNSIGNED NOT NULL AUTO_INCREMENT,
  name VARCHAR(80) NOT NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_subject_name (name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE tutor_subjects (
  tutor_id   INT UNSIGNED NOT NULL,
  subject_id INT UNSIGNED NOT NULL,
  PRIMARY KEY (tutor_id, subject_id),
  KEY idx_ts_subject (subject_id),
  CONSTRAINT fk_ts_tutor FOREIGN KEY (tutor_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT fk_ts_subject FOREIGN KEY (subject_id) REFERENCES subjects (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE rooms (
  id       INT UNSIGNED NOT NULL AUTO_INCREMENT,
  name     VARCHAR(60) NOT NULL,
  location VARCHAR(120) NOT NULL DEFAULT '',
  capacity SMALLINT UNSIGNED NOT NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_room_name (name),
  CONSTRAINT chk_room_capacity CHECK (capacity > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Slot times are campus local time (APP_TIMEZONE in the API).
CREATE TABLE availability_slots (
  id         INT UNSIGNED NOT NULL AUTO_INCREMENT,
  tutor_id   INT UNSIGNED NOT NULL,
  subject_id INT UNSIGNED NOT NULL,
  room_id    INT UNSIGNED NOT NULL,
  slot_date  DATE NOT NULL,
  start_time TIME NOT NULL,
  end_time   TIME NOT NULL,
  notes      VARCHAR(300) NOT NULL DEFAULT '',
  status     ENUM('active','cancelled') NOT NULL DEFAULT 'active',
  created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_slot_tutor (tutor_id, slot_date),
  KEY idx_slot_room (room_id, slot_date),
  KEY idx_slot_subject (subject_id, slot_date),
  KEY idx_slot_date (slot_date, start_time),
  CONSTRAINT fk_slot_tutor FOREIGN KEY (tutor_id) REFERENCES users (id),
  CONSTRAINT fk_slot_subject FOREIGN KEY (subject_id) REFERENCES subjects (id),
  CONSTRAINT fk_slot_room FOREIGN KEY (room_id) REFERENCES rooms (id),
  CONSTRAINT chk_slot_time CHECK (end_time > start_time)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE reservations (
  id           INT UNSIGNED NOT NULL AUTO_INCREMENT,
  slot_id      INT UNSIGNED NOT NULL,
  student_id   INT UNSIGNED NOT NULL,
  status       ENUM('active','cancelled') NOT NULL DEFAULT 'active',
  created_at   DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  cancelled_at DATETIME NULL,
  -- 1 while active, NULL once cancelled: lets the unique key block duplicates but allow re-booking
  active_key   TINYINT GENERATED ALWAYS AS (IF(status = 'active', 1, NULL)) STORED,
  PRIMARY KEY (id),
  UNIQUE KEY uq_res_active (student_id, slot_id, active_key),
  KEY idx_res_slot (slot_id, status),
  CONSTRAINT fk_res_slot FOREIGN KEY (slot_id) REFERENCES availability_slots (id) ON DELETE CASCADE,
  CONSTRAINT fk_res_student FOREIGN KEY (student_id) REFERENCES users (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE notifications (
  id         INT UNSIGNED NOT NULL AUTO_INCREMENT,
  user_id    INT UNSIGNED NOT NULL,
  slot_id    INT UNSIGNED NULL,
  type       ENUM('booking','cancellation','reminder') NOT NULL,
  title      VARCHAR(120) NOT NULL,
  message    VARCHAR(400) NOT NULL,
  visible_at DATETIME NOT NULL,
  read_at    DATETIME NULL,
  emailed_at DATETIME NULL,
  -- set only for reminders, so one user never gets two reminders for one session
  dedup_key  VARCHAR(60) NULL,
  PRIMARY KEY (id),
  UNIQUE KEY uq_notif_dedup (dedup_key),
  KEY idx_notif_user (user_id, visible_at),
  KEY idx_notif_slot (slot_id),
  CONSTRAINT fk_notif_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
  CONSTRAINT fk_notif_slot FOREIGN KEY (slot_id) REFERENCES availability_slots (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
