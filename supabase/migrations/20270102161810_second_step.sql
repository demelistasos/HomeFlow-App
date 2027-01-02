-- Δεύτερο βήμα στη σύνδεση: όποιος το έχει ανοιχτό δεν βλέπει και δεν αλλάζει τίποτα μόνο με τον κωδικό πρόσβασης.
-- Τρέχει πριν από ΚΑΘΕ αίτημα στο Data API, άρα ισχύει και για όποιον πίνακα ή συνάρτηση προστεθεί αργότερα.
-- Βγάζει λάθος αντί για άδεια λίστα: αλλιώς μια συσκευή θα νόμιζε ότι το μέλος αφαιρέθηκε από την ομάδα.
create function private.second_step() returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if auth.uid() is not null and coalesce(auth.jwt()->>'aal', '') <> 'aal2'
    and exists (select 1 from auth.mfa_factors where user_id = auth.uid() and status = 'verified') then
    raise exception 'second_step_needed';
  end if;
end $$;
-- τη φωνάζει κάθε ρόλος του Data API, και χωρίς σύνδεση
grant usage on schema private to anon, service_role;
revoke execute on function private.second_step() from public;
grant execute on function private.second_step() to anon, authenticated, service_role;

alter role authenticator set pgrst.db_pre_request = 'private.second_step';
notify pgrst, 'reload config';
