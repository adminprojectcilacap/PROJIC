-- e-MIRA · atur ulang password akun oleh Super User
-- Jalankan sekali di Supabase SQL Editor.
--
-- Password lama tidak dapat dibaca (hash satu arah). Fungsi ini mengganti
-- password Auth dengan hash bcrypt baru dan menghapus sesi aktif pengguna.
-- Kolom Password + ikon mata di aplikasi memanggil fungsi ini.

create extension if not exists pgcrypto;

create or replace function public.reset_emira_password(target_id uuid, new_password text)
returns void
language plpgsql
security definer
set search_path = public, auth, extensions
as $$
begin
  if not public.is_emira_superuser() then
    raise exception 'Hanya Super User yang dapat mengatur password akun.';
  end if;

  if target_id is null then
    raise exception 'Akun target tidak valid.';
  end if;

  if new_password is null or length(new_password) < 6 then
    raise exception 'Password minimal 6 karakter.';
  end if;

  if not exists (select 1 from auth.users where id = target_id) then
    raise exception 'Akun Auth tidak ditemukan.';
  end if;

  update auth.users
     set encrypted_password = crypt(new_password, gen_salt('bf')),
         updated_at = now()
   where id = target_id;

  -- Paksa perangkat lain login ulang dengan password baru.
  delete from auth.sessions where user_id = target_id;
end;
$$;

revoke all on function public.reset_emira_password(uuid, text) from public;
grant execute on function public.reset_emira_password(uuid, text) to authenticated;
