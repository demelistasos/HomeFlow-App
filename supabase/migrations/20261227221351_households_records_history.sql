-- NIKOnomy · Οικογένειες, μέλη, προσκλήσεις, εγγραφές και ιστορικό
-- Κάθε εγγραφή έχει το ίδιο κλειδί με το lib/data/changes.dart, π.χ. «transactions/t1».

create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;

-- ======================= πίνακες =======================
create table public.households (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 1 and 60),
  created_at timestamptz not null default now()
);

create table public.members (
  household_id uuid not null references public.households on delete cascade,
  user_id uuid not null references auth.users on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 40),
  role text not null default 'member' check (role in ('admin', 'member')),
  access text not null default 'own' check (access in ('all', 'own')),   -- τι βλέπει: όλα ή μόνο τα δικά του
  joined_at timestamptz not null default now(),
  primary key (household_id, user_id),
  unique (user_id)                                                       -- ένας λογαριασμός, μία οικογένεια
);
create unique index members_one_admin on public.members (household_id) where role = 'admin';

create table public.invites (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households on delete cascade,
  code_hash text not null unique,                                        -- ο ίδιος ο κωδικός δεν αποθηκεύεται
  access text not null check (access in ('all', 'own')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '7 days',
  used_at timestamptz
);
create index invites_household on public.invites (household_id);

create sequence private.record_rev;

create table public.records (
  household_id uuid not null references public.households on delete cascade,
  key text not null check (char_length(key) between 3 and 300 and key like '%/%' and key not like 'settings/pin%'),
  data jsonb not null check (pg_column_size(data) < 65536),
  deleted boolean not null default false,
  created_by uuid references auth.users on delete set null,
  updated_by uuid references auth.users on delete set null,
  updated_at timestamptz not null default now(),
  rev bigint not null default 0,                                         -- μεγαλώνει σε κάθε αλλαγή
  primary key (household_id, key)
);
create index records_rev on public.records (household_id, rev);
create index records_created_by on public.records (created_by);
create index records_updated_by on public.records (updated_by);

create table public.history (
  id bigint generated always as identity primary key,
  household_id uuid not null references public.households on delete cascade,
  key text not null,
  kind text not null check (kind in ('add', 'edit', 'remove')),
  before jsonb,
  after jsonb,
  user_id uuid references auth.users on delete set null,
  user_name text not null,                                               -- μένει και αν φύγει το μέλος
  owner_id uuid references auth.users on delete set null,                -- ποιος είχε περάσει την εγγραφή
  at timestamptz not null default now()
);
create index history_household on public.history (household_id, id desc);
create index history_user on public.history (user_id);
create index history_owner on public.history (owner_id);

-- ======================= ποιος είμαι =======================
-- Διαβάζουν τον πίνακα members χωρίς RLS (αλλιώς ο κανόνας του members θα καλούσε τον εαυτό του).
-- Επιστρέφουν μόνο στοιχεία του συνδεδεμένου χρήστη.
create function private.my_household() returns uuid language sql stable security definer set search_path = '' as
$$ select household_id from public.members where user_id = (select auth.uid()) $$;

create function private.my_full_household() returns uuid language sql stable security definer set search_path = '' as
$$ select household_id from public.members where user_id = (select auth.uid()) and (role = 'admin' or access = 'all') $$;

create function private.my_admin_household() returns uuid language sql stable security definer set search_path = '' as
$$ select household_id from public.members where user_id = (select auth.uid()) and role = 'admin' $$;

/* Κατηγορίες και κοινές ρυθμίσεις τις χρειάζονται όλοι για να περάσουν κάτι */
create function private.common_key(k text) returns boolean language sql immutable set search_path = '' as
$$ select split_part(k, '/', 1) in ('categories', 'settings') $$;

-- ======================= κανόνες =======================
alter table public.households enable row level security;
alter table public.members enable row level security;
alter table public.invites enable row level security;
alter table public.records enable row level security;
alter table public.history enable row level security;

create policy "η οικογένειά μου" on public.households for select to authenticated
  using (id = (select private.my_household()));
create policy "ο admin αλλάζει το όνομα" on public.households for update to authenticated
  using (id = (select private.my_admin_household())) with check (id = (select private.my_admin_household()));

create policy "τα μέλη της οικογένειάς μου" on public.members for select to authenticated
  using (household_id = (select private.my_household()));
create policy "ο admin ορίζει τι βλέπει κάθε μέλος" on public.members for update to authenticated
  using (household_id = (select private.my_admin_household()) and role = 'member')
  with check (household_id = (select private.my_admin_household()) and role = 'member');
create policy "ο admin αφαιρεί μέλη, το μέλος αποχωρεί" on public.members for delete to authenticated
  using (role = 'member' and (household_id = (select private.my_admin_household()) or user_id = (select auth.uid())));

create policy "ο admin βλέπει τις προσκλήσεις" on public.invites for select to authenticated
  using (household_id = (select private.my_admin_household()));
create policy "ο admin ακυρώνει προσκλήσεις" on public.invites for delete to authenticated
  using (household_id = (select private.my_admin_household()));

create policy "βλέπω ό,τι μου επιτρέπεται" on public.records for select to authenticated
  using (household_id = (select private.my_full_household())
    or (household_id = (select private.my_household()) and (created_by = (select auth.uid()) or private.common_key(key))));
create policy "προσθέτω στην οικογένειά μου" on public.records for insert to authenticated
  with check (household_id = (select private.my_household()) and created_by = (select auth.uid()));
create policy "αλλάζω τα δικά μου, ο admin όλα" on public.records for update to authenticated
  using (household_id = (select private.my_admin_household())
    or (household_id = (select private.my_household()) and created_by = (select auth.uid())))
  with check (household_id = (select private.my_admin_household())
    or (household_id = (select private.my_household()) and created_by = (select auth.uid())));

create policy "ιστορικό για ό,τι μου επιτρέπεται" on public.history for select to authenticated
  using (household_id = (select private.my_full_household())
    or (household_id = (select private.my_household()) and (owner_id = (select auth.uid()) or private.common_key(key))));

-- Τι μπορεί να ζητήσει η εφαρμογή. Το ιστορικό μόνο διαβάζεται· οι εγγραφές δεν σβήνονται, σημειώνονται.
revoke all on public.households, public.members, public.invites, public.records, public.history from anon, authenticated;
grant select, update (name) on public.households to authenticated;
grant select, update (access), delete on public.members to authenticated;
grant select (id, household_id, access, created_at, expires_at, used_at), delete on public.invites to authenticated;
grant select, insert (household_id, key, data, deleted), update (data, deleted) on public.records to authenticated;
grant select on public.history to authenticated;

-- ======================= εγγραφές: ποιος, πότε, ιστορικό =======================
create function private.records_stamp() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    new.created_by := auth.uid();
  elsif auth.uid() is null then
    return new;  -- π.χ. διαγράφηκε ο λογαριασμός ενός μέλους (created_by → null)
  else
    new.household_id := old.household_id; new.key := old.key; new.created_by := old.created_by;
  end if;
  new.updated_by := auth.uid();
  new.updated_at := now();
  new.rev := nextval('private.record_rev');
  return new;
end $$;
create trigger records_stamp before insert or update on public.records for each row execute function private.records_stamp();

create function private.records_history() returns trigger language plpgsql security definer set search_path = '' as $$
declare
  was jsonb := case when tg_op = 'UPDATE' and not old.deleted then old.data end;
  is_ jsonb := case when not new.deleted then new.data end;
begin
  if auth.uid() is null or was is not distinct from is_ then return null; end if;
  insert into public.history (household_id, key, kind, before, after, user_id, user_name, owner_id)
  values (new.household_id, new.key, case when was is null then 'add' when is_ is null then 'remove' else 'edit' end, was, is_, auth.uid(),
    coalesce((select m.name from public.members m where m.user_id = auth.uid()), ''), new.created_by);
  return null;
end $$;
create trigger records_history after insert or update on public.records for each row execute function private.records_history();

-- ======================= ενέργειες =======================
create function private.create_household(p_name text, p_my_name text) returns uuid language plpgsql security definer set search_path = '' as $$
declare h uuid;
begin
  if auth.uid() is null then raise exception 'not_signed_in'; end if;
  if exists (select 1 from public.members where user_id = auth.uid()) then raise exception 'already_member'; end if;
  insert into public.households (name) values (btrim(p_name)) returning id into h;
  insert into public.members (household_id, user_id, name, role, access) values (h, auth.uid(), btrim(p_my_name), 'admin', 'all');
  return h;
end $$;

/* Κωδικός 10 χαρακτήρων χωρίς όσους μπερδεύονται (0/O, 1/I/L). Μία χρήση, 7 μέρες. */
create function private.create_invite(p_access text) returns text language plpgsql security definer set search_path = '' as $$
declare
  h uuid := private.my_admin_household();
  abc constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  code text := '';
  b int;
begin
  if h is null then raise exception 'not_admin'; end if;
  if (select count(*) from public.invites where household_id = h and used_at is null and expires_at > now()) >= 10 then raise exception 'too_many_invites'; end if;
  while char_length(code) < 10 loop
    b := get_byte(extensions.gen_random_bytes(1), 0);
    if b < 248 then code := code || substr(abc, b % 31 + 1, 1); end if;   -- 248 = 8 × 31, για ίσες πιθανότητες
  end loop;
  insert into public.invites (household_id, code_hash, access) values (h, encode(sha256(convert_to(code, 'UTF8')), 'hex'), p_access);
  return code;
end $$;

create function private.join_household(p_code text, p_my_name text) returns uuid language plpgsql security definer set search_path = '' as $$
declare i public.invites;
begin
  if auth.uid() is null then raise exception 'not_signed_in'; end if;
  if exists (select 1 from public.members where user_id = auth.uid()) then raise exception 'already_member'; end if;
  select * into i from public.invites
    where code_hash = encode(sha256(convert_to(upper(regexp_replace(p_code, '[^A-Za-z0-9]', '', 'g')), 'UTF8')), 'hex') for update;
  if i.id is null or i.used_at is not null or i.expires_at <= now() then raise exception 'bad_code'; end if;
  insert into public.members (household_id, user_id, name, role, access) values (i.household_id, auth.uid(), btrim(p_my_name), 'member', i.access);
  update public.invites set used_at = now() where id = i.id;
  return i.household_id;
end $$;

-- Οι πόρτες που βλέπει η εφαρμογή
create function public.create_household(p_name text, p_my_name text) returns uuid language sql set search_path = '' as $$ select private.create_household(p_name, p_my_name) $$;
create function public.create_invite(p_access text) returns text language sql set search_path = '' as $$ select private.create_invite(p_access) $$;
create function public.join_household(p_code text, p_my_name text) returns uuid language sql set search_path = '' as $$ select private.join_household(p_code, p_my_name) $$;

revoke execute on all functions in schema private from public, anon;
revoke execute on function public.create_household(text, text), public.create_invite(text), public.join_household(text, text) from public, anon;
grant execute on function private.my_household(), private.my_full_household(), private.my_admin_household(), private.common_key(text),
  private.create_household(text, text), private.create_invite(text), private.join_household(text, text),
  public.create_household(text, text), public.create_invite(text), public.join_household(text, text) to authenticated;
