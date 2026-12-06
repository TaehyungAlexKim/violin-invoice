begin;
create extension if not exists pgtap;
select plan(12);

select is(
  (select row(rolsuper, rolbypassrls, rolcreaterole, rolcreatedb, rolreplication, rolcanlogin)::text
     from pg_roles where rolname = 'keepalive'),
  '(f,f,f,f,f,t)',
  'keepalive is a plain login role');
select is((select count(*)::int from ops.heartbeat), 1, 'heartbeat has exactly one row');

-- The test runner is not necessarily a superuser; borrow SET membership for
-- this transaction only (rolled back at the end).
grant keepalive to current_user with inherit false, set true;
-- pgTAP's own functions must be callable while acting as keepalive.
do $$
begin
  execute format('grant usage on schema %I to keepalive',
    (select extnamespace::regnamespace::text from pg_extension where extname = 'pgtap'));
end
$$;
set local role keepalive;

select lives_ok(
  $$update ops.heartbeat set last_seen = now(), source = 'test', beats = beats + 1 where id = 1$$,
  'keepalive can update the heartbeat');
select is((select source from ops.heartbeat where id = 1), 'test', 'keepalive can read the heartbeat');
select throws_ok($$insert into ops.heartbeat(id) values (2)$$,
  '42501', null, 'keepalive cannot insert heartbeat rows');
select throws_ok($$delete from ops.heartbeat$$,
  '42501', null, 'keepalive cannot delete the heartbeat');
select throws_ok($$select * from public.students$$,
  '42501', null, 'keepalive cannot read students');
select throws_ok($$select * from public.app_operators$$,
  '42501', null, 'keepalive cannot read app_operators');
select throws_ok($$select * from auth.users$$,
  '42501', null, 'keepalive cannot read auth.users');
select throws_ok($$select public.finalize_invoice(gen_random_uuid(), current_date, current_date)$$,
  '42501', null, 'keepalive cannot call finalize_invoice');

reset role;
set local role anon;
select throws_ok($$select * from ops.heartbeat$$,
  '42501', null, 'anon cannot reach the ops schema');

reset role;
set local role authenticated;
select throws_ok($$select * from ops.heartbeat$$,
  '42501', null, 'authenticated cannot reach the ops schema');

select * from finish();
rollback;
