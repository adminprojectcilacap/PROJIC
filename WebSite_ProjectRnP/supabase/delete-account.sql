-- e-MIRA · hapus permanen akun Auth oleh Super User
-- Jalankan sekali di Supabase SQL Editor.
--
-- Publishable key tidak boleh menghapus auth.users langsung dari browser.
-- Fungsi security definer ini memeriksa role pemanggil, lalu menghapus user
-- Supabase Auth. Baris public.profiles ikut terhapus lewat ON DELETE CASCADE.

create or replace function public.delete_emira_users(target_ids uuid[])
returns integer
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  removed integer := 0;
begin
  if not public.is_emira_superuser() then
    raise exception 'Hanya Super User yang dapat menghapus akun.';
  end if;

  if target_ids is null or cardinality(target_ids) = 0 then
    return 0;
  end if;

  delete from auth.users
   where id = any(target_ids)
     and id <> auth.uid();

  get diagnostics removed = row_count;
  return removed;
end;
$$;

revoke all on function public.delete_emira_users(uuid[]) from public;
grant execute on function public.delete_emira_users(uuid[]) to authenticated;
