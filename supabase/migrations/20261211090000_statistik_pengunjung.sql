-- Statistik Pengunjung toko.
--
-- Pemain mencatat dua jenis kejadian lewat fungsi (tidak ada akses tabel
-- langsung): "tekan" (membuka produk) dan "kontak" (menekan WhatsApp), satu
-- baris per kejadian. Tayangan hanya dihitung per produk, per sumber, per
-- hari supaya tabel tidak membengkak. Toko hanya membaca ringkasan lewat
-- shop_stats() dan shop_interested(); baris mentah tidak bisa dibaca siapa pun.
--
-- Nama pengguna hanya keluar lewat shop_interested() untuk pengguna yang
-- menyalakan profiles.share_interest (mati secara bawaan).

begin;

alter table public.profiles
  add column if not exists share_interest boolean not null default false;

create table if not exists public.product_events (
  id bigint generated always as identity primary key,
  product_id text not null references public.products (id) on delete cascade,
  shop_id text not null references public.shops (id) on delete cascade,
  kind text not null check (kind in ('tekan', 'kontak')),
  source text not null check (source in ('beranda', 'perlengkapan', 'saran', 'artikel', 'toko')),
  user_id uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists product_events_shop_idx
  on public.product_events (shop_id, created_at);
create index if not exists product_events_dedupe_idx
  on public.product_events (product_id, user_id, kind, created_at);

create table if not exists public.product_impressions (
  product_id text not null references public.products (id) on delete cascade,
  shop_id text not null references public.shops (id) on delete cascade,
  source text not null check (source in ('beranda', 'perlengkapan', 'saran', 'artikel', 'toko')),
  day date not null default current_date,
  count integer not null default 0,
  primary key (product_id, source, day)
);

create index if not exists product_impressions_shop_idx
  on public.product_impressions (shop_id, day);

-- Tanpa policy dan tanpa hak: hanya fungsi di bawah yang menyentuh tabel ini.
alter table public.product_events enable row level security;
alter table public.product_impressions enable row level security;
revoke all on public.product_events from anon, authenticated;
revoke all on public.product_impressions from anon, authenticated;

-- Mencatat satu kejadian. Produk yang tidak tampil ke pemain (toko tidak
-- aktif, tersembunyi, atau di atas batas paket) diabaikan diam-diam, begitu
-- juga kejadian identik dari pengguna yang sama dalam 10 detik.
create or replace function public.record_product_event(
  p_product text,
  p_kind text,
  p_source text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_shop text;
  v_user uuid := auth.uid();
begin
  if p_kind not in ('tekan', 'kontak')
    or p_source not in ('beranda', 'perlengkapan', 'saran', 'artikel', 'toko') then
    raise exception 'Jenis atau sumber tidak dikenal';
  end if;
  if not public.product_is_visible(p_product) then
    return;
  end if;
  if v_user is not null and exists (
    select 1 from public.product_events
    where product_id = p_product and user_id = v_user and kind = p_kind
      and created_at > now() - interval '10 seconds'
  ) then
    return;
  end if;
  select shop_id into v_shop from public.products where id = p_product;
  insert into public.product_events (product_id, shop_id, kind, source, user_id)
  values (p_product, v_shop, p_kind, p_source, v_user);
end $$;

revoke all on function public.record_product_event(text, text, text) from public;
grant execute on function public.record_product_event(text, text, text) to anon, authenticated;

-- Mencatat tayangan berkelompok: [{"product_id": "...", "source": "..."}].
-- Maksimal 50 baris per panggilan; setiap baris menambah 1 ke penghitung hari ini.
create or replace function public.record_impressions(p_rows jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) > 50 then
    raise exception 'Maksimal 50 baris per panggilan';
  end if;
  insert into public.product_impressions (product_id, shop_id, source, count)
  select r.product_id, p.shop_id, r.source, count(*)
  from jsonb_to_recordset(p_rows) as r(product_id text, source text)
  join public.products p on p.id = r.product_id
  where public.product_is_visible(p.id)
  group by r.product_id, p.shop_id, r.source
  on conflict (product_id, source, day)
  do update set count = public.product_impressions.count + excluded.count;
end $$;

revoke all on function public.record_impressions(jsonb) from public;
grant execute on function public.record_impressions(jsonb) to anon, authenticated;

-- Ringkasan untuk pemilik toko atau admin.
create or replace function public.shop_stats(p_shop text, p_days integer default 30)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_from timestamptz := now() - make_interval(days => p_days);
  v_imp bigint;
  v_taps bigint;
  v_contacts bigint;
begin
  if not (public.is_shop_owner(p_shop) or public.is_admin()) then
    raise exception 'Tidak diizinkan';
  end if;
  select coalesce(sum(count), 0) into v_imp from public.product_impressions
    where shop_id = p_shop and day > v_from::date;
  select count(*) filter (where kind = 'tekan'), count(*) filter (where kind = 'kontak')
    into v_taps, v_contacts from public.product_events
    where shop_id = p_shop and created_at > v_from;
  return jsonb_build_object(
    'impressions', v_imp,
    'taps', v_taps,
    'contacts', v_contacts,
    'top_products', coalesce((
      select jsonb_agg(t order by t.taps desc, t.contacts desc) from (
        select e.product_id, p.name,
          count(*) filter (where e.kind = 'tekan') as taps,
          count(*) filter (where e.kind = 'kontak') as contacts
        from public.product_events e
        join public.products p on p.id = e.product_id
        where e.shop_id = p_shop and e.created_at > v_from
        group by e.product_id, p.name
        order by count(*) filter (where e.kind = 'tekan') desc,
          count(*) filter (where e.kind = 'kontak') desc
        limit 5
      ) t
    ), '[]'::jsonb),
    'weekly', coalesce((
      select jsonb_agg(w order by w.week_start) from (
        select week_start,
          sum(impressions) as impressions, sum(taps) as taps, sum(contacts) as contacts
        from (
          select date_trunc('week', day)::date as week_start,
            sum(count)::bigint as impressions, 0::bigint as taps, 0::bigint as contacts
          from public.product_impressions
          where shop_id = p_shop and day > v_from::date
          group by 1
          union all
          select date_trunc('week', created_at)::date,
            0::bigint,
            count(*) filter (where kind = 'tekan'),
            count(*) filter (where kind = 'kontak')
          from public.product_events
          where shop_id = p_shop and created_at > v_from
          group by 1
        ) u
        group by week_start
      ) w
    ), '[]'::jsonb),
    'sources', coalesce((
      select jsonb_agg(s order by s.taps desc) from (
        select source, count(*) as taps from public.product_events
        where shop_id = p_shop and kind = 'tekan' and created_at > v_from
        group by source
      ) s
    ), '[]'::jsonb)
  );
end $$;

revoke all on function public.shop_stats(text, integer) from public, anon;
grant execute on function public.shop_stats(text, integer) to authenticated;

-- Peminat: hanya pengguna yang menyalakan share_interest. Hanya nama dan
-- jumlah tekan; email, nomor HP, dan PB tidak pernah ikut.
create or replace function public.shop_interested(p_shop text)
returns table (name text, taps bigint)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not (public.is_shop_owner(p_shop) or public.is_admin()) then
    raise exception 'Tidak diizinkan';
  end if;
  return query
    select pr.name, count(*)::bigint
    from public.product_events e
    join public.profiles pr on pr.id = e.user_id
    where e.shop_id = p_shop and e.kind = 'tekan' and pr.share_interest
      and e.created_at > now() - interval '30 days'
    group by pr.id, pr.name
    order by count(*) desc, pr.name;
end $$;

revoke all on function public.shop_interested(text) from public, anon;
grant execute on function public.shop_interested(text) to authenticated;

commit;
