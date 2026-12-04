-- YukBadmin: peran admin dan artikel (Tips, Edukasi). Fase 1 dari desain
-- "Komunitas dan pendapatan" (2 Desember 2026).
--
-- - admins: daftar akun admin. Diisi manual lewat SQL Editor oleh tim,
--   tidak lewat app dan tidak ditulis di repo:
--     insert into public.admins (user_id)
--     select id from auth.users where email = '<email admin>';
-- - is_admin(): dipakai app (rpc) dan policy di bawah.
-- - articles: Tips dan Edukasi. Pemain dan pengunjung hanya membaca yang
--   tidak diturunkan; hanya admin yang menulis.
--
-- Aman dijalankan ulang.

begin;

-- ---------------------------------------------------------------------------
-- Admin
-- ---------------------------------------------------------------------------

create table if not exists public.admins (
  user_id uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

alter table public.admins enable row level security;

-- Admin hanya bisa melihat barisnya sendiri; tidak ada tulis lewat API.
drop policy if exists admins_select_own on public.admins;
create policy admins_select_own on public.admins
  for select to authenticated
  using (user_id = auth.uid());

revoke all on public.admins from anon, authenticated;
grant select on public.admins to authenticated;

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Artikel
-- ---------------------------------------------------------------------------

create table if not exists public.articles (
  id text primary key default public.new_id('artikel'),
  kind text not null check (kind in ('tips', 'edukasi')),
  topic text not null check (
    (kind = 'tips' and topic in ('teknik', 'fisik', 'strategi', 'mental'))
    or (kind = 'edukasi' and topic in ('raket', 'sepatu', 'senar', 'grip', 'kok'))
  ),
  title text not null check (char_length(title) between 1 and 80),
  summary text not null check (char_length(summary) between 1 and 160),
  body text not null check (char_length(body) between 1 and 4000),
  -- Sumber: kosong keduanya, atau terisi keduanya dengan tautan https.
  source_name text check (source_name is null or char_length(source_name) between 1 and 80),
  source_url text check (source_url is null or source_url ~ '^https://'),
  author text not null default 'Tim YukBadmin' check (char_length(author) between 1 and 80),
  published_at timestamptz not null default now(),
  hidden boolean not null default false,
  created_by uuid references auth.users (id) on delete set null default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint articles_source_pair check ((source_name is null) = (source_url is null))
);

create index if not exists articles_published_idx
  on public.articles (kind, published_at desc);

drop trigger if exists articles_touch on public.articles;
create trigger articles_touch before update on public.articles
  for each row execute function public.touch_updated_at();

alter table public.articles enable row level security;

drop policy if exists articles_select on public.articles;
create policy articles_select on public.articles
  for select to anon, authenticated
  using (not hidden or public.is_admin());

drop policy if exists articles_admin_insert on public.articles;
create policy articles_admin_insert on public.articles
  for insert to authenticated
  with check (public.is_admin());

drop policy if exists articles_admin_update on public.articles;
create policy articles_admin_update on public.articles
  for update to authenticated
  using (public.is_admin())
  with check (public.is_admin());

drop policy if exists articles_admin_delete on public.articles;
create policy articles_admin_delete on public.articles
  for delete to authenticated
  using (public.is_admin());

grant select on public.articles to anon;
grant select, insert, update, delete on public.articles to authenticated;

commit;
