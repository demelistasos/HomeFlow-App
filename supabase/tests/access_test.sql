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
-- όπως στέλνει η εφαρμογή: κλειδί και περιεχόμενο (null για διαγραφή)
create function pg_temp.push(k text, d jsonb, is_new boolean default false) returns text language sql as
$$ select coalesce(public.push_records((select v::uuid from t where t.k = 'h'), jsonb_build_array(jsonb_build_object('key', k, 'data', d, 'new', is_new)))->0->>'why', 'ok') $$;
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
select is(pg_temp.push(x, '{"amount": 1}'), 'ok') from unnest(array['transactions/a', 'categories/c', 'accounts/x']) x;
select pg_temp.be('b');
select is(pg_temp.push('transactions/b', '{"amount": 2}'), 'ok');
select pg_temp.be('c');
select is(pg_temp.push('transactions/c', '{"amount": 3}'), 'ok');
select is(pg_temp.push('settings/pin', '{}'), 'invalid', 'το PIN δεν φεύγει ποτέ');
select throws_ok($$ insert into public.records (household_id, key, data) select v::uuid, 'transactions/y', '{}' from t where k = 'h' $$, '42501', null, 'μόνο με το push_records');
select throws_ok($$ update public.records set data = '{}' $$, '42501');
select throws_ok($$ insert into public.records (household_id, key, data, created_by) select v::uuid, 'transactions/z', '{}', '00000000-0000-0000-0000-00000000000a' from t where k = 'h' $$, '42501');

-- τι βλέπει ο καθένας
select results_eq($$ select key from public.records order by 1 $$, array['categories/c', 'transactions/c'], 'μόνο τα δικά του και οι κατηγορίες');
select results_eq($$ select key from public.history order by 1 $$, array['categories/c', 'transactions/c'], 'και στο ιστορικό');
select pg_temp.be('b');
select is((select count(*)::int from public.records), 5, 'μέλος που βλέπει όλα');
select pg_temp.be('d');
select is((select count(*)::int from public.records) + (select count(*)::int from public.members) + (select count(*)::int from public.households) + (select count(*)::int from public.history) + (select count(*)::int from public.invites), 0, 'ξένος: τίποτα');
select throws_ok($$ select pg_temp.push('transactions/d', '{}') $$, 'not_member');

-- αλλαγές
select pg_temp.be('b');
select is(pg_temp.push('transactions/a', '{"amount": 99}'), 'forbidden');
select is(pg_temp.push('transactions/a', null), 'forbidden');
select is((select data->>'amount' from public.records where key = 'transactions/a'), '1', 'δεν αλλάζει ξένη εγγραφή');
select throws_ok($$ delete from public.records $$, '42501');
select throws_ok($$ update public.members set role = 'admin' $$, '42501');
update public.members set access = 'all';
select is((select access from public.members where name = 'Γιώργος'), 'own', 'μέλος δεν δίνει δικαιώματα');
delete from public.members where name = 'Γιώργος';
select is((select count(*)::int from public.members), 3, 'μέλος δεν αφαιρεί άλλο');
select pg_temp.be('a');
select is(pg_temp.push('transactions/c', d), 'ok') from unnest(array['{"amount": 5}', '{"amount": 5.0}', null]::jsonb[]) d;
select results_eq($$ select kind, before->>'amount', after->>'amount', user_name from public.history where key = 'transactions/c' order by id $$,
  $$ values ('add', null, '3', 'Γιώργος'), ('edit', '3', '5', 'Μπαμπάς'), ('remove', '5', null, 'Μπαμπάς') $$, 'ιστορικό με πριν και μετά, χωρίς διπλές');
select throws_ok($$ update public.history set user_name = 'Άλλος' $$, '42501');
select throws_ok($$ delete from public.history $$, '42501');
select throws_ok($$ insert into public.history (household_id, key, kind, user_name) select v::uuid, 'x/y', 'add', 'Ψ' from t where k = 'h' $$, '42501');
delete from public.members where role = 'admin';
select is((select count(*)::int from public.members where role = 'admin'), 1, 'ο admin δεν φεύγει');

-- πάγιο του admin: η κίνηση του μήνα βγαίνει μόνη της σε κάθε συσκευή, μπαίνει μία φορά
select is(pg_temp.push('recurring/r1', '{"id": "r1"}'), 'ok');
create function pg_temp.auto(paid boolean, amount int, r text default 'r1') returns jsonb language sql as
$$ select jsonb_build_object('id', 'g_' || r || '_2026-12', 'recurringId', r, 'source', 'recurring', 'planned', not paid, 'amount', amount) $$;
select pg_temp.be('b');
select is(pg_temp.push('transactions/g_r1_2026-12', pg_temp.auto(false, 30), true), 'ok');
select pg_temp.be('a');
select is(pg_temp.push('transactions/g_r1_2026-12', pg_temp.auto(false, 40), true), 'kept', 'δεύτερη συσκευή: μένει η πρώτη');
select results_eq($$ select created_by, owner from public.records where key = 'transactions/g_r1_2026-12' $$, $$ values (null::uuid, '00000000-0000-0000-0000-00000000000a'::uuid) $$, 'δεν την πέρασε κανείς, ανήκει σε όποιον έχει το πάγιο');
select is((select origin from public.history where key = 'transactions/g_r1_2026-12'), 'auto');
select pg_temp.be('b');
select is(pg_temp.push('transactions/g_r1_2026-12', null), 'forbidden', 'δεν τη σβήνει όποιος δεν έχει το πάγιο');
select is(pg_temp.push('transactions/g_r1_2026-12', pg_temp.auto(true, 31)), 'ok', 'αλλά πατάει «Έγινε»');
select is(pg_temp.push('transactions/g_r1_2026-12', pg_temp.auto(false, 30)), 'ok', 'και το παίρνει πίσω');
select is(pg_temp.push('transactions/g_r1_2026-12', pg_temp.auto(true, 31)), 'ok');
select pg_temp.be('a');
select is(pg_temp.push('transactions/g_r1_2026-12', pg_temp.auto(true, 32)), 'ok');
select pg_temp.be('b');
select is(pg_temp.push('transactions/g_r1_2026-12', pg_temp.auto(true, 33)), 'forbidden', 'πληρωμένη από άλλον: δεν αλλάζει');
select pg_temp.be('a');
select is(pg_temp.push('transactions/g_r1_2026-12', null), 'ok');
select pg_temp.be('b');
select is(pg_temp.push('transactions/g_r1_2026-12', pg_temp.auto(false, 30), true), 'kept', 'σβησμένη: παλιά συσκευή δεν την ξαναφέρνει');
select is(pg_temp.push('transactions/g_r1_2026-12', pg_temp.auto(false, 30)), 'ok', 'η αναίρεση την επαναφέρει');
-- όποιος βλέπει μόνο τα δικά του, δεν βγάζει κινήσεις από πάγιο που δεν βλέπει
select pg_temp.be('c');
select is(pg_temp.push('transactions/g_r1_2027-01', pg_temp.auto(false, 30), true), 'ok');
select is((select created_by from public.records where key = 'transactions/g_r1_2027-01'), '00000000-0000-0000-0000-00000000000c'::uuid, 'γράφεται ως δική του');

-- μέσα σε εγγραφή άλλου
select is(pg_temp.push('accounts/x/moves/m1', '{"id": "m1"}'), 'forbidden', 'δεν μπαίνει σε λογαριασμό που δεν βλέπει');
select is(pg_temp.push('field/-/waterings/w1', '{"id": "w1"}'), 'ok');
select is(pg_temp.push('accounts/y', '{"id": "y"}'), 'ok');
select pg_temp.be('a');
select is(pg_temp.push('accounts/y/moves/m2', '{"id": "m2"}'), 'ok');
select pg_temp.be('c');
select is((select count(*)::int from public.records where key = 'accounts/y/moves/m2'), 1, 'βλέπει ό,τι μπήκε στον δικό του λογαριασμό');
select is(pg_temp.push('accounts/y/moves/m2', null), 'ok', 'και το αλλάζει');
select is((select count(*)::int from public.records where key like 'recurring/%' or key = 'accounts/x'), 0, 'τα ξένα μένουν κρυφά');

-- πρώτη αποστολή, και η σειρά των rev
select throws_ok($$ select public.push_records((select v::uuid from t where k = 'h'), '[]', true) $$, 'not_admin');
select pg_temp.be('a');
select is(public.push_records((select v::uuid from t where k = 'h'), '[{"key": "notes/n2", "data": {"id": "n2"}}, {"key": "notes/n1", "data": {"id": "n1"}}]', true), '[]'::jsonb);
select is((select string_agg(origin, ',') from public.history where key like 'notes/%'), 'import,import');
select is(pg_temp.push('notes/n1', '{"id": "n1", "text": "x"}'), 'ok');
select is((select origin from public.history where key = 'notes/n1' order by id desc limit 1), 'user');
select ok((select rev from public.records where key = 'notes/n1') > (select max(rev) from public.records where key <> 'notes/n1'), 'το rev μεγαλώνει σε κάθε αλλαγή');
select throws_ok($$ select public.push_records(gen_random_uuid(), '[]') $$, 'not_member');

-- ο admin αλλάζει τι βλέπει, και αφαιρεί μέλος
update public.members set access = 'all' where name = 'Γιώργος';
select pg_temp.be('c');
select is((select count(*)::int from public.records where key in ('recurring/r1', 'accounts/x', 'transactions/a')), 3, 'τώρα τα βλέπει όλα');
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
select throws_ok($$ select public.push_records(gen_random_uuid(), '[]') $$, '42501');
reset role;
select * from finish();
rollback;
