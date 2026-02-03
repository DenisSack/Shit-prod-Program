-- PostgreSQL schema for shift/ticket tracking app
-- Date: 2026-02-02
-- Notes:
-- - Uses enum types for roles/priority/status/shift.
-- - Stores "captures" as attachment URLs (can be file paths, S3 URLs, etc.).
-- - Activity log supports audit via JSON snapshots.

BEGIN;

-- Extensions (optional)
-- CREATE EXTENSION IF NOT EXISTS pgcrypto; -- for gen_random_uuid()

-- =========================
-- Enums
-- =========================
DO $$ BEGIN
  CREATE TYPE user_role AS ENUM ('member', 'super_admin');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  CREATE TYPE ticket_priority AS ENUM ('high', 'medium', 'low');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  CREATE TYPE ticket_status AS ENUM ('new', 'assigned', 'in_progress', 'resolved');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  CREATE TYPE shift_type AS ENUM ('day', 'night');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  CREATE TYPE attachment_kind AS ENUM ('jira_start', 'zoho_start', 'jira_end', 'zoho_end', 'ticket');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  CREATE TYPE activity_action AS ENUM (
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
  );
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- =========================
-- Core reference: segments
-- =========================
CREATE TABLE IF NOT EXISTS segments (
  id            BIGSERIAL PRIMARY KEY,
  code          TEXT NOT NULL UNIQUE, -- e.g. 'day_team', 'night_team', 'N1', etc.
  label         TEXT NOT NULL,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- =========================
-- Users
-- =========================
CREATE TABLE IF NOT EXISTS users (
  id                      BIGSERIAL PRIMARY KEY,
  full_name               TEXT NOT NULL,
  email                   TEXT NOT NULL UNIQUE,
  role                    user_role NOT NULL DEFAULT 'member',
  segment_id              BIGINT NULL REFERENCES segments(id) ON DELETE SET NULL,

  -- Default working hours (local time). Example night: 20:00–06:00
  default_work_start      TIME NOT NULL DEFAULT '08:00',
  default_work_end        TIME NOT NULL DEFAULT '17:00',

  is_active               BOOLEAN NOT NULL DEFAULT TRUE,
  created_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at              TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_users_segment_id ON users(segment_id);
CREATE INDEX IF NOT EXISTS idx_users_role ON users(role);

-- =========================
-- Tickets / Problems
-- =========================
CREATE TABLE IF NOT EXISTS tickets (
  id                  BIGSERIAL PRIMARY KEY,
  title               TEXT NOT NULL,
  description         TEXT NOT NULL,
  priority            ticket_priority NOT NULL DEFAULT 'medium',
  status              ticket_status NOT NULL DEFAULT 'new',

  created_by_user_id  BIGINT NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
  assigned_to_user_id BIGINT NULL REFERENCES users(id) ON DELETE SET NULL,

  segment_source_id   BIGINT NULL REFERENCES segments(id) ON DELETE SET NULL,
  segment_target_id   BIGINT NULL REFERENCES segments(id) ON DELETE SET NULL,

  created_at          TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT now(),

  -- convenience for SLA queries
  resolved_at         TIMESTAMPTZ NULL
);

CREATE INDEX IF NOT EXISTS idx_tickets_status_priority ON tickets(status, priority);
CREATE INDEX IF NOT EXISTS idx_tickets_assigned_to ON tickets(assigned_to_user_id);
CREATE INDEX IF NOT EXISTS idx_tickets_created_by ON tickets(created_by_user_id);
CREATE INDEX IF NOT EXISTS idx_tickets_created_at ON tickets(created_at);
CREATE INDEX IF NOT EXISTS idx_tickets_segment_source ON tickets(segment_source_id);
CREATE INDEX IF NOT EXISTS idx_tickets_segment_target ON tickets(segment_target_id);

-- Optional: ticket comments / notes
CREATE TABLE IF NOT EXISTS ticket_comments (
  id            BIGSERIAL PRIMARY KEY,
  ticket_id     BIGINT NOT NULL REFERENCES tickets(id) ON DELETE CASCADE,
  user_id       BIGINT NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
  body          TEXT NOT NULL,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_ticket_comments_ticket_id ON ticket_comments(ticket_id);

-- =========================
-- Shift reports (start/end in one record)
-- =========================
CREATE TABLE IF NOT EXISTS shift_reports (
  id                        BIGSERIAL PRIMARY KEY,
  user_id                   BIGINT NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
  shift_date                DATE NOT NULL, -- date of the shift (local)
  shift                     shift_type NOT NULL,

  start_time                TIMESTAMPTZ NULL,
  end_time                  TIMESTAMPTZ NULL,

  jira_tickets_start_count  INTEGER NULL,
  zoho_tickets_start_count  INTEGER NULL,
  jira_tickets_end_count    INTEGER NULL,
  zoho_tickets_end_count    INTEGER NULL,

  incidents_in_progress     TEXT NULL,
  incidents_resolved        TEXT NULL,
  comments                  TEXT NULL,

  created_at                TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at                TIMESTAMPTZ NOT NULL DEFAULT now(),

  CONSTRAINT uq_shift_reports_user_date_shift UNIQUE (user_id, shift_date, shift)
);

CREATE INDEX IF NOT EXISTS idx_shift_reports_user_date ON shift_reports(user_id, shift_date);
CREATE INDEX IF NOT EXISTS idx_shift_reports_shift_date ON shift_reports(shift, shift_date);
CREATE INDEX IF NOT EXISTS idx_shift_reports_end_time ON shift_reports(end_time);

-- Attachments for shift reports (captures/links/images)
CREATE TABLE IF NOT EXISTS attachments (
  id              BIGSERIAL PRIMARY KEY,
  kind            attachment_kind NOT NULL,

  -- Either attach to a shift report or a ticket
  shift_report_id BIGINT NULL REFERENCES shift_reports(id) ON DELETE CASCADE,
  ticket_id       BIGINT NULL REFERENCES tickets(id) ON DELETE CASCADE,

  url             TEXT NOT NULL,
  file_name       TEXT NULL,
  mime_type       TEXT NULL,
  notes           TEXT NULL,

  created_by      BIGINT NULL REFERENCES users(id) ON DELETE SET NULL,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),

  CONSTRAINT ck_attachments_owner CHECK (
    (shift_report_id IS NOT NULL AND ticket_id IS NULL) OR
    (shift_report_id IS NULL AND ticket_id IS NOT NULL)
  )
);

CREATE INDEX IF NOT EXISTS idx_attachments_shift_report_id ON attachments(shift_report_id);
CREATE INDEX IF NOT EXISTS idx_attachments_ticket_id ON attachments(ticket_id);
CREATE INDEX IF NOT EXISTS idx_attachments_kind ON attachments(kind);

-- =========================
-- Activity logs (audit trail)
-- =========================
CREATE TABLE IF NOT EXISTS activity_logs (
  id            BIGSERIAL PRIMARY KEY,
  actor_user_id BIGINT NULL REFERENCES users(id) ON DELETE SET NULL,
  action        activity_action NOT NULL,

  entity_type   TEXT NOT NULL, -- 'ticket', 'shift_report', 'user', 'attachment'
  entity_id     TEXT NOT NULL, -- store as text to support future UUID migration

  message       TEXT NULL,

  before_json   JSONB NULL,
  after_json    JSONB NULL,

  ip_address    TEXT NULL,
  user_agent    TEXT NULL,

  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_activity_logs_entity ON activity_logs(entity_type, entity_id);
CREATE INDEX IF NOT EXISTS idx_activity_logs_actor ON activity_logs(actor_user_id);
CREATE INDEX IF NOT EXISTS idx_activity_logs_created_at ON activity_logs(created_at);

-- =========================
-- Helper view: tickets needing attention (>24h unassigned/unresolved)
-- =========================
CREATE OR REPLACE VIEW v_tickets_unassigned_over_24h AS
SELECT
  t.*,
  (now() - t.created_at) AS age
FROM tickets t
WHERE
  t.assigned_to_user_id IS NULL
  AND t.status <> 'resolved'
  AND t.created_at < now() - interval '24 hours';

COMMIT;

