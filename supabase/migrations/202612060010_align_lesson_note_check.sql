-- Production was created before `initial.sql` gained an inline note check, so
-- only fresh databases have the duplicate `lessons_note_check`. The same rule
-- remains enforced by `lessons_note_max_length` (migration 0008). Dropping the
-- duplicate makes fresh builds match production; on production this is a no-op.
alter table public.lessons drop constraint if exists lessons_note_check;
