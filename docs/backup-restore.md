# Backup and Restore

Supabase Free has no automatic backups. A scheduled job on the operator's always-on home server
(private operations repository, not this one) takes the backup daily.

## Daily backup (automated)

- 23:50 America/Vancouver, `pg_dump -Fc` of the `public`, `auth` and `supabase_migrations` schemas.
  `auth` is required: every application table references `auth.users`.
- The client is a pinned `postgres` image of the same major version as the server (PostgreSQL 17).
  Upgrade it when Supabase upgrades the server major version.
- The connection uses the Session pooler with `sslmode=verify-full` and the Supabase root CA.
- The dump is streamed straight into `age` encryption. Plaintext never touches disk.
  The decryption key is kept separately from the server.
- Retention: 7 daily, 8 weekly and 12 monthly generations on the server's RAID, copied off-site
  to encrypted cloud storage every night.
- Each run records per-table row counts (no customer data) and alerts when finalized-invoice data
  shrinks or another table drops sharply, so an empty or damaged dump is noticed.
- Failure raises a push notification; a missed run is caught by an external-to-the-job uptime monitor.

The dump contains password hashes and TOTP secrets. Never store dumps, decrypted files or customer
exports in this repository, GitHub Pages or Supabase Storage. `.gitignore` blocks `*.dump`, `*.age`
and `backups/`.

## Restore

1. Prepare the target project. For a new project, repeat `supabase-setup.md` steps 1–3 and 7–8
   (Site URL and redirects, TOTP, English email templates, self-signup off). Auth settings and API
   keys are **not** in the dump.
2. Apply the schema with the CLI: `npx supabase db push --remote=<target-db-url>`.
3. Load data only, skipping `auth.schema_migrations` and `supabase_migrations` rows, in a session with
   `set session_replication_role = replica` so the finalized-invoice immutability triggers do not
   block the restore.
4. Check the two `app_operators` rows, operator sign-in and TOTP. If an existing TOTP factor does not
   verify on a new project, delete the factor and enroll again.
5. Compare row counts with that day's recorded counts. For a new project, replace the GitHub
   Variables `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY` and redeploy Pages.

Each backup is confirmed to decrypt and list as a valid archive (`pg_restore -l`) when the process is
set up or changed. A full restore drill into a separate project is done on demand, not on a schedule.

PDF files and customer exports must not be stored in Supabase Storage or this repository.
