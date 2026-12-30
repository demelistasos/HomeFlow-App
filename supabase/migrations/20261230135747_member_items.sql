-- NIKOnomy · Ό,τι άλλο βλέπει ένα μέλος που δεν βλέπει όλα: ενοίκια, οφειλές, εφορία, αυτοκίνητα, χωράφι, πάγια, ασφάλειες
--
-- Ο admin διαλέγει ένα ένα. Το μέλος τα βλέπει και περνάει δικές του εγγραφές:
--  · ενοίκιο: πληρωμή ενοικιαστή (δική του κίνηση),
--  · οφειλή, αυτοκίνητο, χωράφι: ποσό, χιλιόμετρα, σέρβις, πότισμα,
--  · εφορία: ότι πληρώθηκε μια δόση.
-- Τα στοιχεία τους δεν τα αλλάζει, ούτε όσα πέρασαν άλλοι: του έρχονται με «limited».
-- Δεν παίρνει σημειώσεις, συνημμένα, αριθμούς συμβολαίων, ούτε από ποιον λογαριασμό πληρώθηκε κάτι.

alter table public.member_views add column items text[] not null default '{}' check (cardinality(items) <= 500);   -- π.χ. {tenants/t1,cars/c2,field/-}

create function private.limited_data(r public.records, me uuid, accs text[], items text[], who text) returns jsonb language sql immutable set search_path = '' as $$
  select case
    when split_part(r.key, '/', 1) = 'categories' then r.data - 'budget'
    when split_part(r.key, '/', 1) = 'settings' then r.data
    when r.created_by = me or r.owner = me then r.data
    when r.key like 'transactions/%' and r.data->'planned' is distinct from 'true'::jsonb then case
      when r.data->>'accountId' = any (accs) and who <> '' and r.data->>'person' = who then r.data || '{"limited": true}'
      -- πληρωμή ενοικίου που πέρασε άλλος: ποσό και μέρα
      when r.data->>'type' = 'income' and 'tenants/' || (r.data->>'tenantId') = any (items) then jsonb_strip_nulls(jsonb_build_object('id', r.data->'id', 'date', r.data->'date',
        'dayKnown', r.data->'dayKnown', 'type', r.data->'type', 'amount', r.data->'amount', 'rentAmount', r.data->'rentAmount', 'categoryId', r.data->'categoryId',
        'tenantId', r.data->'tenantId', 'covers', r.data->'covers', 'created', r.data->'created', 'planned', false, 'limited', true))
      end
    when r.key like 'accounts/%' and split_part(r.key, '/', 2) = any (accs) then case
      when split_part(r.key, '/', 3) = '' then jsonb_strip_nulls(jsonb_build_object('id', r.data->'id', 'bank', r.data->'bank', 'name', r.data->'name',
        'currency', r.data->'currency', 'kind', r.data->'kind', 'archived', r.data->'archived', 'order', r.data->'order', 'limited', true))
      -- η μεταφορά γράφει μέσα από ποιον λογαριασμό ήρθε: το κείμενο δεν φεύγει
      when split_part(r.key, '/', 3) = 'moves' and who <> '' and r.data->>'person' = who then jsonb_strip_nulls(jsonb_build_object('id', r.data->'id', 'date', r.data->'date',
        'amount', r.data->'amount', 'kind', r.data->'kind', 'created', r.data->'created', 'person', r.data->'person',
        'text', case when r.data ? 'pair' then '"Μεταφορά"'::jsonb else r.data->'text' end))
      end
    when r.key ~ '^(tenants|people|taxes|cars|field|policies|recurring)/' and split_part(r.key, '/', 1) || '/' || split_part(r.key, '/', 2) = any (items) then case
      when split_part(r.key, '/', 3) = '' then r.data - array['attachments', 'accountId', 'method', 'number', 'leaseEnd', 'adjust', 'history']
        - case when r.key like 'recurring/%' then '' else 'note' end || '{"limited": true}'   -- στα πάγια η σημείωση λέει τι είναι
      -- τη δόση που πλήρωσε ο ίδιος μπορεί να την πάρει πίσω
      when r.key like 'taxes/%' and r.data->'paid' = 'true'::jsonb and r.updated_by = me then r.data
      else r.data - 'attachments' || '{"limited": true}' end
  end $$;

create or replace function private.pull_records(p_household uuid, p_after bigint, p_limit int) returns table (key text, data jsonb, deleted boolean, rev bigint)
language sql stable security definer set search_path = '' as $$
  select x.key, case when not x.deleted then x.data end, x.deleted, x.rev from (
    select r.key, r.deleted, r.rev, case when m.role = 'admin' or m.access = 'all' then r.data
        else private.limited_data(r, m.user_id, coalesce(v.accounts, '{}'), coalesce(v.items, '{}'), coalesce(v.person, '')) end as data
    from public.members m
      join public.records r on r.household_id = m.household_id
      left join public.member_views v on v.household_id = m.household_id and v.user_id = m.user_id
    where m.user_id = (select auth.uid()) and m.household_id = p_household and r.rev > p_after
  ) x where x.data is not null order by x.rev limit least(greatest(p_limit, 1), 1000) $$;

create or replace function private.hidden_records(p_household uuid, p_keys text[]) returns setof text language sql stable security definer set search_path = '' as $$
  select k from unnest(p_keys) k
  where exists (select 1 from public.members where user_id = (select auth.uid()) and household_id = p_household and role <> 'admin' and access <> 'all')
    and not exists (
      select 1 from public.records r left join public.member_views v on v.household_id = p_household and v.user_id = (select auth.uid())
      where r.household_id = p_household and r.key = k
        and private.limited_data(r, (select auth.uid()), coalesce(v.accounts, '{}'), coalesce(v.items, '{}'), coalesce(v.person, '')) is not null) $$;

drop function private.limited_data(public.records, uuid, text[], text);
revoke execute on function private.limited_data(public.records, uuid, text[], text[], text) from public, anon, authenticated;

create or replace function private.push_records(p_household uuid, p_changes jsonb, p_import boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  my public.members;
  full_ boolean; accs text[]; its text[];
  c jsonb; k text; d jsonb; root text;
  r public.records; p public.records;
  found_ boolean; auto boolean; sees boolean; ok boolean;
  bad jsonb := '[]';
begin
  select * into my from public.members where user_id = me;
  if my.household_id is null or my.household_id is distinct from p_household then raise exception 'not_member'; end if;
  if jsonb_typeof(p_changes) is distinct from 'array' or jsonb_array_length(p_changes) > 500 then raise exception 'bad_changes'; end if;
  full_ := my.role = 'admin' or my.access = 'all';
  select accounts, items into accs, its from public.member_views where household_id = p_household and user_id = me;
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
      -- πάγιο που μόνο το βλέπει: τις κινήσεις του τις βγάζουν οι συσκευές των άλλων
      if found and not coalesce(auto, false) and coalesce(p.key = any (its), false) then bad := bad || jsonb_build_object('key', k, 'why', 'forbidden'); continue; end if;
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
        -- σε λογαριασμό που του άνοιξε ο admin περνάει δικές του κινήσεις, ποτέ υπόλοιπο. Σε οφειλή και αυτοκίνητο, δικές του εγγραφές
        if not sees and root <> 'field/-' and not coalesce(k like 'accounts/%/moves/%' and split_part(k, '/', 2) = any (accs), false)
          and not coalesce(k ~ '^(people|cars)/' and root = any (its), false) then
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
        -- δόση φόρου που του άνοιξε ο admin: γράφει μόνο αν, πότε και πόσο πληρώθηκε, και παίρνει πίσω μόνο τη δική του πληρωμή
        if not coalesce(ok, false) and d is not null and not r.deleted and k like 'taxes/%/installments/%'
          and coalesce(split_part(k, '/', 1) || '/' || split_part(k, '/', 2) = any (its), false)
          and (case when r.data->'paid' = 'true'::jsonb then r.updated_by = me else d->'paid' = 'true'::jsonb end) then
          ok := true;
          d := r.data || jsonb_strip_nulls(jsonb_build_object('paid', d->'paid', 'paidDate', d->'paidDate', 'txId', d->'txId',
            'amount', case when jsonb_typeof(d->'amount') = 'number' then d->'amount' end));
        end if;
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
