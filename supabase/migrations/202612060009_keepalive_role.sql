-- Keepalive heartbeat for the Supabase Free inactivity pause.
--
-- A NAS systemd timer connects through the Session pooler as `keepalive`
-- several times a day and updates ops.heartbeat. The role can read and update
-- that one row and nothing else: no customer table, no auth schema, no
-- application function. The `ops` schema is not in the PostgREST exposed
-- schemas, so the browser API path cannot reach it either.
--
-- The role is created WITHOUT a password. The password is set outside version
-- control (this repository is public) on the production database only:
--   alter role keepalive password '<generated on the NAS>';

create schema if not exists ops;
revoke all on schema ops from public;
revoke all on schema ops from anon, authenticated;

create table if not exists ops.heartbeat (
  id smallint primary key default 1 check (id = 1),
  last_seen timestamptz not null default now(),
  source text not null default 'init' check (char_length(source) <= 40),
  beats bigint not null default 0
);
insert into ops.heartbeat(id) values (1) on conflict (id) do nothing;
revoke all on table ops.heartbeat from public, anon, authenticated;

do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'keepalive') then
    create role keepalive login noinherit nocreatedb nocreaterole noreplication connection limit 2;
  else
    alter role keepalive login noinherit nocreatedb nocreaterole noreplication connection limit 2;
  end if;
end
$$;

alter role keepalive set statement_timeout = '10s';
alter role keepalive set search_path = '';

grant usage on schema ops to keepalive;
grant select, update (last_seen, source, beats) on table ops.heartbeat to keepalive;

-- No grants on public or auth. Customer tables are granted only to
-- authenticated (and revoked from anon), and finalize_invoice/app helpers are
-- revoked from PUBLIC, so keepalive cannot read or call them.
-- supabase/tests/keepalive.sql asserts this.
