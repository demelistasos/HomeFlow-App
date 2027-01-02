-- Διαγραφή λογαριασμού από τον ίδιο, και διαγραφή ολόκληρης της ομάδας από τον admin. Δεν αναιρούνται.
-- Ζητούν κωδικό: η σύνδεση με κωδικό πρέπει να έγινε τα τελευταία 5 λεπτά. Ένα ξεκλείδωτο κινητό δεν φτάνει.
create function private.need_password() returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not_signed_in'; end if;
  if not exists (
    select 1 from jsonb_array_elements(coalesce(auth.jwt()->'amr', '[]')) a
    where a->>'method' = 'password' and (a->>'timestamp')::bigint > extract(epoch from now()) - 300
  ) then raise exception 'password_needed'; end if;
end $$;

-- Όσα πέρασε το μέλος μένουν στην ομάδα, με το όνομά του στο ιστορικό. Ο admin διαγράφει πρώτα την ομάδα, αλλιώς θα έμενε χωρίς διαχειριστή.
create function private.delete_account() returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid();
begin
  perform private.need_password();
  if private.my_admin_household() is not null then raise exception 'delete_group_first'; end if;
  delete from private.login_attempts a using public.profiles p where p.user_id = me and a.username = p.username;
  -- χωρίς συνδεδεμένο χρήστη, αλλιώς το records_stamp θα ξανάβαζε το created_by που αδειάζει η βάση
  perform set_config('request.jwt.claims', '', true), set_config('request.jwt.claim.sub', '', true);
  delete from auth.users where id = me;
end $$;

-- Μαζί φεύγουν μέλη, προσκλήσεις, εγγραφές και ιστορικό. Οι λογαριασμοί των μελών μένουν.
create function private.delete_household() returns void language plpgsql security definer set search_path = '' as $$
declare h uuid := private.my_admin_household();
begin
  perform private.need_password();
  if h is null then raise exception 'not_admin'; end if;
  delete from public.households where id = h;
end $$;

create function public.delete_account() returns void language sql set search_path = '' as $$ select private.delete_account() $$;
create function public.delete_household() returns void language sql set search_path = '' as $$ select private.delete_household() $$;
revoke execute on function private.need_password(), private.delete_account(), private.delete_household(), public.delete_account(), public.delete_household() from public, anon, authenticated;
grant execute on function private.delete_account(), private.delete_household(), public.delete_account(), public.delete_household() to authenticated;
