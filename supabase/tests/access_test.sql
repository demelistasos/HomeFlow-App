-- Ποιος βλέπει και αλλάζει τι (supabase test db). Μόνο ψεύτικα στοιχεία, όλα αναιρούνται στο τέλος.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-00000000000a', 'admin@example.com'), ('00000000-0000-0000-0000-00000000000b', 'all@example.com'),
  ('00000000-0000-0000-0000-00000000000c', 'own@example.com'), ('00000000-0000-0000-0000-00000000000d', 'stranger@example.com');
create function pg_temp.be(x text) returns void language sql as
$$ select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-00000000000' || x, 'role', 'authenticated')::text, true) $$;
create temp table t (k text primary key, v text);
grant all on t to authenticated;
set local role authenticated;

-- admin: οικογένεια και προσκλήσεις
select pg_temp.be('a');
insert into t select 'h', public.create_household('Οικογένεια', 'Μπαμπάς');
select throws_ok($$ select public.create_household('Δεύτερη', 'Μπαμπάς') $$, 'already_member');
insert into t select 'all', public.create_invite('all');
insert into t select 'own', public.create_invite('own');
select matches((select v from t where k = 'all'), '^[A-HJKMNP-Z2-9]{10}$', 'κωδικός χωρίς γράμματα που μπερδεύονται');
select throws_ok($$ select code_hash from public.invites $$, '42501');

-- είσοδος με κωδικό: μία φορά, όπως κι αν γραφτεί
select pg_temp.be('b');
select throws_ok($$ select public.create_invite('all') $$, 'not_admin');
select throws_ok($$ select public.join_household('AAAAAAAAAA', 'Χ') $$, 'bad_code');
select is(public.join_household((select lower(substr(v, 1, 5) || '-' || substr(v, 6)) from t where k = 'all'), 'Μαρία')::text, (select v from t where k = 'h'));
select pg_temp.be('c');
select throws_ok($$ select public.join_household((select v from t where k = 'all'), 'Χ') $$, 'bad_code');
select lives_ok($$ select public.join_household((select v from t where k = 'own'), 'Γιώργος') $$);

-- όλοι προσθέτουν
select pg_temp.be('a');
insert into public.records (household_id, key, data) select v::uuid, x, '{"amount": 1}' from t, unnest(array['transactions/a', 'categories/c', 'accounts/x']) x where k = 'h';
select pg_temp.be('b');
insert into public.records (household_id, key, data) select v::uuid, 'transactions/b', '{"amount": 2}' from t where k = 'h';
select pg_temp.be('c');
insert into public.records (household_id, key, data) select v::uuid, 'transactions/c', '{"amount": 3}' from t where k = 'h';
select throws_ok($$ insert into public.records (household_id, key, data) select v::uuid, 'settings/pin', '{}' from t where k = 'h' $$, '23514');
select throws_ok($$ insert into public.records (household_id, key, data, created_by) select v::uuid, 'transactions/z', '{}', '00000000-0000-0000-0000-00000000000a' from t where k = 'h' $$, '42501');

-- τι βλέπει ο καθένας
select results_eq($$ select key from public.records order by 1 $$, array['categories/c', 'transactions/c'], 'μόνο τα δικά του και οι κατηγορίες');
select results_eq($$ select key from public.history order by 1 $$, array['categories/c', 'transactions/c'], 'και στο ιστορικό');
select pg_temp.be('b');
select is((select count(*)::int from public.records), 5, 'μέλος που βλέπει όλα');
select pg_temp.be('d');
select is((select count(*)::int from public.records) + (select count(*)::int from public.members) + (select count(*)::int from public.households) + (select count(*)::int from public.history) + (select count(*)::int from public.invites), 0, 'ξένος: τίποτα');
select throws_ok($$ insert into public.records (household_id, key, data) select v::uuid, 'transactions/d', '{}' from t where k = 'h' $$, '42501');

-- αλλαγές
select pg_temp.be('b');
update public.records set data = '{"amount": 99}' where key = 'transactions/a';
select is((select data->>'amount' from public.records where key = 'transactions/a'), '1', 'δεν αλλάζει ξένη εγγραφή');
select throws_ok($$ delete from public.records $$, '42501');
select throws_ok($$ update public.members set role = 'admin' $$, '42501');
update public.members set access = 'all';
select is((select access from public.members where name = 'Γιώργος'), 'own', 'μέλος δεν δίνει δικαιώματα');
delete from public.members where name = 'Γιώργος';
select is((select count(*)::int from public.members), 3, 'μέλος δεν αφαιρεί άλλο');
select pg_temp.be('a');
update public.records set data = '{"amount": 5}' where key = 'transactions/c';
update public.records set data = '{"amount": 5}' where key = 'transactions/c';
update public.records set deleted = true where key = 'transactions/c';
select results_eq($$ select kind, before->>'amount', after->>'amount', user_name from public.history where key = 'transactions/c' order by id $$,
  $$ values ('add', null, '3', 'Γιώργος'), ('edit', '3', '5', 'Μπαμπάς'), ('remove', '5', null, 'Μπαμπάς') $$, 'ιστορικό με πριν και μετά, χωρίς διπλές');
select throws_ok($$ update public.history set user_name = 'Άλλος' $$, '42501');
select throws_ok($$ delete from public.history $$, '42501');
select throws_ok($$ insert into public.history (household_id, key, kind, user_name) select v::uuid, 'x/y', 'add', 'Ψ' from t where k = 'h' $$, '42501');
delete from public.members where role = 'admin';
select is((select count(*)::int from public.members where role = 'admin'), 1, 'ο admin δεν φεύγει');

-- ο admin αλλάζει τι βλέπει, και αφαιρεί μέλος
update public.members set access = 'all' where name = 'Γιώργος';
select pg_temp.be('c');
select is((select count(*)::int from public.records), 5, 'τώρα τα βλέπει όλα');
select pg_temp.be('a');
delete from public.members where name = 'Γιώργος';
select pg_temp.be('c');
select is((select count(*)::int from public.records), 0, 'αφού αφαιρέθηκε, τίποτα');

-- διαγραφή λογαριασμού: οι εγγραφές και το όνομα στο ιστορικό μένουν
reset role;
select set_config('request.jwt.claims', '', true);
delete from auth.users where email = 'all@example.com';
select is((select count(*)::int from public.records where key = 'transactions/b' and created_by is null), 1);
select is((select user_name from public.history where key = 'transactions/b'), 'Μαρία');

-- χωρίς σύνδεση
set local role anon;
select throws_ok($$ select * from public.records $$, '42501');
select throws_ok($$ select public.create_household('x', 'y') $$, '42501');
reset role;
select * from finish();
rollback;
