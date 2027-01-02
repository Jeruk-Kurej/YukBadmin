-- Berapa kali halaman toko dibuka, untuk Statistik pengunjung.
--
-- Terpisah dari product_events karena kunjungan ini milik tokonya, bukan satu
-- produk. Dihitung mulai file ini dijalankan. Aman dijalankan ulang.

begin;

create table if not exists public.shop_visits (
  id bigint generated always as identity primary key,
  shop_id text not null references public.shops (id) on delete cascade,
  user_id uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists shop_visits_shop_idx
  on public.shop_visits (shop_id, created_at);
create index if not exists shop_visits_user_idx
  on public.shop_visits (user_id);

-- Tanpa policy dan tanpa hak: hanya fungsi di bawah yang menyentuh tabel ini.
alter table public.shop_visits enable row level security;
revoke all on public.shop_visits from anon, authenticated;

-- Yang tidak dihitung: toko yang tidak tampil ke pemain, pemilik yang melihat
-- tokonya sendiri, dan akun yang sama dalam 10 detik.
create or replace function public.record_shop_visit(p_shop text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
begin
  if not public.shop_is_listed(p_shop) or public.is_shop_owner(p_shop) then
    return;
  end if;
  if v_user is not null and exists (
    select 1 from public.shop_visits
    where shop_id = p_shop and user_id = v_user
      and created_at > now() - interval '10 seconds'
  ) then
    return;
  end if;
  insert into public.shop_visits (shop_id, user_id) values (p_shop, v_user);
end $$;

revoke all on function public.record_shop_visit(text) from public;
grant execute on function public.record_shop_visit(text) to anon, authenticated;

-- Sama dengan statistik_mingguan, ditambah 'visits' untuk semua paket.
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
  v_visits bigint;
begin
  select count(*) into v_visits from public.shop_visits
    where shop_id = p_shop and created_at > now() - make_interval(days => p_days);
  if v_level = 'basic' then
    v_all := v_all || '{"top_products": [], "weekly": [], "sources": []}'::jsonb;
  else
    v_all := v_all || jsonb_build_object('weekly', public.shop_weekly(p_shop));
  end if;
  return v_all || jsonb_build_object('level', v_level, 'visits', v_visits);
end;
$$;
revoke all on function public.shop_stats(text, integer) from public, anon;
grant execute on function public.shop_stats(text, integer) to authenticated;

commit;
