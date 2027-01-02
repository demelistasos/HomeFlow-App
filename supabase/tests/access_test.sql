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
create function pg_temp.pulled() returns setof text language sql as $$ select key from public.pull_records((select v::uuid from t where t.k = 'h'), 0) order by key $$;
select results_eq($$ select key from public.records order by 1 $$, array['transactions/c'], 'απευθείας μόνο τα δικά του');
select results_eq($$ select * from pg_temp.pulled() $$, array['categories/c', 'transactions/c'], 'και από τα κοινά οι κατηγορίες');
select results_eq($$ select key from public.history order by 1 $$, array['transactions/c'], 'και στο ιστορικό');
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

-- λογαριασμοί που ανοίγει ο admin σε μέλος που δεν βλέπει όλα
select pg_temp.be('c');
select throws_ok($$ insert into public.member_views (household_id, user_id, accounts) select v::uuid, '00000000-0000-0000-0000-00000000000c', '{big}' from t where k = 'h' $$, '42501', null, 'δεν τους ανοίγει μόνος του');
select pg_temp.be('b');
select throws_ok($$ insert into public.member_views (household_id, user_id, accounts) select v::uuid, '00000000-0000-0000-0000-00000000000c', '{big}' from t where k = 'h' $$, '42501');
select pg_temp.be('a');
select throws_ok($$ insert into public.member_views (household_id, user_id) select v::uuid, '00000000-0000-0000-0000-00000000000d' from t where k = 'h' $$, '23503', null, 'μόνο σε μέλος');
insert into public.member_views (household_id, user_id, accounts, person) select v::uuid, '00000000-0000-0000-0000-00000000000c', '{pocket}', 'Γιώργος' from t where k = 'h';
select is(pg_temp.push(k, d), 'ok') from (values
  ('accounts/pocket', '{"id": "pocket", "name": "Χαρτζιλίκι", "bank": "Χ", "owner": "Μπαμπάς", "maturity": "2027-01-01", "iban": "GR1"}'::jsonb),
  ('accounts/pocket/history/2026-12-01', '{"date": "2026-12-01", "balance": 5000}'),
  ('accounts/pocket/moves/in1', '{"id": "in1", "amount": 50, "person": "Γιώργος", "text": "Από Κρυφός λογαριασμός", "pair": "p1"}'),
  ('accounts/pocket/moves/in2', '{"id": "in2", "amount": 20, "person": "Γιώργος", "text": "Χρόνια πολλά"}'),
  ('accounts/pocket/moves/in3', '{"id": "in3", "amount": 900, "text": "δικά μου"}'),
  ('accounts/big', '{"id": "big", "name": "Κρυφός"}'),
  ('accounts/big/moves/b1', '{"id": "b1", "amount": 7, "person": "Γιώργος"}'),
  ('categories/b', '{"id": "b", "name": "Σούπερ", "budget": 6000}'),
  ('transactions/v1', '{"amount": 11, "accountId": "pocket", "person": "Γιώργος"}'),
  ('transactions/v2', '{"amount": 12, "accountId": "pocket", "person": "Μπαμπάς"}'),
  ('transactions/v3', '{"amount": 13, "accountId": "pocket"}'),
  ('transactions/v4', '{"amount": 14, "accountId": "big", "person": "Γιώργος"}'),
  ('transactions/v5', '{"amount": 15, "accountId": "pocket", "person": "Γιώργος", "planned": true}')) x(k, d);
select pg_temp.be('c');
select results_eq($$ select k from pg_temp.pulled() k where k ~ '^(accounts/(pocket|big)|transactions/v)' $$,
  array['accounts/pocket', 'accounts/pocket/moves/in1', 'accounts/pocket/moves/in2', 'transactions/v1'], 'μόνο ό,τι τον αφορά, στον λογαριασμό που του άνοιξε');
select is((select data from public.pull_records((select v::uuid from t where k = 'h'), 0) where key = 'accounts/pocket'), '{"id": "pocket", "name": "Χαρτζιλίκι", "bank": "Χ", "limited": true}'::jsonb, 'χωρίς τα υπόλοιπα στοιχεία');
select is((select string_agg(data->>'text', ',' order by key) from public.pull_records((select v::uuid from t where k = 'h'), 0) where key like 'accounts/pocket/moves/%'), 'Μεταφορά,Χρόνια πολλά', 'δεν γράφει από πού ήρθαν');
select ok((select not data ? 'budget' from public.pull_records((select v::uuid from t where k = 'h'), 0) where key = 'categories/b'), 'χωρίς προϋπολογισμό');
select is((select count(*)::int from public.records where key ~ '^(accounts/(pocket|big)|transactions/v|categories)'), 0, 'ούτε με απευθείας ερώτηση');
select is((select count(*)::int from public.history where key ~ '^(accounts/(pocket|big)|transactions/v|categories)'), 0, 'ούτε από το ιστορικό');
select is((select count(*)::int from public.member_views), 1, 'βλέπει τι του άνοιξαν');
update public.member_views set accounts = '{pocket,big}';
select is((select accounts from public.member_views), '{pocket}'::text[], 'αλλά δεν το αλλάζει');
select throws_ok($$ select private.limited_data(null, null, null, null, null) $$, '42501');
select is(pg_temp.push('accounts/pocket/moves/kid', '{"id": "kid", "amount": -5}'), 'ok', 'περνάει δική του κίνηση');
select is(pg_temp.push('accounts/pocket/history/2026-12-02', '{"date": "2026-12-02", "balance": 1}'), 'forbidden', 'όχι υπόλοιπο');
select is(pg_temp.push('accounts/big/moves/kid', '{"id": "kid"}'), 'forbidden');
select is(pg_temp.push('accounts/pocket', '{"id": "pocket"}'), 'forbidden');
select is(pg_temp.push('transactions/v1', null), 'forbidden');
select is(pg_temp.push('categories/mine', '{"id": "mine", "name": "Παιχνίδια"}'), 'ok');
select pg_temp.be('a');
select is(pg_temp.push('categories/mine', '{"id": "mine", "name": "Παιχνίδια", "budget": 30}'), 'ok');
select pg_temp.be('c');
select is(pg_temp.push('categories/mine', '{"id": "mine", "name": "Βιβλία"}'), 'ok');
select pg_temp.be('a');
select is((select data from public.records where key = 'categories/mine'), '{"id": "mine", "name": "Βιβλία", "budget": 30}'::jsonb, 'ο προϋπολογισμός μένει');
-- η κίνηση αλλάζει πρόσωπο, ή κλείνει ο λογαριασμός: φεύγουν και από τη συσκευή του
select is(pg_temp.push('transactions/v1', '{"amount": 11, "accountId": "pocket", "person": "Μπαμπάς"}'), 'ok');
select pg_temp.be('c');
select results_eq($$ select * from public.hidden_records((select v::uuid from t where k = 'h'), array['transactions/v1', 'accounts/pocket', 'accounts/pocket/moves/in1', 'categories/b']) $$, array['transactions/v1']);
select pg_temp.be('a');
select is(pg_temp.push('accounts/pocket/moves/in2', null), 'ok');
select pg_temp.be('c');
select is((select data from public.pull_records((select v::uuid from t where k = 'h'), 0) where key = 'accounts/pocket/moves/in2' and deleted), null, 'η διαγραφή έρχεται χωρίς περιεχόμενο');
select pg_temp.be('a');
update public.member_views set accounts = '{}';
select pg_temp.be('c');
select results_eq($$ select k from pg_temp.pulled() k where k ~ '^(accounts/(pocket|big)|transactions/v)' $$, array['accounts/pocket/moves/kid'], 'μένει μόνο ό,τι πέρασε ο ίδιος');
select pg_temp.be('a');
-- ενοίκια, οφειλές, εφορία, αυτοκίνητα, χωράφι, πάγια: ο admin τα ανοίγει ένα ένα
select is(pg_temp.push(k, d), 'ok') from (values
  ('tenants/t1', '{"id": "t1", "name": "Ένας", "start": "2026-01", "opening": 100, "note": "κρυφή", "leaseEnd": "2027-01-01"}'::jsonb),
  ('tenants/t1/rents/2026-01', '{"from": "2026-01", "amount": 500}'),
  ('tenants/t2', '{"id": "t2", "name": "Άλλος"}'),
  ('tenants/t2/rents/2026-01', '{"from": "2026-01", "amount": 900}'),
  ('transactions/p1', '{"id": "p1", "type": "income", "amount": 500, "tenantId": "t1", "accountId": "big", "note": "κρυφή", "date": "2026-01-05"}'),
  ('transactions/p2', '{"id": "p2", "type": "income", "amount": 900, "tenantId": "t2"}'),
  ('people/q1', '{"id": "q1", "name": "Θείος", "note": "κρυφή"}'),
  ('people/q1/entries/e1', '{"id": "e1", "amount": 30, "dir": "out"}'),
  ('people/q2', '{"id": "q2", "name": "Κρυφός"}'),
  ('taxes/x1', '{"id": "x1", "name": "ΕΝΦΙΑ"}'),
  ('taxes/x1/installments/2026-11-30', '{"due": "2026-11-30", "amount": 40, "paid": true}'),
  ('taxes/x1/installments/2026-12-31', '{"due": "2026-12-31", "amount": 40, "paid": false}'),
  ('taxes/x2', '{"id": "x2"}'),
  ('taxes/x2/installments/2026-12-31', '{"due": "2026-12-31", "amount": 70, "paid": false}'),
  ('cars/k1', '{"id": "k1", "name": "Αυτοκίνητο"}'),
  ('recurring/s1', '{"id": "s1", "note": "Internet", "amount": 30, "accountId": "big", "active": true}'),
  ('policies/o1', '{"id": "o1", "name": "Ασφάλεια", "number": "123", "history": [1]}')) x(k, d);
select pg_temp.be('c');
update public.member_views set items = '{tenants/t1}';
select is((select items from public.member_views), '{}'::text[], 'δεν τα ανοίγει μόνος του');
select is((select count(*)::int from pg_temp.pulled() k where k ~ '^(tenants/t|people/q|taxes/x|cars/k|recurring/s|policies/o|transactions/p)'), 0, 'πριν τα ανοίξει ο admin: τίποτα');
select pg_temp.be('a');
update public.member_views set items = '{tenants/t1,people/q1,taxes/x1,cars/k1,recurring/s1,policies/o1,transactions/p2,accounts/big}';
select pg_temp.be('c');
select set_eq($$ select k from pg_temp.pulled() k where k ~ '^(tenants/t|people/q|taxes/x|cars/k|recurring/s|policies/o|transactions/p[12]|accounts/big)' $$,
  array['tenants/t1', 'tenants/t1/rents/2026-01', 'transactions/p1', 'people/q1', 'people/q1/entries/e1', 'taxes/x1', 'taxes/x1/installments/2026-11-30', 'taxes/x1/installments/2026-12-31', 'cars/k1', 'recurring/s1', 'policies/o1'], 'μόνο όσα διάλεξε ο admin');
create function pg_temp.got(k text) returns jsonb language sql as $$ select data from public.pull_records((select v::uuid from t where t.k = 'h'), 0) where key = $1 $$;
select is(pg_temp.got('tenants/t1'), '{"id": "t1", "name": "Ένας", "start": "2026-01", "opening": 100, "limited": true}'::jsonb, 'χωρίς σημείωση και συμβόλαιο');
select is(pg_temp.got('transactions/p1'), '{"id": "p1", "type": "income", "amount": 500, "tenantId": "t1", "date": "2026-01-05", "planned": false, "limited": true}'::jsonb, 'χωρίς λογαριασμό και σημείωση');
select is(pg_temp.got('recurring/s1'), '{"id": "s1", "note": "Internet", "amount": 30, "active": true, "limited": true}'::jsonb);
select is(pg_temp.got('policies/o1'), '{"id": "o1", "name": "Ασφάλεια", "limited": true}'::jsonb);
select is((select count(*)::int from public.records where key ~ '^(tenants|people/q|taxes/x|cars/k|recurring/s|policies/o)'), 0, 'ούτε με απευθείας ερώτηση');
select is((select count(*)::int from public.history where key ~ '^(tenants|people/q|taxes/x|cars/k|recurring/s|policies/o)'), 0, 'ούτε από το ιστορικό');
-- τι περνάει
select is(pg_temp.push('transactions/pay', '{"id": "pay", "type": "income", "amount": 500, "tenantId": "t1"}'), 'ok', 'πληρωμή ενοικίου');
select is(pg_temp.push('transactions/pay', '{"id": "pay", "type": "income", "amount": 450, "tenantId": "t1"}'), 'ok', 'και τη διορθώνει');
select is(pg_temp.push('transactions/p1', '{"id": "p1", "amount": 1}'), 'forbidden', 'όχι πληρωμή που πέρασε άλλος');
select is(pg_temp.push('tenants/t1', '{"id": "t1", "name": "Χ"}'), 'forbidden');
select is(pg_temp.push('tenants/t1', null), 'forbidden');
select is(pg_temp.push('tenants/t1/rents/2026-12', '{"from": "2026-12", "amount": 1}'), 'forbidden', 'ούτε το ενοίκιο');
select is(pg_temp.push('people/q1/entries/e2', '{"id": "e2", "amount": 5}'), 'ok');
select is(pg_temp.push('people/q1/entries/e1', '{"id": "e1", "amount": 5}'), 'forbidden');
select is(pg_temp.push('people/q2/entries/e3', '{"id": "e3", "amount": 5}'), 'forbidden');
select is(pg_temp.push('cars/k1/km/2026-12-30', '{"date": "2026-12-30", "km": 9}'), 'ok');
select is(pg_temp.push('recurring/s1', '{"id": "s1", "amount": 1}'), 'forbidden');
select is(pg_temp.push('transactions/g_s1_2027-05', '{"id": "g_s1_2027-05", "source": "recurring", "recurringId": "s1", "planned": true}'), 'forbidden', 'ούτε τις κινήσεις ξένου πάγιου');
select is(pg_temp.push('taxes/x1', '{"id": "x1", "name": "Χ"}'), 'forbidden');
select is(pg_temp.push('taxes/x1/installments/2027-01-31', '{"due": "2027-01-31", "amount": 1}'), 'forbidden');
select is(pg_temp.push('taxes/x2/installments/2026-12-31', '{"due": "2026-12-31", "paid": true}'), 'forbidden');
select is(pg_temp.push('taxes/x1/installments/2026-11-30', '{"due": "2026-11-30", "amount": 40, "paid": false}'), 'forbidden', 'δεν αναιρεί πληρωμή άλλου');
select is(pg_temp.push('taxes/x1/installments/2026-12-31', '{"due": "2026-12-31", "amount": 99, "paid": false}'), 'forbidden', 'ούτε αλλάζει το ποσό');
select is(pg_temp.push('taxes/x1/installments/2026-12-31', '{"due": "ΑΛΛΟ", "amount": 41, "paid": true, "paidDate": "2026-12-30", "limited": true}'), 'ok', 'πλήρωσε τη δόση');
select is(pg_temp.got('taxes/x1/installments/2026-12-31'), '{"due": "2026-12-31", "amount": 41, "paid": true, "paidDate": "2026-12-30"}'::jsonb, 'μόνο αν, πότε και πόσο');
select is(pg_temp.push('taxes/x1/installments/2026-12-31', '{"due": "2026-12-31", "amount": 40, "paid": false, "paidDate": ""}'), 'ok', 'και το παίρνει πίσω');
select pg_temp.be('a');
select is((select data->>'amount' from public.records where key = 'transactions/pay'), '450', 'ο admin βλέπει την πληρωμή');
update public.member_views set items = '{}';
select pg_temp.be('c');
select set_eq($$ select k from pg_temp.pulled() k where k ~ '^(tenants/t|people/q|taxes/x|cars/k|recurring/s|policies/o|transactions/p[12a])' $$,
  array['transactions/pay', 'people/q1/entries/e2', 'cars/k1/km/2026-12-30'], 'όταν τα κλείσει, μένει μόνο ό,τι πέρασε ο ίδιος');
select results_eq($$ select * from public.hidden_records((select v::uuid from t where k = 'h'), array['transactions/p1', 'transactions/pay']) $$, array['transactions/p1']);

select pg_temp.be('d');
select is((select count(*)::int from pg_temp.pulled()) + (select count(*)::int from public.member_views) + (select count(*)::int from public.hidden_records((select v::uuid from t where k = 'h'), array['transactions/v1'])), 0, 'ξένος: τίποτα');
select pg_temp.be('b');
select is((select count(*)::int from pg_temp.pulled()), (select count(*)::int from public.records), 'όποιος βλέπει όλα παίρνει όλα');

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
-- αλλαγή ονόματος μετά την αρχή
reset role;
create temp table u as select user_id, name from public.members;
grant select on u to authenticated;
set local role authenticated;
insert into public.member_views (household_id, user_id, person) select (select v::uuid from t where k = 'h'), user_id, name from u where name = 'Γιώργος' on conflict (household_id, user_id) do update set person = excluded.person;
update public.households set name = 'Σωστό όνομα';
select is((select name from public.households), 'Σωστό όνομα');
select lives_ok($$ select public.rename_member((select user_id from u where name = 'Γιώργος'), ' Τζορτζ ', 'Τζορτζ') $$);
select is((select v.person || '/' || m.name from public.member_views v join public.members m using (user_id) where user_id = (select user_id from u where name = 'Γιώργος')), 'Τζορτζ/Τζορτζ');
select lives_ok($$ select public.rename_member((select user_id from u where name = 'Μπαμπάς'), 'Πατέρας', 'Πατέρας') $$, 'και το δικό του');
select is((select name from public.members where role = 'admin'), 'Πατέρας');
select throws_ok($$ select public.rename_member((select user_id from u where name = 'Μπαμπάς'), '  ', 'x') $$, '23514');
select throws_ok($$ select public.rename_member('00000000-0000-0000-0000-00000000000d', 'Χ', 'Χ') $$, 'not_member');
select throws_ok($$ update public.members set name = 'Χ' $$, '42501');
select pg_temp.be('c');
select throws_ok($$ select public.rename_member((select user_id from u where name = 'Γιώργος'), 'Χ', 'Χ') $$, 'not_admin');
update public.households set name = 'Χ';
select is((select name from public.households), 'Σωστό όνομα', 'μέλος δεν αλλάζει το όνομα της ομάδας');
select pg_temp.be('a');
delete from public.members where name = 'Τζορτζ';
select pg_temp.be('c');
select is((select count(*)::int from public.records), 0, 'αφού αφαιρέθηκε, τίποτα');

-- username
reset role;
select results_eq($$ select username from public.profiles order by user_id $$, $$ values ('admin'), ('all'), ('own'), ('stranger') $$, 'από το email');
insert into auth.users (id, email, raw_user_meta_data) values ('00000000-0000-0000-0000-00000000000e', 'e@example.com', '{"username": "Admin"}'), ('00000000-0000-0000-0000-00000000000f', '1@example.com', null);
select results_eq($$ select username from public.profiles order by user_id desc limit 2 $$, $$ values ('user'), ('admin2') $$, 'πιασμένο: το επόμενο ελεύθερο');
set local role authenticated;
select pg_temp.be('d');
select is((select count(*)::int from public.profiles), 1, 'βλέπει μόνο το δικό του');
select is(public.set_username(' Xenos.1 '), 'xenos.1');
select is((select username from public.profiles), 'xenos.1');
select throws_ok($$ select public.set_username('ADMIN') $$, 'username_taken');
select throws_ok(format('select public.set_username(%L)', x), 'bad_username') from unnest(array['ab', 'a@b.gr', 'τάσος', '1abc']) x;
select throws_ok($$ update public.profiles set username = 'allo' $$, '42501');
select throws_ok($$ select * from public.login_try('admin') $$, '42501');
select throws_ok($$ select * from private.login_attempts $$, '42501');
set local role service_role;
select is((select email from public.login_try('xenos.1')), 'stranger@example.com');
select is((public.login_try('xenos.1')).allowed, true) from generate_series(1, 9);
select is((select allowed from public.login_try('xenos.1')), false, '11η προσπάθεια');
select is((select allowed::text || coalesce(email, '-') from public.login_try('nobody')), 'true-');
select lives_ok($$ select public.login_ok('xenos.1') $$);
select is((select allowed from public.login_try('xenos.1')), true);

-- διαγραφή λογαριασμού: οι εγγραφές και το όνομα στο ιστορικό μένουν
reset role;
select set_config('request.jwt.claims', '', true);
delete from auth.users where email = 'all@example.com';
select is((select count(*)::int from public.records where key = 'transactions/b' and created_by is null), 1);
select is((select user_name from public.history where key = 'transactions/b'), 'Μαρία');

-- διαγραφή από τον ίδιο: μόνο με πρόσφατο κωδικό
create function pg_temp.be_fresh(x text, secs int, how text default 'password') returns void language sql as
$$ select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-00000000000' || x, 'role', 'authenticated',
  'amr', json_build_array(json_build_object('method', how, 'timestamp', extract(epoch from now())::bigint - secs)))::text, true) $$;
insert into public.members (household_id, user_id, name) select v::uuid, '00000000-0000-0000-0000-00000000000c', 'Γιώργος' from t where k = 'h' on conflict do nothing;
insert into public.households (id, name) values ('00000000-0000-0000-0000-0000000000f1', 'Άλλη');
insert into public.members (household_id, user_id, name, role) values ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-00000000000f', 'Άλλος', 'admin');
insert into public.records (household_id, key, data) values ('00000000-0000-0000-0000-0000000000f1', 'transactions/f', '{}');
create temp table n as select (select count(*) from public.records where household_id = (select v::uuid from t where k = 'h')) r, (select count(*) from public.history) h;
grant select on n to authenticated;
set local role authenticated;
select pg_temp.be('c');
select throws_ok($$ select public.delete_account() $$, 'password_needed');
select pg_temp.be_fresh('c', 400);
select throws_ok($$ select public.delete_account() $$, 'password_needed', 'πριν από πολλή ώρα');
select pg_temp.be_fresh('c', 10, 'otp');
select throws_ok($$ select public.delete_account() $$, 'password_needed', 'όχι με κωδικό');
select pg_temp.be_fresh('c', 10);
select throws_ok($$ select public.delete_household() $$, 'not_admin');
select throws_ok($$ select private.need_password() $$, '42501');
select lives_ok($$ select public.delete_account() $$);
reset role;
select is((select count(*)::int from auth.users where email = 'own@example.com') + (select count(*)::int from public.profiles where username = 'own') + (select count(*)::int from public.members where name = 'Γιώργος'), 0);
select is((select count(*) from public.records where household_id = (select v::uuid from t where k = 'h')), (select r from n), 'όσα πέρασε μένουν');
select is((select count(*)::int from public.records where key = 'transactions/c' and created_by is null and updated_by is distinct from '00000000-0000-0000-0000-00000000000c'), 1);
select is((select count(*) from public.history), (select h from n), 'και δεν γράφεται σαν αλλαγή');
select ok(exists (select 1 from public.history where user_name = 'Γιώργος' and user_id is null));
set local role authenticated;
select pg_temp.be_fresh('a', 10);
select throws_ok($$ select public.delete_account() $$, 'delete_group_first');
select pg_temp.be('a');
select throws_ok($$ select public.delete_household() $$, 'password_needed');
select pg_temp.be_fresh('a', 10);
select lives_ok($$ select public.delete_household() $$);
select is((select count(*)::int from public.households), 0);
reset role;
select is((select count(*)::int from public.households h join t on h.id::text = t.v) + (select count(*)::int from public.records r join t on r.household_id::text = t.v)
  + (select count(*)::int from public.history r join t on r.household_id::text = t.v) + (select count(*)::int from public.members r join t on r.household_id::text = t.v)
  + (select count(*)::int from public.invites r join t on r.household_id::text = t.v) + (select count(*)::int from public.member_views r join t on r.household_id::text = t.v), 0, 'δεν μένει τίποτα από την ομάδα');
select is((select count(*)::int from public.records where key = 'transactions/f'), 1, 'η άλλη ομάδα δεν πειράχτηκε');
set local role authenticated;
select pg_temp.be_fresh('a', 10);
select lives_ok($$ select public.delete_account() $$, 'και μετά ο λογαριασμός');
reset role;
select is((select count(*)::int from auth.users where email = 'admin@example.com'), 0);
select set_config('request.jwt.claims', '', true);

-- δεύτερο βήμα: ο έλεγχος πριν από κάθε αίτημα
insert into auth.mfa_factors (id, user_id, factor_type, status, created_at, updated_at, secret, friendly_name) values
  (gen_random_uuid(), '00000000-0000-0000-0000-00000000000d', 'totp', 'unverified', now(), now(), 'x', 'x');
set local role authenticated;
select pg_temp.be('d');
select lives_ok($$ select private.second_step() $$, 'μισό άνοιγμα: δεν ζητάει τίποτα');
reset role;
update auth.mfa_factors set status = 'verified' where user_id = '00000000-0000-0000-0000-00000000000d';
set local role authenticated;
select throws_ok($$ select private.second_step() $$, 'second_step_needed');
select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-00000000000d', 'role', 'authenticated', 'aal', 'aal2')::text, true);
select lives_ok($$ select private.second_step() $$, 'με τον κωδικό του κινητού περνάει');
select throws_ok($$ select * from auth.mfa_factors $$, '42501');
select pg_temp.be('b');
select lives_ok($$ select private.second_step() $$, 'όποιος δεν το έχει ανοίξει δεν επηρεάζεται');
reset role;
select set_config('request.jwt.claims', '', true);
select ok((select 'pgrst.db_pre_request=private.second_step' = any(rolconfig) from pg_roles where rolname = 'authenticator'), 'και είναι δεμένος στο Data API');

-- χωρίς σύνδεση
set local role anon;
select lives_ok($$ select private.second_step() $$);
select throws_ok($$ select * from public.records $$, '42501');
select throws_ok($$ select public.create_household('x', 'y') $$, '42501');
select throws_ok($$ select public.push_records(gen_random_uuid(), '[]') $$, '42501');
select throws_ok($$ select * from public.pull_records(gen_random_uuid(), 0) $$, '42501');
select throws_ok($$ select * from public.member_views $$, '42501');
select throws_ok($$ select public.rename_member(gen_random_uuid(), 'x', 'x') $$, '42501');
select throws_ok($$ select * from public.login_try('admin') $$, '42501');
select throws_ok($$ select public.set_username('admin') $$, '42501');
select throws_ok($$ select public.delete_account() $$, '42501');
select throws_ok($$ select public.delete_household() $$, '42501');
select throws_ok($$ select * from public.profiles $$, '42501');
reset role;
select * from finish();
rollback;
