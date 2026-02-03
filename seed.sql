-- Minimal seed data for MySQL
-- Run after schema.mysql.sql

INSERT INTO segments (code, label) VALUES
  ('day_team', 'Équipe Jour'),
  ('night_team', 'Équipe Nuit')
ON DUPLICATE KEY UPDATE label = VALUES(label);

-- Demo users (change emails as needed)
INSERT INTO users (full_name, email, role, segment_id, default_work_start, default_work_end)
SELECT 'Super Admin', 'admin@example.com', 'super_admin', NULL, '08:00:00', '17:00:00'
WHERE NOT EXISTS (SELECT 1 FROM users WHERE email='admin@example.com');

INSERT INTO users (full_name, email, role, segment_id, default_work_start, default_work_end)
SELECT 'Membre Nuit', 'night@example.com', 'member',
       (SELECT id FROM segments WHERE code='night_team' LIMIT 1),
       '20:00:00', '06:00:00'
WHERE NOT EXISTS (SELECT 1 FROM users WHERE email='night@example.com');

INSERT INTO users (full_name, email, role, segment_id, default_work_start, default_work_end)
SELECT 'Membre Jour', 'day@example.com', 'member',
       (SELECT id FROM segments WHERE code='day_team' LIMIT 1),
       '08:00:00', '17:00:00'
WHERE NOT EXISTS (SELECT 1 FROM users WHERE email='day@example.com');

-- Optional: set demo usernames (passwords are set by init_credentials.py)
UPDATE users SET username='admin' WHERE email='admin@example.com' AND (username IS NULL OR username='');
UPDATE users SET username='night' WHERE email='night@example.com' AND (username IS NULL OR username='');
UPDATE users SET username='day'   WHERE email='day@example.com'   AND (username IS NULL OR username='');

