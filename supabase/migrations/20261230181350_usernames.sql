-- Username σε κάθε λογαριασμό: η σύνδεση γίνεται με email ή username. Στην εγγραφή το διαλέγει ο ίδιος, αλλιώς βγαίνει από το email (πριν το @).
create table public.profiles (
  user_id uuid primary key references auth.users on delete cascade,
  username text not null unique check (username ~ '^[a-z][a-z0-9._-]{2,29}$')   -- χωρίς @, για να μην μπερδεύεται με email
);
alter table public.profiles enable row level security;
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
create policy "το δικό μου username" on public.profiles for select to authenticated using (user_id = (select auth.uid()));

-- Το πρώτο ελεύθερο που μοιάζει με αυτό που ζητήθηκε: nikos, nikos2, nikos3…
create function private.give_username(p_user uuid, p_wanted text) returns void language plpgsql security definer set search_path = '' as $$
declare
  base text := left(regexp_replace(regexp_replace(lower(p_wanted), '[^a-z0-9._-]', '', 'g'), '^[^a-z]+', ''), 24);
  n int := 1;
begin
  if char_length(coalesce(base, '')) < 3 then base := 'user' || coalesce(base, ''); end if;
  loop
    insert into public.profiles (user_id, username) values (p_user, base || case when n = 1 then '' else n::text end) on conflict do nothing;
    exit when exists (select 1 from public.profiles where user_id = p_user);
    n := n + 1;
  end loop;
end $$;
create function private.new_profile() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.give_username(new.id, coalesce(nullif(btrim(new.raw_user_meta_data->>'username'), ''), split_part(new.email, '@', 1)));
  return new;
end $$;
create trigger new_profile after insert on auth.users for each row execute function private.new_profile();
select private.give_username(id, split_part(email, '@', 1)) from auth.users order by created_at, id;

-- Ο καθένας αλλάζει μόνο το δικό του
create function private.set_username(p_name text) returns text language plpgsql security definer set search_path = '' as $$
declare v text := lower(btrim(p_name));
begin
  if auth.uid() is null then raise exception 'not_signed_in'; end if;
  if v !~ '^[a-z][a-z0-9._-]{2,29}$' then raise exception 'bad_username'; end if;
  update public.profiles set username = v where user_id = auth.uid();
  return v;
exception when unique_violation then raise exception 'username_taken';
end $$;
create function public.set_username(p_name text) returns text language sql set search_path = '' as $$ select private.set_username(p_name) $$;

-- Σύνδεση με username (functions/login). Μόνο εκείνη ρωτάει ποιο email έχει ένα username: αλλιώς θα το ρωτούσε ο καθένας.
create table private.login_attempts (username text primary key, tries int not null default 1, since timestamptz not null default now());

-- Μετράει την προσπάθεια πριν ελεγχθεί ο κωδικός: 10 στα 15 λεπτά. Μετράει και όσα δεν υπάρχουν, για να μη φαίνεται ποια υπάρχουν.
create function public.login_try(name text) returns table (allowed boolean, email text) language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  delete from private.login_attempts a where a.since < now() - interval '15 minutes';
  insert into private.login_attempts as a (username) values (name) on conflict (username) do update set tries = a.tries + 1 returning a.tries into n;
  return query select n <= 10, (select u.email::text from public.profiles p join auth.users u on u.id = p.user_id where p.username = name);
end $$;
create function public.login_ok(name text) returns void language sql security definer set search_path = '' as $$ delete from private.login_attempts where username = name $$;

revoke all on private.login_attempts from public, anon, authenticated;
revoke execute on function private.give_username(uuid, text), private.new_profile(), public.login_try(text), public.login_ok(text) from public, anon, authenticated;
revoke execute on function private.set_username(text), public.set_username(text) from public, anon;
grant execute on function private.set_username(text), public.set_username(text) to authenticated;
grant execute on function public.login_try(text), public.login_ok(text) to service_role;
