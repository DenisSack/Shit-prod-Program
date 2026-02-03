-- Migration: add username/password + incidents (MySQL 8+)
-- Run in phpMyAdmin on database shift_tickets

-- 1) Auth fields
ALTER TABLE users
  ADD COLUMN username VARCHAR(64) NULL AFTER email,
  ADD COLUMN password_hash VARCHAR(255) NULL AFTER username,
  ADD UNIQUE KEY uq_users_username (username);

-- 2) Incidents table
CREATE TABLE IF NOT EXISTS incidents (
  id                  BIGINT NOT NULL AUTO_INCREMENT,
  title               VARCHAR(255) NOT NULL,
  description         TEXT NOT NULL,
  status              ENUM('pending','resolved') NOT NULL DEFAULT 'pending',

  created_by_user_id  BIGINT NOT NULL,
  assigned_to_user_id BIGINT NULL,
  segment_id          BIGINT NULL,
  shift_report_id     BIGINT NULL,

  created_at          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at          DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  resolved_at         DATETIME(3) NULL,

  PRIMARY KEY (id),
  KEY idx_incidents_status (status),
  KEY idx_incidents_assigned_to (assigned_to_user_id),
  KEY idx_incidents_segment_id (segment_id),
  KEY idx_incidents_shift_report_id (shift_report_id),
  CONSTRAINT fk_incidents_created_by
    FOREIGN KEY (created_by_user_id) REFERENCES users(id)
    ON DELETE RESTRICT
    ON UPDATE CASCADE,
  CONSTRAINT fk_incidents_assigned_to
    FOREIGN KEY (assigned_to_user_id) REFERENCES users(id)
    ON DELETE SET NULL
    ON UPDATE CASCADE,
  CONSTRAINT fk_incidents_segment
    FOREIGN KEY (segment_id) REFERENCES segments(id)
    ON DELETE SET NULL
    ON UPDATE CASCADE,
  CONSTRAINT fk_incidents_shift_report
    FOREIGN KEY (shift_report_id) REFERENCES shift_reports(id)
    ON DELETE SET NULL
    ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

