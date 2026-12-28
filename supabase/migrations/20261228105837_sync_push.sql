-- NIKOnomy · Συγχρονισμός: οι συσκευές στέλνουν πακέτα αλλαγών και παίρνουν ό,τι έχει «rev» μεγαλύτερο από το τελευταίο τους

-- owner: σε ποιον ανήκει η εγγραφή. Συνήθως σε όποιον την πέρασε (created_by). Εξαιρέσεις:
--  · όσα μπαίνουν μέσα σε άλλη εγγραφή (accounts/a1/moves/m3) ανήκουν σε όποιον έχει την εξωτερική,
--  · οι κινήσεις που βγάζει μόνη της η εφαρμογή ανήκουν σε όποιον έχει το πάγιο, και δεν τις πέρασε κανείς (created_by null).
alter table public.records add column owner uuid references auth.users on delete set null;
update public.records set owner = created_by;
create index records_owner on public.records (owner);

-- user: κάποιο μέλος · auto: πάγιο που βγήκε μόνο του · import: η πρώτη αποστολή, όσα υπήρχαν πριν από τους λογαριασμούς
alter table public.history add column origin text not null default 'user' check (origin in ('user', 'auto', 'import'));

drop policy "βλέπω ό,τι μου επιτρέπεται" on public.records;
create policy "βλέπω ό,τι μου επιτρέπεται" on public.records for select to authenticated
  using (household_id = (select private.my_full_household())
    or (household_id = (select private.my_household())
      and (created_by = (select auth.uid()) or owner = (select auth.uid()) or private.common_key(key))));

drop policy "ιστορικό για ό,τι μου επιτρέπεται" on public.history;
create policy "ιστορικό για ό,τι μου επιτρέπεται" on public.history for select to authenticated
  using (household_id = (select private.my_full_household())
    or (household_id = (select private.my_household())
      and (owner_id = (select auth.uid()) or user_id = (select auth.uid()) or private.common_key(key))));

-- Οι εγγραφές γράφονται πια μόνο με το push_records, που ελέγχει τα δικαιώματα και κρατάει τη σειρά
drop policy "προσθέτω στην οικογένειά μου" on public.records;
drop policy "αλλάζω τα δικά μου, ο admin όλα" on public.records;
revoke insert, update on public.records from authenticated;
revoke insert (household_id, key, data, deleted), update (data, deleted) on public.records from authenticated;

create or replace function private.records_stamp() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    if auth.uid() is null then return new; end if;  -- π.χ. διαγράφηκε ο λογαριασμός ενός μέλους (created_by → null)
    new.household_id := old.household_id; new.key := old.key; new.created_by := old.created_by; new.owner := old.owner;
  end if;
  new.updated_by := auth.uid();
  new.updated_at := now();
  new.rev := nextval('private.record_rev');
  return new;
end $$;

create or replace function private.records_history() returns trigger language plpgsql security definer set search_path = '' as $$
declare
  was jsonb := case when tg_op = 'UPDATE' and not old.deleted then old.data end;
  is_ jsonb := case when not new.deleted then new.data end;
begin
  if auth.uid() is null or was is not distinct from is_ then return null; end if;
  insert into public.history (household_id, key, kind, before, after, user_id, user_name, owner_id, origin)
  values (new.household_id, new.key, case when was is null then 'add' when is_ is null then 'remove' else 'edit' end, was, is_, auth.uid(),
    coalesce((select m.name from public.members m where m.user_id = auth.uid()), ''), new.owner,
    case when current_setting('nikonomy.import', true) = '1' then 'import' when tg_op = 'INSERT' and new.created_by is null then 'auto' else 'user' end);
  return null;
end $$;

/* p_changes: [{"key": "transactions/t1", "data": {…} ή null για διαγραφή, "new": true αν η συσκευή δεν την είχε ξαναδεί}]
   Επιστρέφει μόνο όσες ΔΕΝ πέρασαν: [{"key", "why"}]
     kept       η αυτόματη κίνηση υπάρχει ήδη (ή σβήστηκε): ισχύει η δική μας
     forbidden  την έχει περάσει άλλος
     invalid    δεν χωράει ή δεν έχει σωστή μορφή */
create function private.push_records(p_household uuid, p_changes jsonb, p_import boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  my public.members;
  full_ boolean;
  c jsonb; k text; d jsonb; root text;
  r public.records; p public.records;
  found_ boolean; auto boolean; sees boolean; ok boolean;
  bad jsonb := '[]';
begin
  select * into my from public.members where user_id = me;
  if my.household_id is null or my.household_id is distinct from p_household then raise exception 'not_member'; end if;
  if jsonb_typeof(p_changes) is distinct from 'array' or jsonb_array_length(p_changes) > 500 then raise exception 'bad_changes'; end if;
  full_ := my.role = 'admin' or my.access = 'all';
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
        if not sees and root <> 'field/-' then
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
        update public.records set data = coalesce(d, data), deleted = d is null where household_id = p_household and key = k;
      end if;
    exception when check_violation or not_null_violation then
      bad := bad || jsonb_build_object('key', k, 'why', 'invalid');
    end;
  end loop;
  return bad;
end $$;

create function public.push_records(p_household uuid, p_changes jsonb, p_import boolean default false) returns jsonb language sql set search_path = '' as
$$ select private.push_records(p_household, p_changes, p_import) $$;

revoke execute on function private.push_records(uuid, jsonb, boolean), public.push_records(uuid, jsonb, boolean) from public, anon;
grant execute on function private.push_records(uuid, jsonb, boolean), public.push_records(uuid, jsonb, boolean) to authenticated;
