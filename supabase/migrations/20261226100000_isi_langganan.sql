-- Isi langganan PB dan toko (25 Desember 2026).
--
-- - Foto catatan yang dibaca AI: PB Gratis dapat 5 foto percobaan, sekali
--   saja. PB Plus bebas, dengan batas pengaman 100 foto per bulan. Angkanya di
--   pb_plus_config, jadi bisa diubah tanpa merilis app.
-- - Statistik toko mengikuti paketnya: Basic melihat angka dasar, Plus
--   melihat statistik lengkap, Pro juga melihat nama peminat.
--
-- Jalankan sebelum memasang ulang Edge Function baca-catatan. Aman dijalankan
-- dua kali.

begin;

-- ---------------------------------------------------------------------------
-- Foto catatan
-- ---------------------------------------------------------------------------

insert into public.pb_plus_config (key, value) values
  ('notes_free', 5),
  ('notes_plus', 100)
on conflict (key) do nothing;

-- Satu baris per foto yang dikirim ke AI. Fotonya sendiri tidak disimpan.
create table if not exists public.note_scans (
  id bigint generated always as identity primary key,
  pb_id text not null references public.pbs (id) on delete cascade,
  user_id uuid references auth.users (id) on delete set null,
  -- False kalau gagal dibaca: tidak mengurangi jatah.
  ok boolean not null default true,
  created_at timestamptz not null default now()
);
create index if not exists note_scans_pb_idx on public.note_scans (pb_id, created_at);
alter table public.note_scans enable row level security;
revoke all on public.note_scans from anon, authenticated;

-- Foto yang terpakai: sejak awal untuk PB Gratis, bulan ini untuk PB Plus.
create or replace function public.note_scans_used(p_pb text, p_plus boolean)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::integer from public.note_scans
   where pb_id = p_pb and ok
     and (not p_plus or created_at >=
       date_trunc('month', now() at time zone 'Asia/Jakarta') at time zone 'Asia/Jakarta');
$$;
revoke all on function public.note_scans_used(text, boolean) from public, anon, authenticated;

-- Memakai satu jatah sebelum fotonya dibaca. Dipanggil Edge Function
-- baca-catatan dengan token pengurus. App versi lama tidak mengirim p_pb;
-- yang dihitung PB yang pertama ia urus.
create or replace function public.claim_note_scan(p_pb text default null)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_pb text := p_pb;
  v_plus boolean;
  v_id bigint;
begin
  if v_pb is null then
    select id into v_pb from public.pbs
     where public.is_pb_manager(id) order by created_at, id limit 1;
  end if;
  if v_pb is null or not public.is_pb_manager(v_pb) then
    raise exception 'Hanya pengurus PB yang bisa membaca foto catatan.' using errcode = '42501';
  end if;
  -- Dikunci supaya dua foto bersamaan tidak melewati batas.
  select coalesce(plan_until > now(), false) into v_plus
    from public.pbs where id = v_pb for update;
  -- Yang gagal tidak mengurangi jatah, tapi tetap memakai AI.
  if (select count(*) from public.note_scans
       where pb_id = v_pb and created_at > now() - interval '1 day') >= 60 then
    raise exception 'Terlalu banyak foto hari ini. Coba lagi besok atau tempel teksnya.'
      using errcode = 'P0001';
  end if;
  if v_plus and public.note_scans_used(v_pb, true) >= public.pb_plus_setting('notes_plus') then
    raise exception 'Sudah % foto bulan ini. Coba lagi bulan depan atau tempel teksnya.',
      public.pb_plus_setting('notes_plus') using errcode = 'P0001';
  elsif not v_plus and public.note_scans_used(v_pb, false) >= public.pb_plus_setting('notes_free') then
    raise exception 'Foto percobaanmu sudah habis. Naik ke PB Plus atau tempel teksnya.'
      using errcode = 'P0001';
  end if;
  insert into public.note_scans (pb_id, user_id) values (v_pb, auth.uid())
  returning id into v_id;
  return v_id;
end;
$$;
revoke all on function public.claim_note_scan(text) from public, anon;
grant execute on function public.claim_note_scan(text) to authenticated;

-- Foto gagal dibaca: jatahnya kembali. Hanya untuk Edge Function, supaya
-- pengurus tidak bisa mengembalikan jatahnya sendiri.
create or replace function public.release_note_scan(p_id bigint)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.note_scans set ok = false where id = p_id;
$$;
revoke all on function public.release_note_scan(bigint) from public, anon, authenticated;
grant execute on function public.release_note_scan(bigint) to service_role;

-- Sama dengan 20261212090000_pb_plus.sql, ditambah jatah foto.
create or replace function public.pb_plus_status(p_pb text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_until timestamptz;
  v_plus boolean;
  v_since timestamptz;
  v_limit integer := public.pb_plus_setting('member_limit');
  v_grace integer := public.pb_plus_setting('grace_days');
begin
  if not (public.is_pb_manager(p_pb) or public.is_admin()) then
    raise exception 'Hanya pengurus PB yang bisa melihat paketnya.' using errcode = '42501';
  end if;
  select plan_until into v_until from public.pbs where id = p_pb;
  if not found then
    raise exception 'PB tidak ditemukan.' using errcode = 'P0002';
  end if;
  v_plus := v_until is not null and v_until > now();
  v_since := public.pb_refresh_limit(p_pb);
  return jsonb_build_object(
    'plus', v_plus,
    'plan_until', v_until,
    'active_members', public.pb_active_members(p_pb),
    'member_limit', v_limit,
    'grace_until', case when v_since is null then null
      else v_since + make_interval(days => v_grace) end,
    'blocked', v_since is not null and now() >= v_since + make_interval(days => v_grace),
    'price_month', public.pb_plus_setting('price_month'),
    'price_year', public.pb_plus_setting('price_year'),
    'managers_free', public.pb_plus_setting('managers_free'),
    'managers_plus', public.pb_plus_setting('managers_plus'),
    'notes_free', public.pb_plus_setting('notes_free'),
    'notes_plus', public.pb_plus_setting('notes_plus'),
    'notes_used', public.note_scans_used(p_pb, v_plus)
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- Statistik toko per paket
-- ---------------------------------------------------------------------------

-- 'basic', 'plus', atau 'pro'. Kesepakatan khusus dan toko tanpa penawaran
-- lunas mengikuti batas produknya. Paket yang habis kembali ke angka dasar.
create or replace function public.shop_stats_level(p_shop text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when s.subscribed_until is null or s.subscribed_until <= now() then 'basic'
    when o.plan in ('basic', 'plus', 'pro') then o.plan
    when s.max_products >= 25 then 'pro'
    when s.max_products >= 10 then 'plus'
    else 'basic'
  end
  from public.shops s
  left join lateral (
    select plan from public.shop_offers
     where shop_id = s.id and status = 'lunas'
     order by paid_at desc nulls last limit 1
  ) o on true
  where s.id = p_shop;
$$;
revoke all on function public.shop_stats_level(text) from public, anon, authenticated;

-- Hitungan yang lama tetap dipakai; sekarang hanya bisa dipanggil dari dalam.
do $$
begin
  if to_regprocedure('public.shop_stats_full(text, integer)') is null then
    alter function public.shop_stats(text, integer) rename to shop_stats_full;
  end if;
  if to_regprocedure('public.shop_interested_full(text)') is null then
    alter function public.shop_interested(text) rename to shop_interested_full;
  end if;
end;
$$;
revoke all on function public.shop_stats_full(text, integer) from public, anon, authenticated;
revoke all on function public.shop_interested_full(text) from public, anon, authenticated;

create or replace function public.shop_stats(p_shop text, p_days integer default 30)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  -- Yang ditolak bukan pemilik atau admin.
  v_all jsonb := public.shop_stats_full(p_shop, p_days);
  v_level text := case when public.is_admin() then 'pro'
    else public.shop_stats_level(p_shop) end;
begin
  if v_level = 'basic' then
    v_all := v_all || '{"top_products": [], "weekly": [], "sources": []}'::jsonb;
  end if;
  return v_all || jsonb_build_object('level', v_level);
end;
$$;
revoke all on function public.shop_stats(text, integer) from public, anon;
grant execute on function public.shop_stats(text, integer) to authenticated;

create or replace function public.shop_interested(p_shop text)
returns table (name text, taps bigint)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  return query
    select i.name, i.taps from public.shop_interested_full(p_shop) i
     where public.is_admin() or public.shop_stats_level(p_shop) = 'pro';
end;
$$;
revoke all on function public.shop_interested(text) from public, anon;
grant execute on function public.shop_interested(text) to authenticated;

commit;
