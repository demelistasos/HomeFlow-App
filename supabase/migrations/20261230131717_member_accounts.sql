-- NIKOnomy · Ποιους λογαριασμούς βλέπει ένα μέλος που δεν βλέπει όλα
--
-- Ο admin διαλέγει λογαριασμούς ανά μέλος. Μέσα σε αυτούς το μέλος βλέπει μόνο:
--  · όσα πέρασε το ίδιο,
--  · τις κινήσεις που έχουν στο «Ποιος» το όνομά του,
--  · τα λεφτά που του έβαλε κάποιος (καταθέσεις και μεταφορές με το όνομά του).
-- Από τον ίδιο τον λογαριασμό παίρνει όνομα, τράπεζα και νόμισμα. Ποτέ υπόλοιπο, ποτέ κινήσεις άλλων.

create table public.member_views (
  household_id uuid not null,
  user_id uuid not null,
  accounts text[] not null default '{}' check (cardinality(accounts) <= 200),
  person text not null default '' check (char_length(person) <= 60),   -- πώς λέγεται στις κινήσεις. Το ορίζει ο admin, αλλιώς ένα μέλος θα έπαιρνε το όνομα άλλου
  primary key (household_id, user_id),
  foreign key (household_id, user_id) references public.members on delete cascade
);
create index member_views_user on public.member_views (user_id);
alter table public.member_views enable row level security;
revoke all on public.member_views from anon, authenticated;
grant select, insert, update, delete on public.member_views to authenticated;
create policy "ο admin όλα, το μέλος το δικό του" on public.member_views for select to authenticated
  using (household_id = (select private.my_admin_household()) or user_id = (select auth.uid()));
create policy "ο admin ορίζει λογαριασμούς" on public.member_views for insert to authenticated
  with check (household_id = (select private.my_admin_household()));
create policy "ο admin αλλάζει λογαριασμούς" on public.member_views for update to authenticated
  using (household_id = (select private.my_admin_household())) with check (household_id = (select private.my_admin_household()));
create policy "ο admin αφαιρεί λογαριασμούς" on public.member_views for delete to authenticated
  using (household_id = (select private.my_admin_household()));

-- Όποιος δεν βλέπει όλα, διαβάζει απευθείας μόνο τα δικά του. Τα υπόλοιπα που δικαιούται τα δίνει το pull_records, κομμένα.
drop policy "βλέπω ό,τι μου επιτρέπεται" on public.records;
create policy "βλέπω ό,τι μου επιτρέπεται" on public.records for select to authenticated
  using (household_id = (select private.my_full_household())
    or (household_id = (select private.my_household())
      and split_part(key, '/', 1) <> 'categories'                          -- έχουν μέσα και τον προϋπολογισμό
      and (created_by = (select auth.uid()) or owner = (select auth.uid()))));
drop policy "ιστορικό για ό,τι μου επιτρέπεται" on public.history;
create policy "ιστορικό για ό,τι μου επιτρέπεται" on public.history for select to authenticated
  using (household_id = (select private.my_full_household())
    or (household_id = (select private.my_household())
      and (user_id = (select auth.uid()) or (owner_id = (select auth.uid()) and split_part(key, '/', 1) <> 'categories'))));

/* Τι παίρνει από μια εγγραφή ένα μέλος που δεν βλέπει όλα (null: τίποτα) */
create function private.limited_data(r public.records, me uuid, accs text[], who text) returns jsonb language sql immutable set search_path = '' as $$
  select case
    when split_part(r.key, '/', 1) = 'categories' then r.data - 'budget'
    when split_part(r.key, '/', 1) = 'settings' then r.data
    when r.created_by = me or r.owner = me then r.data
    when r.key like 'transactions/%' and r.data->>'accountId' = any (accs) and who <> '' and r.data->>'person' = who
      and r.data->'planned' is distinct from 'true'::jsonb then r.data
    when r.key like 'accounts/%' and split_part(r.key, '/', 2) = any (accs) then case
      when split_part(r.key, '/', 3) = '' then jsonb_strip_nulls(jsonb_build_object('id', r.data->'id', 'bank', r.data->'bank', 'name', r.data->'name',
        'currency', r.data->'currency', 'kind', r.data->'kind', 'archived', r.data->'archived', 'order', r.data->'order', 'limited', true))
      -- η μεταφορά γράφει μέσα από ποιον λογαριασμό ήρθε: το κείμενο δεν φεύγει
      when split_part(r.key, '/', 3) = 'moves' and who <> '' and r.data->>'person' = who then jsonb_strip_nulls(jsonb_build_object('id', r.data->'id', 'date', r.data->'date',
        'amount', r.data->'amount', 'kind', r.data->'kind', 'created', r.data->'created', 'person', r.data->'person',
        'text', case when r.data ? 'pair' then '"Μεταφορά"'::jsonb else r.data->'text' end))
      end
  end $$;

/* Ό,τι άλλαξε μετά το p_after και μου επιτρέπεται, με τη σειρά που άλλαξε. Από τα σβησμένα έρχεται μόνο το κλειδί. */
create function private.pull_records(p_household uuid, p_after bigint, p_limit int) returns table (key text, data jsonb, deleted boolean, rev bigint)
language sql stable security definer set search_path = '' as $$
  select x.key, case when not x.deleted then x.data end, x.deleted, x.rev from (
    select r.key, r.deleted, r.rev, case when m.role = 'admin' or m.access = 'all' then r.data
        else private.limited_data(r, m.user_id, coalesce(v.accounts, '{}'), coalesce(v.person, '')) end as data
    from public.members m
      join public.records r on r.household_id = m.household_id
      left join public.member_views v on v.household_id = m.household_id and v.user_id = m.user_id
    where m.user_id = (select auth.uid()) and m.household_id = p_household and r.rev > p_after
  ) x where x.data is not null order by x.rev limit least(greatest(p_limit, 1), 1000) $$;

/* Ποια από όσα έχει η συσκευή δεν μου επιτρέπονται πια, π.χ. κίνηση που άλλαξε «Ποιος» */
create function private.hidden_records(p_household uuid, p_keys text[]) returns setof text language sql stable security definer set search_path = '' as $$
  select k from unnest(p_keys) k
  where exists (select 1 from public.members where user_id = (select auth.uid()) and household_id = p_household and role <> 'admin' and access <> 'all')
    and not exists (
      select 1 from public.records r left join public.member_views v on v.household_id = p_household and v.user_id = (select auth.uid())
      where r.household_id = p_household and r.key = k
        and private.limited_data(r, (select auth.uid()), coalesce(v.accounts, '{}'), coalesce(v.person, '')) is not null) $$;

create function public.pull_records(p_household uuid, p_after bigint, p_limit int default 500) returns table (key text, data jsonb, deleted boolean, rev bigint)
language sql stable set search_path = '' as $$ select * from private.pull_records(p_household, p_after, p_limit) $$;
create function public.hidden_records(p_household uuid, p_keys text[]) returns setof text
language sql stable set search_path = '' as $$ select * from private.hidden_records(p_household, p_keys) $$;

revoke execute on function private.limited_data(public.records, uuid, text[], text), private.pull_records(uuid, bigint, int), private.hidden_records(uuid, text[]),
  public.pull_records(uuid, bigint, int), public.hidden_records(uuid, text[]) from public, anon, authenticated;
grant execute on function private.pull_records(uuid, bigint, int), private.hidden_records(uuid, text[]),
  public.pull_records(uuid, bigint, int), public.hidden_records(uuid, text[]) to authenticated;

/* p_changes: [{"key": "transactions/t1", "data": {…} ή null για διαγραφή, "new": true αν η συσκευή δεν την είχε ξαναδεί}]
   Επιστρέφει μόνο όσες ΔΕΝ πέρασαν: [{"key", "why"}]
     kept       η αυτόματη κίνηση υπάρχει ήδη (ή σβήστηκε): ισχύει η δική μας
     forbidden  την έχει περάσει άλλος
     invalid    δεν χωράει ή δεν έχει σωστή μορφή */
create or replace function private.push_records(p_household uuid, p_changes jsonb, p_import boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  my public.members;
  full_ boolean; accs text[];
  c jsonb; k text; d jsonb; root text;
  r public.records; p public.records;
  found_ boolean; auto boolean; sees boolean; ok boolean;
  bad jsonb := '[]';
begin
  select * into my from public.members where user_id = me;
  if my.household_id is null or my.household_id is distinct from p_household then raise exception 'not_member'; end if;
  if jsonb_typeof(p_changes) is distinct from 'array' or jsonb_array_length(p_changes) > 500 then raise exception 'bad_changes'; end if;
  full_ := my.role = 'admin' or my.access = 'all';
  select accounts into accs from public.member_views where household_id = p_household and user_id = me;
  if p_import and my.role <> 'admin' then raise exception 'not_admin'; end if;
  perform set_config('nikonomy.import', case when p_import then '1' else '' end, true);
  -- Ένας ένας ανά οικογένεια: έτσι τα rev εμφανίζονται με τη σειρά τους και καμία συσκευή δεν προσπερνάει αλλαγή
  perform pg_advisory_xact_lock(hashtextextended(p_household::text, 0));

  -- με αλφαβητική σειρά, ώστε η εξωτερική εγγραφή να μπαίνει πριν από όσα έχει μέσα
  for c in select x from jsonb_array_elements(p_changes) x order by x->>'key' collate "C" loop
    k := c->>'key';
    d := nullif(c->'data', 'null'::jsonb);
    select * into r from public.records where household_id = p_household and key = k;
    found_ := found;
    if (found_ and ((r.deleted and d is null) or (not r.deleted and r.data = d))) or (not found_ and d is null) then continue; end if;

    -- κίνηση που έβγαλε μόνη της η εφαρμογή από πάγιο που βλέπω
    auto := false;
    if d->>'source' = 'recurring' and d->'planned' = 'true'::jsonb and starts_with(k, 'transactions/g_' || (d->>'recurringId') || '_') then
      select * into p from public.records where household_id = p_household and key = 'recurring/' || (d->>'recurringId') and not deleted;
      auto := found and (full_ or p.owner = me or p.created_by = me);
    end if;

    begin
      if not found_ then
        if auto then
          insert into public.records (household_id, key, data, created_by, owner) values (p_household, k, d, null, p.owner);
          continue;
        end if;
        root := split_part(k, '/', 1) || '/' || split_part(k, '/', 2);
        p := null;
        if root <> k then select * into p from public.records where household_id = p_household and key = root and not deleted; end if;
        sees := p.key is null or full_ or p.owner = me or p.created_by = me;
        -- σε λογαριασμό που του άνοιξε ο admin περνάει δικές του κινήσεις, ποτέ υπόλοιπο
        if not sees and root <> 'field/-' and not coalesce(k like 'accounts/%/moves/%' and split_part(k, '/', 2) = any (accs), false) then
          bad := bad || jsonb_build_object('key', k, 'why', 'forbidden');
          continue;
        end if;
        insert into public.records (household_id, key, data, created_by, owner)
          values (p_household, k, d, me, case when sees then coalesce(p.owner, me) else me end);
      else
        if auto and coalesce((c->>'new')::boolean, false) then
          bad := bad || jsonb_build_object('key', k, 'why', 'kept');
          continue;
        end if;
        ok := my.role = 'admin' or r.created_by = me or r.owner = me
          or (auto and r.deleted)
          -- «Έγινε» σε προγραμματισμένη κίνηση: το πατάει όποιος τη βλέπει, και το παίρνει πίσω ο ίδιος
          or (full_ and d is not null and not r.deleted and starts_with(k, 'transactions/g_') and (r.data->'planned' = 'true'::jsonb or r.updated_by = me));
        if not coalesce(ok, false) then
          bad := bad || jsonb_build_object('key', k, 'why', 'forbidden');
          continue;
        end if;
        -- τον προϋπολογισμό δεν τον βλέπει, άρα ούτε τον σβήνει
        if not full_ and d is not null and k like 'categories/%' then d := (d - 'budget') || jsonb_build_object('budget', r.data->'budget'); end if;
        update public.records set data = coalesce(d, data), deleted = d is null where household_id = p_household and key = k;
      end if;
    exception when check_violation or not_null_violation then
      bad := bad || jsonb_build_object('key', k, 'why', 'invalid');
    end;
  end loop;
  return bad;
end $$;
