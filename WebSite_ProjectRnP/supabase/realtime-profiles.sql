-- e-MIRA / Tracking Perizinan GRC
-- Aktifkan event realtime untuk tabel profiles agar perubahan akun,
-- role, status, dan akses langsung diterima aplikasi yang sedang terbuka.
--
-- Jalankan sekali di Supabase SQL Editor.

do $$
begin
  if not exists (
    select 1
      from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'profiles'
  ) then
    alter publication supabase_realtime add table public.profiles;
  end if;
end
$$;

notify pgrst, 'reload schema';
