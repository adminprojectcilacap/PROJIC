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


-- ============================================================
-- 12. GRC — DRAFT, SUBMIT, BACKUP, DAN PREVIEW PUBLIK
-- ============================================================

-- Tracking Perizinan GRC — penyimpanan cloud, draft, submit, backup, preview publik
-- Jalankan di Supabase SQL Editor. Script aman dijalankan ulang.

create table if not exists public.grc_state (
  id text primary key check (id = 'main'),
  data jsonb not null default '{}'::jsonb,
  public_summary jsonb,
  updated_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.grc_state
  add column if not exists revision bigint not null default 0,
  add column if not exists updated_by_name text;

insert into public.grc_state (id, data, public_summary)
values ('main', '{}'::jsonb, null)
on conflict (id) do nothing;

create or replace function public.has_grc_access()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
      from public.profiles p
     where p.id = auth.uid()
       and p.status = 'active'
       and p.access_grc = true
  );
$$;

revoke all on function public.has_grc_access() from public;
grant execute on function public.has_grc_access() to authenticated;

-- ============================================================
-- 1. DRAFT PER USER (hanya pemilik yang dapat membaca/mengubah)
-- ============================================================
create table if not exists public.grc_drafts (
  user_id uuid primary key references auth.users(id) on delete cascade,
  data jsonb not null default '{}'::jsonb,
  base_revision bigint not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists grc_drafts_touch_updated_at on public.grc_drafts;
create trigger grc_drafts_touch_updated_at
before update on public.grc_drafts
for each row execute function public.touch_updated_at();

alter table public.grc_drafts enable row level security;

drop policy if exists grc_drafts_select on public.grc_drafts;
create policy grc_drafts_select on public.grc_drafts
for select to authenticated
using (auth.uid() = user_id and public.has_grc_access());

drop policy if exists grc_drafts_insert on public.grc_drafts;
create policy grc_drafts_insert on public.grc_drafts
for insert to authenticated
with check (auth.uid() = user_id and public.has_grc_access());

drop policy if exists grc_drafts_update on public.grc_drafts;
create policy grc_drafts_update on public.grc_drafts
for update to authenticated
using (auth.uid() = user_id and public.has_grc_access())
with check (auth.uid() = user_id and public.has_grc_access());

drop policy if exists grc_drafts_delete on public.grc_drafts;
create policy grc_drafts_delete on public.grc_drafts
for delete to authenticated
using (auth.uid() = user_id and public.has_grc_access());

grant select, insert, update, delete on public.grc_drafts to authenticated;
revoke all on public.grc_drafts from anon;

-- ============================================================
-- 2. BACKUP 20 VERSI SEBELUMNYA (server-side, hanya Super User)
-- ============================================================
create table if not exists public.grc_backups (
  id bigint generated always as identity primary key,
  previous_data jsonb not null default '{}'::jsonb,
  previous_public_summary jsonb,
  previous_revision bigint not null default 0,
  previous_updated_by uuid,
  previous_updated_by_name text,
  previous_updated_at timestamptz,
  created_at timestamptz not null default now()
);

alter table public.grc_backups
  add column if not exists previous_updated_at timestamptz;

alter table public.grc_backups enable row level security;

drop policy if exists grc_backups_select on public.grc_backups;
create policy grc_backups_select on public.grc_backups
for select to authenticated
using (public.is_emira_superuser());

grant select on public.grc_backups to authenticated;
revoke all on public.grc_backups from anon;

-- Trigger: setiap UPDATE menyimpan state lama, menaikkan revision, dan
-- membatasi backup ke 20 versi terakhir. Log tidak ikut di-backup.
create or replace function public.grc_state_before_update()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  new.revision := coalesce(old.revision, 0) + 1;

  insert into public.grc_backups (
    previous_data,
    previous_public_summary,
    previous_revision,
    previous_updated_by,
    previous_updated_by_name,
    previous_updated_at
  ) values (
    coalesce(old.data, '{}'::jsonb) - 'log',
    old.public_summary,
    coalesce(old.revision, 0),
    old.updated_by,
    old.updated_by_name,
    old.updated_at
  );

  delete from public.grc_backups
   where id not in (
     select id
       from public.grc_backups
      order by created_at desc, id desc
      limit 20
   );

  return new;
end;
$$;

drop trigger if exists grc_state_before_update on public.grc_state;
create trigger grc_state_before_update
before update on public.grc_state
for each row execute function public.grc_state_before_update();

-- Trigger timestamp (tetap dipakai).
drop trigger if exists grc_state_touch_updated_at on public.grc_state;
create trigger grc_state_touch_updated_at
before update on public.grc_state
for each row execute function public.touch_updated_at();

-- ============================================================
-- 3. RLS DATA TERKOMIT
-- ============================================================
alter table public.grc_state enable row level security;

drop policy if exists grc_state_select on public.grc_state;
create policy grc_state_select on public.grc_state
for select to authenticated
using (public.has_grc_access());

drop policy if exists grc_state_insert on public.grc_state;
create policy grc_state_insert on public.grc_state
for insert to authenticated
with check (public.has_grc_access());

drop policy if exists grc_state_update on public.grc_state;
create policy grc_state_update on public.grc_state
for update to authenticated
using (public.has_grc_access())
with check (public.has_grc_access());

grant select, insert, update on public.grc_state to authenticated;
revoke all on public.grc_state from anon;

-- ============================================================
-- 4. SUBMIT DRAFT (semua user aktif GRC; revision dicek server-side)
-- ============================================================
create or replace function public.grc_submit_draft(
  p_data jsonb,
  p_public_summary jsonb,
  p_expected_revision bigint,
  p_changes jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  current_row public.grc_state%rowtype;
  new_data jsonb;
  actor_name text;
  actor_username text;
  actor_role text;
  log_entry jsonb;
  new_summary jsonb;
  result_row public.grc_state%rowtype;
begin
  if not public.has_grc_access() then
    raise exception using message = 'not_authorized', errcode = 'P0001';
  end if;

  select * into current_row
    from public.grc_state
   where id = 'main'
     for update;
  if not found then
    raise exception using message = 'grc_state_missing', errcode = 'P0001';
  end if;

  if current_row.revision <> coalesce(p_expected_revision, -1) then
    raise exception using message = 'revision_conflict', errcode = 'P0001';
  end if;

  select p.name, p.username, p.role
    into actor_name, actor_username, actor_role
    from public.profiles p
   where p.id = auth.uid()
     and p.status = 'active';
  if not found then
    raise exception using message = 'profile_missing', errcode = 'P0001';
  end if;

  new_data := coalesce(p_data, '{}'::jsonb);
  new_data := jsonb_set(new_data, '{meta}', coalesce(new_data -> 'meta', '{}'::jsonb), true);
  new_data := jsonb_set(new_data, '{meta,updated}', to_jsonb(now()), true);

  log_entry := jsonb_build_object(
    'id', 'log-' || extract(epoch from clock_timestamp())::bigint::text || '-' || substr(md5(random()::text), 1, 6),
    'at', now(),
    'user', actor_name,
    'username', actor_username,
    'role', actor_role,
    'changes', coalesce(p_changes, '[]'::jsonb)
  );

  -- Log server selalu mempertahankan log yang sudah ada dan menambah entri baru.
  new_data := jsonb_set(
    new_data,
    '{log}',
    coalesce(current_row.data -> 'log', '[]'::jsonb) || jsonb_build_array(log_entry),
    true
  );

  new_summary := jsonb_set(
    coalesce(p_public_summary, '{}'::jsonb),
    '{updatedAt}',
    to_jsonb(now()),
    true
  );

  update public.grc_state
     set data = new_data,
         public_summary = new_summary,
         updated_by = auth.uid(),
         updated_by_name = actor_name
   where id = 'main';

  delete from public.grc_drafts where user_id = auth.uid();

  select * into result_row from public.grc_state where id = 'main';
  return jsonb_build_object(
    'revision', result_row.revision,
    'updated_at', result_row.updated_at,
    'data', result_row.data
  );
end;
$$;

revoke all on function public.grc_submit_draft(jsonb, jsonb, bigint, jsonb) from public;
grant execute on function public.grc_submit_draft(jsonb, jsonb, bigint, jsonb) to authenticated;

-- ============================================================
-- 5. RESET LOG (Admin/Super User, aksi administratif langsung)
-- ============================================================
create or replace function public.grc_clear_log()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  actor_name text;
  result_row public.grc_state%rowtype;
begin
  if not public.is_emira_admin() then
    raise exception using message = 'not_authorized', errcode = 'P0001';
  end if;

  select p.name into actor_name
    from public.profiles p
   where p.id = auth.uid()
     and p.status = 'active';
  if not found then
    raise exception using message = 'profile_missing', errcode = 'P0001';
  end if;

  update public.grc_state
     set data = jsonb_set(data, '{log}', '[]'::jsonb, true),
         updated_by = auth.uid(),
         updated_by_name = actor_name
   where id = 'main';

  select * into result_row from public.grc_state where id = 'main';
  return jsonb_build_object(
    'revision', result_row.revision,
    'updated_at', result_row.updated_at,
    'data', result_row.data
  );
end;
$$;

revoke all on function public.grc_clear_log() from public;
grant execute on function public.grc_clear_log() to authenticated;

-- ============================================================
-- 6. RESTORE BACKUP (hanya Super User)
-- ============================================================
create or replace function public.grc_restore_backup(p_backup_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  backup_row public.grc_backups%rowtype;
  current_row public.grc_state%rowtype;
  actor_name text;
  new_data jsonb;
  new_summary jsonb;
  restore_entry jsonb;
  result_row public.grc_state%rowtype;
begin
  if not public.is_emira_superuser() then
    raise exception using message = 'not_authorized', errcode = 'P0001';
  end if;

  select p.name into actor_name
    from public.profiles p
   where p.id = auth.uid()
     and p.status = 'active';
  if not found then
    raise exception using message = 'profile_missing', errcode = 'P0001';
  end if;

  select * into backup_row from public.grc_backups where id = p_backup_id;
  if not found then
    raise exception using message = 'backup_not_found', errcode = 'P0001';
  end if;

  select * into current_row
    from public.grc_state
   where id = 'main'
     for update;
  if not found then
    raise exception using message = 'grc_state_missing', errcode = 'P0001';
  end if;

  new_data := coalesce(backup_row.previous_data, '{}'::jsonb);
  new_data := jsonb_set(new_data, '{meta}', coalesce(new_data -> 'meta', '{}'::jsonb), true);
  new_data := jsonb_set(new_data, '{meta,updated}', to_jsonb(now()), true);

  restore_entry := jsonb_build_object(
    'id', 'restore-' || extract(epoch from clock_timestamp())::bigint::text || '-' || substr(md5(random()::text), 1, 6),
    'at', now(),
    'user', actor_name,
    'username', '',
    'role', 'superuser',
    'changes', jsonb_build_array(
      'Data direstore ke backup ' || to_char(coalesce(backup_row.previous_updated_at, backup_row.created_at), 'DD-MM-YYYY HH24:MI') ||
      ' (revision ' || backup_row.previous_revision::text || ').'
    )
  );

  -- Log saat ini tidak di-rollback; entri restore ditambahkan.
  new_data := jsonb_set(
    new_data,
    '{log}',
    coalesce(current_row.data -> 'log', '[]'::jsonb) || jsonb_build_array(restore_entry),
    true
  );

  new_summary := jsonb_set(
    coalesce(backup_row.previous_public_summary, '{}'::jsonb),
    '{updatedAt}',
    to_jsonb(now()),
    true
  );

  update public.grc_state
     set data = new_data,
         public_summary = new_summary,
         updated_by = auth.uid(),
         updated_by_name = actor_name
   where id = 'main';

  -- Draft milik Super User yang melakukan restore dibersihkan.
  delete from public.grc_drafts where user_id = auth.uid();

  select * into result_row from public.grc_state where id = 'main';
  return jsonb_build_object(
    'revision', result_row.revision,
    'updated_at', result_row.updated_at,
    'data', result_row.data
  );
end;
$$;

revoke all on function public.grc_restore_backup(bigint) from public;
grant execute on function public.grc_restore_backup(bigint) to authenticated;

-- ============================================================
-- 7. PREVIEW PUBLIK DAN REALTIME
-- ============================================================
create or replace view public.grc_public_dashboard as
select id, public_summary, updated_at
  from public.grc_state
 where id = 'main';

grant select on public.grc_public_dashboard to anon, authenticated;

do $$
begin
  if not exists (
    select 1
      from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'grc_state'
  ) then
    alter publication supabase_realtime add table public.grc_state;
  end if;
end
$$;

notify pgrst, 'reload schema';
