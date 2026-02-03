# Shift & Tickets — Modèle de données

Ce dépôt contient une proposition de **modèle relationnel PostgreSQL** pour :
- Utilisateurs (membres + super admins) + segments (jour/nuit, équipes…)
- Tickets / problèmes (priorité, statut, assignation, segments source/cible)
- Rapports de shift (début/fin, compteurs Jira/Zoho, incidents, commentaires)
- Pièces jointes (captures/liens/images) pour shifts et tickets
- Logs d’activité (audit trail “qui a fait quoi”)

## Fichiers
- `schema.sql` : DDL PostgreSQL (tables, enums, index, view)
- `schema.mysql.sql` : DDL MySQL 8+ (tables, ENUM colonnes, index, view)

## Tables principales (résumé)

### `users`
- `full_name`, `email`, `role` (`member` / `super_admin`)
- `segment_id` (FK vers `segments`)
- `default_work_start` / `default_work_end` (heures de travail par défaut)

### `tickets`
- `title`, `description`
- `priority` (`high` / `medium` / `low`)
- `status` (`new` / `assigned` / `in_progress` / `resolved`)
- `created_by_user_id`, `assigned_to_user_id`
- `segment_source_id`, `segment_target_id`
- `resolved_at`

### `shift_reports`
Un enregistrement unique par `(user_id, shift_date, shift)` (contrainte `UNIQUE`).
- `start_time`, `end_time`
- compteurs Jira/Zoho début/fin
- `incidents_in_progress`, `incidents_resolved`, `comments`

### `attachments`
Pièces jointes **soit** pour un shift **soit** pour un ticket (contrainte `CHECK`).
- `kind` : `jira_start`, `zoho_start`, `jira_end`, `zoho_end`, `ticket`
- `url` (+ meta optionnelles: `file_name`, `mime_type`)

### `activity_logs`
Audit générique :
- `actor_user_id`, `action`, `entity_type`, `entity_id`
- `before_json`, `after_json`

## Alertes “> 24h”
La vue `v_tickets_unassigned_over_24h` expose les tickets :
- non assignés
- non résolus
- créés il y a plus de 24h

## Exécution (PostgreSQL)
Dans `psql` :

```sql
\i schema.sql
```

## Exécution (MySQL 8+)
Dans `mysql` (après avoir fait `USE ta_base;`) :

```sql
SOURCE schema.mysql.sql;
```

Puis (optionnel) données de démo :

```sql
SOURCE seed.sql;
```

## Migration (auth + incidents)
Après avoir déjà créé les tables, exécute aussi :

```sql
SOURCE migration_20260203_auth_incidents.sql;
```

## Credentials démo (si tu utilises seed.sql)
Après la migration (auth), exécute `seed.sql`, puis initialise les mots de passe :

```bash
python init_credentials.py
```

Credentials:
- **admin / Admin@123**
- **night / Night@123**
- **day / Day@123**

## Interface graphique (Flask + Bootstrap)
### Installation
Dans PowerShell, depuis ce dossier :

```bash
python -m venv .venv
.\\.venv\\Scripts\\activate
pip install -r requirements.txt
copy .env.example .env
```

Si `venv` échoue (souvent avec Python “Windows Store”), tu peux installer sans venv :

```bash
python -m pip install --user -r requirements.txt
copy .env.example .env
```

### Lancer
Assure-toi que MySQL est lancé et que tu as exécuté `schema.mysql.sql` (+ `seed.sql`).

```bash
python app.py
```

Ouvre ensuite `http://127.0.0.1:5000` et connecte-toi (MVP: sélection d’utilisateur).

