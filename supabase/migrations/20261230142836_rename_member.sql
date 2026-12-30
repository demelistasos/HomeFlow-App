-- Αλλαγή ονόματος μέλους, αν γράφτηκε λάθος στην αρχή. Μόνο ο admin, για τον εαυτό του ή για μέλος της ομάδας του.
-- p_person: πώς λέγεται πια στις κινήσεις. Αλλάζει μαζί, γιατί με αυτό ξεχωρίζουν οι κινήσεις που το αφορούν (member_views).
-- Το όνομα της ομάδας αλλάζει ήδη με τον κανόνα «ο admin αλλάζει το όνομα».
create function private.rename_member(p_user uuid, p_name text, p_person text) returns void language plpgsql security definer set search_path = '' as $$
declare h uuid := private.my_admin_household();
begin
  if h is null then raise exception 'not_admin'; end if;
  update public.members set name = btrim(p_name) where household_id = h and user_id = p_user;
  if not found then raise exception 'not_member'; end if;
  update public.member_views set person = btrim(p_person) where household_id = h and user_id = p_user;
end $$;
create function public.rename_member(p_user uuid, p_name text, p_person text) returns void language sql set search_path = '' as $$ select private.rename_member(p_user, p_name, p_person) $$;

revoke execute on function private.rename_member(uuid, text, text), public.rename_member(uuid, text, text) from public, anon;
grant execute on function private.rename_member(uuid, text, text), public.rename_member(uuid, text, text) to authenticated;
