-- e-MIRA · Supabase setup
-- Project: kxphqjokjtvgnrpnnzsp
-- Jalankan seluruh berkas ini di Supabase Dashboard → SQL Editor.
--
-- Arsitektur:
--   auth.users     : kredensial login (Supabase Auth)
--   profiles       : profil, username, role, status akun
--   app_state      : satu dokumen JSON untuk data e-MIRA (ruangan, pekerja,
--                    fungsi, pemesanan, pengaturan, template)
--   account_invites: pengaman pembuatan akun oleh Admin/Super User
--
-- Login memakai username, tetapi Supabase Auth memerlukan email. Email
-- internal yang dipakai adalah <username>@emira.local. Email asli pengguna
-- (opsional) tetap disimpan di profiles.email.

create extension if not exists pgcrypto;

-- ============================================================
-- 1. TABEL
-- ============================================================

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null unique check (username ~ '^[a-z0-9._-]{4,30}$'),
  name text not null,
  email text,
  phone text,
  unit text,
  position text,
  role text not null default 'user' check (role in ('superuser', 'admin', 'user')),
  status text not null default 'active' check (status in ('active', 'inactive')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.account_invites (
  id uuid primary key default gen_random_uuid(),
  auth_email text not null unique,
  email text,
  username text not null unique check (username ~ '^[a-z0-9._-]{4,30}$'),
  name text not null,
  phone text,
  unit text,
  position text,
  role text not null default 'user' check (role in ('superuser', 'admin', 'user')),
  invited_by uuid references auth.users(id) on delete set null,
  expires_at timestamptz not null default (now() + interval '30 minutes'),
  created_at timestamptz not null default now()
);

create table if not exists public.app_state (
  id text primary key,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id) on delete set null
);

insert into public.app_state (id, data)
values ('main', '{}'::jsonb)
on conflict (id) do nothing;

-- ============================================================
-- 2. HELPER ROLE & RLS
-- ============================================================

create or replace function public.emira_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select p.role
  from public.profiles p
  where p.id = auth.uid()
    and p.status = 'active';
$$;

create or replace function public.is_emira_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public.emira_role() in ('admin', 'superuser'), false);
$$;

create or replace function public.is_emira_superuser()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public.emira_role() = 'superuser', false);
$$;

create or replace function public.touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists profiles_touch_updated_at on public.profiles;
create trigger profiles_touch_updated_at
before update on public.profiles
for each row execute function public.touch_updated_at();

drop trigger if exists app_state_touch_updated_at on public.app_state;
create trigger app_state_touch_updated_at
before update on public.app_state
for each row execute function public.touch_updated_at();

alter table public.profiles enable row level security;
alter table public.account_invites enable row level security;
alter table public.app_state enable row level security;

-- Profil: user aktif boleh melihat daftar; user sendiri tetap bisa membaca
-- profilnya meski statusnya nonaktif agar aplikasi dapat menolak login.
drop policy if exists profiles_select on public.profiles;
create policy profiles_select on public.profiles
for select to authenticated
using (id = auth.uid() or public.emira_role() is not null);

-- Hanya pemilik akun atau Super User yang boleh mengubah profil.
drop policy if exists profiles_update on public.profiles;
create policy profiles_update on public.profiles
for update to authenticated
using (id = auth.uid() or public.is_emira_superuser())
with check (id = auth.uid() or public.is_emira_superuser());

-- Invite hanya dikelola Admin dan Super User.
drop policy if exists invites_select on public.account_invites;
create policy invites_select on public.account_invites
for select to authenticated
using (public.is_emira_admin());

drop policy if exists invites_insert on public.account_invites;
create policy invites_insert on public.account_invites
for insert to authenticated
with check (public.is_emira_admin());

drop policy if exists invites_delete on public.account_invites;
create policy invites_delete on public.account_invites
for delete to authenticated
using (public.is_emira_admin());

-- State aplikasi: semua user aktif boleh membaca dan menyimpan workspace.
drop policy if exists app_state_select on public.app_state;
create policy app_state_select on public.app_state
for select to authenticated
using (public.emira_role() is not null);

drop policy if exists app_state_update on public.app_state;
create policy app_state_update on public.app_state
for update to authenticated
using (public.emira_role() is not null)
with check (public.emira_role() is not null);

-- ============================================================
-- 3. PROTEKSI PERUBAHAN ROLE/STATUS
-- ============================================================

create or replace function public.protect_profile_fields()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Service role / trigger internal tidak memiliki auth.uid(); biarkan.
  if auth.uid() is not null and not public.is_emira_superuser() then
    new.role := old.role;
    new.status := old.status;
    new.username := old.username;
  end if;
  return new;
end;
$$;

drop trigger if exists profiles_protect_fields on public.profiles;
create trigger profiles_protect_fields
before update on public.profiles
for each row execute function public.protect_profile_fields();

-- ============================================================
-- 4. PEMBUATAN AKUN: INVITE + AUTH TRIGGER
-- ============================================================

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
    id, username, name, email, phone, unit, position, role, status
  ) values (
    new.id, inv.username, inv.name, inv.email, inv.phone,
    inv.unit, inv.position, inv.role, 'active'
  );

  delete from public.account_invites where id = inv.id;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

-- ============================================================
-- 5. REALTIME
-- ============================================================

do $$
begin
  alter publication supabase_realtime add table public.app_state;
exception
  when duplicate_object then null;
end;
$$;

-- ============================================================
-- 6. SUPER USER AWAL
-- ============================================================
-- Undangan ini dipakai saat Anda membuat user pertama dari Dashboard Auth.
-- Email: superuseradmin@emira.local
-- Setelah user dibuat, trigger akan membuat profil Super User dan menghapus
-- undangan ini secara otomatis.

insert into public.account_invites (
  auth_email, email, username, name, role, unit, position, expires_at
) values (
  'superuseradmin@emira.local',
  null,
  'superuseradmin',
  'Super User',
  'superuser',
  'Fungsi R & P',
  'Super User e-MIRA',
  now() + interval '7 days'
)
on conflict (auth_email) do nothing;


-- ============================================================
-- 7. GRANT UNTUK ROLE AUTHENTICATED
-- ============================================================
-- RLS tetap membatasi baris; grant ini hanya memberi izin tabel.

grant usage on schema public to authenticated;

grant select, update on public.profiles to authenticated;
grant select, insert, delete on public.account_invites to authenticated;
grant select, update on public.app_state to authenticated;

grant execute on function public.emira_role() to authenticated;
grant execute on function public.is_emira_admin() to authenticated;
grant execute on function public.is_emira_superuser() to authenticated;


-- ============================================================
-- 8. HAPUS PERMANEN AKUN AUTH (SUPER USER)
-- ============================================================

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


-- ============================================================
-- 9. ATUR ULANG PASSWORD AKUN OLEH SUPER USER
-- ============================================================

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

  delete from auth.sessions where user_id = target_id;
end;
$$;

revoke all on function public.reset_emira_password(uuid, text) from public;
grant execute on function public.reset_emira_password(uuid, text) to authenticated;


-- ============================================================
-- 10. OTORISASI AKSES APLIKASI PER AKUN
-- ============================================================

alter table public.profiles
  add column if not exists access_emira boolean not null default true;

alter table public.profiles
  add column if not exists access_grc boolean not null default true;

alter table public.account_invites
  add column if not exists access_emira boolean not null default true;

alter table public.account_invites
  add column if not exists access_grc boolean not null default true;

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

-- ============================================================
-- 11. REALTIME PROFIL AKUN
-- ============================================================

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
