-- e-MIRA · otorisasi akses aplikasi per akun
-- Jalankan sekali di Supabase SQL Editor.
--
-- Menambahkan kontrol akses terpisah untuk:
--   access_emira -> e-MIRA
--   access_grc   -> Tracking Perizinan GRC
-- Default TRUE agar akun yang sudah ada tidak langsung terkunci.

alter table public.profiles
  add column if not exists access_emira boolean not null default true;

alter table public.profiles
  add column if not exists access_grc boolean not null default true;

alter table public.account_invites
  add column if not exists access_emira boolean not null default true;

alter table public.account_invites
  add column if not exists access_grc boolean not null default true;

-- Profil baru dari undangan membawa flag akses dari invite.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  inv public.account_invites%rowtype;
begin
  select *
    into inv
    from public.account_invites
   where auth_email = lower(new.email)
     and expires_at > now();

  if not found then
    raise exception 'Pendaftaran tidak diizinkan. Gunakan undangan Admin e-MIRA.';
  end if;

  insert into public.profiles (
    id, username, name, email, phone, unit, position, role, status,
    access_emira, access_grc
  ) values (
    new.id, inv.username, inv.name, inv.email, inv.phone,
    inv.unit, inv.position, inv.role, 'active',
    coalesce(inv.access_emira, true), coalesce(inv.access_grc, true)
  );

  delete from public.account_invites where id = inv.id;
  return new;
end;
$$;

-- User biasa tidak boleh mengubah role, status, username, atau akses aplikasi
-- miliknya sendiri. Hanya Super User yang boleh mengubah flag akses.
create or replace function public.protect_profile_fields()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is not null and not public.is_emira_superuser() then
    new.role := old.role;
    new.status := old.status;
    new.username := old.username;
    new.access_emira := old.access_emira;
    new.access_grc := old.access_grc;
  end if;
  return new;
end;
$$;

-- Pastikan PostgREST/Supabase memuat ulang skema setelah perubahan kolom.
notify pgrst, 'reload schema';
