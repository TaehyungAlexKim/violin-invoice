# Operations Runbook

## Shared trusted-operator workspace

- Enroll the invited project owner/admin first, then add the teacher when that account exists; only trusted operators belong in `public.app_operators`.
- Give both rows the same `workspace_owner_id`, choosing one trusted operator's Auth UID as the canonical owner.
- Both accounts may read/write the same settings, students, lessons, draft invoices, and immutable PDF snapshots.
- Do not add a student or parent account to `app_operators`; the application has no student login.
- Before production changes, verify the two rows and helper result:
  ```sql
  select user_id, workspace_owner_id from public.app_operators order by user_id;
  ```
- An unrelated Auth UID, or an operator with only AAL1, must return no application rows and cannot call `finalize_invoice`.

## Deployment

Pages must use Source **GitHub Actions**. Public repository Pages are the clearest zero-cost path; private repositories may consume Actions allowance.

## Supabase inactivity

Free projects pause after about a week of low database activity (the project was paused once, in
December 2026) or on quota conditions. A paused project can be restored from the dashboard.

Prevention runs on the operator's home server:

- Four times a day, the least-privilege `keepalive` database role (migration
  `202612060009_keepalive_role.sql`) updates the single row in `ops.heartbeat` and reads the database
  size. The same run sends one REST request with the publishable key; `401` is the expected answer
  because `anon` has no table access.
- `keepalive` cannot read or call anything in `public` or `auth` (`supabase/tests/keepalive.sql`).
  The `ops` schema is not exposed through the Data API. The role password is set only on production,
  outside this public repository.
- A failure raises a push notification, and an uptime monitor flags a missed run. The database size
  is checked against the 500 MB Free limit.

Still read the Supabase warning emails: they are the last safety net if the home server is down for
a week. Keep account recovery codes, email recovery, and the backup decryption key separately.

## Database migrations

Since 2026-12-06 the production database has a Supabase CLI migration history
(`supabase_migrations.schema_migrations`). Change the schema only through a migration in a pull request.
After merge, apply it with `npx supabase db push --remote=<db-url>`, running `--dry-run` first. Do
not edit the schema in the SQL Editor, or the history no longer matches the database.

The `supabase` CI job uploads `schema-from-migrations.sql` (schema only). Compare it with a production
`pg_dump --schema-only -n public` to detect drift.

## Auth email templates

Set Confirmation, Magic Link, and Recovery subject/body/footer text to English. For implicit recovery,
verify callbacks return to the exact Pages base URL (for example
`https://<account>.github.io/violin-invoice/`) rather than a URL containing `#/reset-password`.

### Password invite/recovery operations

1. Invite or recover only an enrolled operator account.
2. Supabase sends an English email that opens `https://<account>.github.io/violin-invoice/` with an
   implicit recovery token in the fragment. The app parses that token before protected routing and
   moves the `PASSWORD_RECOVERY` session to `/reset-password`.
3. The operator chooses a password of at least 6 characters and confirms it; the app signs out the temporary recovery session after a successful update.
4. Do not create or send a separate app password: this agent does not generate temporary passwords.
5. If the reset page says a recovery link is absent or expired, use **Send reset email** or **Forgot password?** on the login screen.
6. The next sign-in still requires MFA. A first-time operator scans the TOTP QR code or enters the manual secret, verifies the six-digit code, and stores authenticator recovery information securely. Later logins require the authenticator code.

If an operator signs out, the app removes the Supabase session with local scope. If removal fails, it
shows an error, retains the current screen/session, and does not claim success. A 429 reset response
means the operator must wait a few minutes before requesting another email.

## Finalized periods and drafts

- Database trigger enforcement rejects a new lesson, date move, or student move into any finalized
  invoice period for the same workspace owner and student. This is independent of the UI and is in
  migration `202611230005_lesson_period_and_draft_delete.sql`.
- Finalized lessons and invoices remain immutable. Finalization can still claim eligible unlocked
  lessons during its existing transaction.
- Draft invoices can be deleted. Finalized invoice deletion and all finalized mutations remain
  rejected with `Finalized invoices are immutable.`

The password-recovery session and password by themselves never authorize application data. The app re-checks AAL2 before looking up `app_operators`, and database helpers require an AAL2 JWT for every protected table and `finalize_invoice`. No `service_role` key is used; enabling TOTP in the Supabase Auth dashboard is a separate production setting.

## Rollback

Revert the GitHub commit and redeploy Pages. Review database migrations explicitly; never rewrite finalized invoice snapshots.
