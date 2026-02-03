-- MySQL 8+ schema for shift/ticket tracking app
-- Date: 2026-02-02
-- Notes:
-- - Designed for MySQL 8.0+ with InnoDB and utf8mb4.
-- - Uses ENUM columns (MySQL style) instead of CREATE TYPE.
-- - Timestamps stored as DATETIME(3) (recommended: store in UTC in app).
-- - CHECK constraints are enforced in MySQL 8.0.16+.

SET NAMES utf8mb4;
SET time_zone = '+00:00';

-- Create a database if you want:
-- CREATE DATABASE IF NOT EXISTS shift_tickets
--   CHARACTER SET utf8mb4
--   COLLATE utf8mb4_0900_ai_ci;
-- USE shift_tickets;

-- =========================
-- segments
-- =========================
CREATE TABLE IF NOT EXISTS segments (
  id          BIGINT NOT NULL AUTO_INCREMENT,
  code        VARCHAR(64) NOT NULL,
  label       VARCHAR(255) NOT NULL,
  created_at  DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (id),
  UNIQUE KEY uq_segments_code (code)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- =========================
-- users
-- =========================
CREATE TABLE IF NOT EXISTS users (
  id                  BIGINT NOT NULL AUTO_INCREMENT,
  full_name           VARCHAR(255) NOT NULL,
  email               VARCHAR(255) NOT NULL,
  role                ENUM('member','super_admin') NOT NULL DEFAULT 'member',
  segment_id          BIGINT NULL,

  default_work_start  TIME NOT NULL DEFAULT '08:00:00',
  default_work_end    TIME NOT NULL DEFAULT '17:00:00',

  is_active           TINYINT(1) NOT NULL DEFAULT 1,
  created_at          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),

  PRIMARY KEY (id),
  UNIQUE KEY uq_users_email (email),
  KEY idx_users_segment_id (segment_id),
  KEY idx_users_role (role),
  CONSTRAINT fk_users_segment
    FOREIGN KEY (segment_id) REFERENCES segments(id)
    ON DELETE SET NULL
    ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- =========================
-- tickets
-- =========================
CREATE TABLE IF NOT EXISTS tickets (
  id                  BIGINT NOT NULL AUTO_INCREMENT,
  title               VARCHAR(255) NOT NULL,
  description         TEXT NOT NULL,
  priority            ENUM('high','medium','low') NOT NULL DEFAULT 'medium',
  status              ENUM('new','assigned','in_progress','resolved') NOT NULL DEFAULT 'new',

  created_by_user_id  BIGINT NOT NULL,
  assigned_to_user_id BIGINT NULL,

  segment_source_id   BIGINT NULL,
  segment_target_id   BIGINT NULL,

  created_at          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  resolved_at         DATETIME(3) NULL,

  PRIMARY KEY (id),
  KEY idx_tickets_status_priority (status, priority),
  KEY idx_tickets_assigned_to (assigned_to_user_id),
  KEY idx_tickets_created_by (created_by_user_id),
  KEY idx_tickets_created_at (created_at),
  KEY idx_tickets_segment_source (segment_source_id),
  KEY idx_tickets_segment_target (segment_target_id),

  CONSTRAINT fk_tickets_created_by
    FOREIGN KEY (created_by_user_id) REFERENCES users(id)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT fk_tickets_assigned_to
    FOREIGN KEY (assigned_to_user_id) REFERENCES users(id)
    ON DELETE SET NULL
    ON UPDATE CASCADE,
  CONSTRAINT fk_tickets_segment_source
    FOREIGN KEY (segment_source_id) REFERENCES segments(id)
    ON DELETE SET NULL
    ON UPDATE CASCADE,
  CONSTRAINT fk_tickets_segment_target
    FOREIGN KEY (segment_target_id) REFERENCES segments(id)
    ON DELETE SET NULL
    ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- Optional: ticket comments / notes
CREATE TABLE IF NOT EXISTS ticket_comments (
  id          BIGINT NOT NULL AUTO_INCREMENT,
  ticket_id   BIGINT NOT NULL,
  user_id     BIGINT NOT NULL,
  body        TEXT NOT NULL,
  created_at  DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),

  PRIMARY KEY (id),
  KEY idx_ticket_comments_ticket_id (ticket_id),
  CONSTRAINT fk_ticket_comments_ticket
    FOREIGN KEY (ticket_id) REFERENCES tickets(id)
    ON DELETE CASCADE
    ON UPDATE CASCADE,
  CONSTRAINT fk_ticket_comments_user
    FOREIGN KEY (user_id) REFERENCES users(id)
    ON DELETE RESTRICT
    ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- =========================
-- shift reports
-- =========================
CREATE TABLE IF NOT EXISTS shift_reports (
  id                      BIGINT NOT NULL AUTO_INCREMENT,
  user_id                 BIGINT NOT NULL,
  shift_date              DATE NOT NULL,
  shift                   ENUM('day','night') NOT NULL,

  start_time              DATETIME(3) NULL,
  end_time                DATETIME(3) NULL,

  jira_tickets_start_count INT NULL,
  zoho_tickets_start_count INT NULL,
  jira_tickets_end_count   INT NULL,
  zoho_tickets_end_count   INT NULL,

  incidents_in_progress   TEXT NULL,
  incidents_resolved      TEXT NULL,
  comments                TEXT NULL,

  created_at              DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at              DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),

  PRIMARY KEY (id),
  UNIQUE KEY uq_shift_reports_user_date_shift (user_id, shift_date, shift),
  KEY idx_shift_reports_user_date (user_id, shift_date),
  KEY idx_shift_reports_shift_date (shift, shift_date),
  KEY idx_shift_reports_end_time (end_time),
  CONSTRAINT fk_shift_reports_user
    FOREIGN KEY (user_id) REFERENCES users(id)
    ON DELETE RESTRICT
    ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- =========================
-- attachments
-- =========================
CREATE TABLE IF NOT EXISTS attachments (
  id              BIGINT NOT NULL AUTO_INCREMENT,
  kind            ENUM('jira_start','zoho_start','jira_end','zoho_end','ticket') NOT NULL,

  shift_report_id BIGINT NULL,
  ticket_id       BIGINT NULL,

  url             TEXT NOT NULL,
  file_name       VARCHAR(255) NULL,
  mime_type       VARCHAR(255) NULL,
  notes           TEXT NULL,

  created_by      BIGINT NULL,
  created_at      DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),

  PRIMARY KEY (id),
  KEY idx_attachments_shift_report_id (shift_report_id),
  KEY idx_attachments_ticket_id (ticket_id),
  KEY idx_attachments_kind (kind),

  CONSTRAINT ck_attachments_owner CHECK (
    (shift_report_id IS NOT NULL AND ticket_id IS NULL) OR
    (shift_report_id IS NULL AND ticket_id IS NOT NULL)
  ),

  CONSTRAINT fk_attachments_shift_report
    FOREIGN KEY (shift_report_id) REFERENCES shift_reports(id)
    ON DELETE CASCADE
    ON UPDATE CASCADE,
  CONSTRAINT fk_attachments_ticket
    FOREIGN KEY (ticket_id) REFERENCES tickets(id)
    ON DELETE CASCADE
    ON UPDATE CASCADE,
  CONSTRAINT fk_attachments_created_by
    FOREIGN KEY (created_by) REFERENCES users(id)
    ON DELETE SET NULL
    ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- =========================
-- activity logs
-- =========================
CREATE TABLE IF NOT EXISTS activity_logs (
  id            BIGINT NOT NULL AUTO_INCREMENT,
  actor_user_id BIGINT NULL,
  action        ENUM(
    'user_created',
    'user_updated',
    'user_deleted',
    'ticket_created',
    'ticket_updated',
    'ticket_assigned',
    'ticket_status_changed',
    'ticket_resolved',
    'shift_started',
    'shift_ended',
    'shift_updated',
    'attachment_added',
    'attachment_removed'
  ) NOT NULL,

  entity_type   VARCHAR(64) NOT NULL,
  entity_id     VARCHAR(64) NOT NULL,
  message       TEXT NULL,

  before_json   JSON NULL,
  after_json    JSON NULL,

  ip_address    VARCHAR(64) NULL,
  user_agent    TEXT NULL,
  created_at    DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),

  PRIMARY KEY (id),
  KEY idx_activity_logs_entity (entity_type, entity_id),
  KEY idx_activity_logs_actor (actor_user_id),
  KEY idx_activity_logs_created_at (created_at),
  CONSTRAINT fk_activity_logs_actor
    FOREIGN KEY (actor_user_id) REFERENCES users(id)
    ON DELETE SET NULL
    ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- =========================
-- View: tickets needing attention (>24h unassigned/unresolved)
-- =========================
CREATE OR REPLACE VIEW v_tickets_unassigned_over_24h AS
SELECT
  t.*,
  TIMESTAMPDIFF(SECOND, t.created_at, UTC_TIMESTAMP(3)) AS age_seconds
FROM tickets t
WHERE
  t.assigned_to_user_id IS NULL
  AND t.status <> 'resolved'
  AND t.created_at < (UTC_TIMESTAMP(3) - INTERVAL 24 HOUR);

