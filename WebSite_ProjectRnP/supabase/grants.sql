-- e-MIRA · izin tabel untuk Supabase Auth role `authenticated`
-- Jalankan di SQL Editor setelah setup.sql.
-- RLS tetap berlaku; grant ini hanya membuka akses tabel, bukan baris.

grant usage on schema public to authenticated;

grant select, update on public.profiles to authenticated;
grant select, insert, delete on public.account_invites to authenticated;
grant select, update on public.app_state to authenticated;

grant execute on function public.emira_role() to authenticated;
grant execute on function public.is_emira_admin() to authenticated;
grant execute on function public.is_emira_superuser() to authenticated;
