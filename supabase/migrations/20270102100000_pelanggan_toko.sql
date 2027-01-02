-- Pelanggan toko (2 Januari 2027): catatan servis raket, riwayat pelanggan,
-- pengingat waktunya ganti, dan daftar tunggu stok. Sekaligus batas produk
-- baru: Plus 25, Pro 50 (Basic tetap 5).
--
-- - Nomor dan nama pelanggan hanya bisa dibaca pemilik tokonya. Admin pun
--   tidak. Semuanya ikut terhapus saat tokonya dihapus.
-- - Izin dipisah: kabar raket jadi dan kabar stok selalu boleh dikirim,
--   tawaran hanya ke yang mengizinkan (promo_ok).
-- - Jatah catatan servis: 10 per bulan di paket Basic dan Plus, bebas di Pro.
--   Dihitung saat dicatat, jadi menghapus catatan tidak menambah jatah.
--   Catatan pembelian dan daftar tunggu hanya untuk Pro. Setelah turun dari
--   Pro, catatan lama tetap bisa dibaca dan dikabari.
--
-- Aman dijalankan ulang.

begin;

create or replace function public.owns_shop(p_shop text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.shops where id = p_shop and owner_id = auth.uid()
  );
$$;
revoke all on function public.owns_shop(text) from public, anon;
grant execute on function public.owns_shop(text) to authenticated;

-- ---------------------------------------------------------------------------
-- Tabel
-- ---------------------------------------------------------------------------

create table if not exists public.shop_customers (
  id text primary key default public.new_id('pelanggan'),
  shop_id text not null references public.shops (id) on delete cascade,
  name text not null check (char_length(name) between 2 and 60),
  phone text not null check (phone ~ '^62[0-9]{8,13}$'),
  promo_ok boolean not null default false,
  created_at timestamptz not null default now(),
  unique (shop_id, phone),
  unique (shop_id, id)
);

-- Satu baris per raket yang masuk. Barang yang dibeli (grip, shuttlecock)
-- memakai tabel yang sama dan langsung berstatus diambil.
create table if not exists public.shop_services (
  id text primary key default public.new_id('servis'),
  shop_id text not null,
  customer_id text not null,
  kind text not null default 'senar' check (kind in ('senar', 'grip', 'shuttlecock')),
  item text not null check (char_length(item) between 1 and 60),
  racket text not null default '' check (char_length(racket) <= 60),
  tension numeric(4, 1) check (tension is null or tension between 10 and 40),
  price integer check (price is null or price between 0 and 100000000),
  note text not null default '' check (char_length(note) <= 200),
  received_at timestamptz not null default now(),
  promised_at timestamptz,
  done_at timestamptz,
  notified_at timestamptz,
  taken_at timestamptz,
  -- Diingatkan ganti setelah berapa bulan. 0: jangan diingatkan.
  remind_months smallint not null default 3 check (remind_months between 0 and 12),
  remind_after timestamptz,
  created_at timestamptz not null default now(),
  foreign key (shop_id, customer_id)
    references public.shop_customers (shop_id, id) on delete cascade,
  check (kind <> 'senar' or tension is not null)
);
create index if not exists shop_services_shop_idx
  on public.shop_services (shop_id, received_at desc);
create index if not exists shop_services_customer_idx
  on public.shop_services (shop_id, customer_id);

create table if not exists public.shop_waits (
  id text primary key default public.new_id('tunggu'),
  shop_id text not null references public.shops (id) on delete cascade,
  customer_id text not null,
  -- Kosong untuk barang yang ditulis sendiri.
  product_id text references public.products (id) on delete set null,
  item text not null check (char_length(item) between 2 and 80),
  variant text not null default '' check (char_length(variant) <= 30),
  -- Barang yang ditulis sendiri ditandai ada oleh toko.
  available_at timestamptz,
  notified_at timestamptz,
  created_at timestamptz not null default now(),
  foreign key (shop_id, customer_id)
    references public.shop_customers (shop_id, id) on delete cascade
);
create index if not exists shop_waits_shop_idx on public.shop_waits (shop_id, created_at);
create index if not exists shop_waits_product_idx on public.shop_waits (product_id);

create table if not exists public.shop_service_usage (
  shop_id text not null references public.shops (id) on delete cascade,
  month date not null,
  used integer not null default 0,
  primary key (shop_id, month)
);

alter table public.shop_customers enable row level security;
alter table public.shop_services enable row level security;
alter table public.shop_waits enable row level security;
alter table public.shop_service_usage enable row level security;

revoke all on public.shop_customers, public.shop_services, public.shop_waits,
  public.shop_service_usage from anon, authenticated;
grant select, insert, update, delete
  on public.shop_customers, public.shop_services, public.shop_waits to authenticated;
grant select on public.shop_service_usage to authenticated;

do $$
declare
  t text;
begin
  foreach t in array array['shop_customers', 'shop_services', 'shop_waits'] loop
    execute format('drop policy if exists %I on public.%I', t || '_pemilik', t);
    execute format(
      'create policy %I on public.%I for all to authenticated '
      'using (public.owns_shop(shop_id)) with check (public.owns_shop(shop_id))',
      t || '_pemilik', t);
  end loop;
end $$;
drop policy if exists shop_service_usage_pemilik on public.shop_service_usage;
create policy shop_service_usage_pemilik on public.shop_service_usage
  for select to authenticated using (public.owns_shop(shop_id));

-- ---------------------------------------------------------------------------
-- Jatah dan paket
-- ---------------------------------------------------------------------------

-- Berapa catatan servis per bulan di luar paket Pro. Sama dengan
-- freeServicesPerMonth di app.
create or replace function public.shop_service_limit()
returns integer
language sql
immutable
set search_path = ''
as $$ select 10 $$;

create or replace function public.shop_services_claim()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_level text;
  v_month date := date_trunc('month', now() at time zone 'Asia/Jakarta')::date;
  v_used integer;
begin
  new.created_at := now();
  if not exists (
    select 1 from public.shops where id = new.shop_id and subscribed_until > now()
  ) then
    raise exception 'Paket tokomu sudah habis. Perpanjang dulu untuk mencatat lagi.'
      using errcode = 'P0001';
  end if;
  v_level := public.shop_stats_level(new.shop_id);
  if new.kind <> 'senar' then
    if v_level <> 'pro' then
      raise exception 'Catatan pembelian ada di paket Pro.' using errcode = 'P0001';
    end if;
    return new;
  end if;
  insert into public.shop_service_usage as u (shop_id, month, used)
  values (new.shop_id, v_month, 1)
  on conflict (shop_id, month) do update set used = u.used + 1
  returning used into v_used;
  if v_level <> 'pro' and v_used > public.shop_service_limit() then
    raise exception 'Jatah % catatan bulan ini sudah habis.', public.shop_service_limit()
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

create or replace function public.shop_waits_claim()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.created_at := now();
  if public.shop_stats_level(new.shop_id) <> 'pro' then
    raise exception 'Daftar tunggu stok ada di paket Pro.' using errcode = 'P0001';
  end if;
  if new.product_id is not null and not exists (
    select 1 from public.products where id = new.product_id and shop_id = new.shop_id
  ) then
    raise exception 'Produk ini bukan dari tokomu.' using errcode = '42501';
  end if;
  return new;
end;
$$;

-- Toko, jenis, dan waktu dicatatnya tidak bisa diganti, supaya jatah dan
-- paketnya tidak bisa diakali.
create or replace function public.shop_services_keep()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.shop_id := old.shop_id;
  new.kind := old.kind;
  new.created_at := old.created_at;
  return new;
end;
$$;

create or replace function public.shop_waits_keep()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.shop_id := old.shop_id;
  new.created_at := old.created_at;
  -- Kosong saat produknya dihapus; selain itu tetap.
  if new.product_id is not null then
    new.product_id := old.product_id;
  end if;
  return new;
end;
$$;

revoke all on function public.shop_service_limit() from public, anon;
revoke all on function public.shop_services_claim() from public, anon, authenticated;
revoke all on function public.shop_waits_claim() from public, anon, authenticated;
revoke all on function public.shop_services_keep() from public, anon, authenticated;
revoke all on function public.shop_waits_keep() from public, anon, authenticated;

drop trigger if exists shop_services_claim on public.shop_services;
create trigger shop_services_claim before insert on public.shop_services
  for each row execute function public.shop_services_claim();
drop trigger if exists shop_services_keep on public.shop_services;
create trigger shop_services_keep before update on public.shop_services
  for each row execute function public.shop_services_keep();
drop trigger if exists shop_waits_claim on public.shop_waits;
create trigger shop_waits_claim before insert on public.shop_waits
  for each row execute function public.shop_waits_claim();
drop trigger if exists shop_waits_keep on public.shop_waits;
create trigger shop_waits_keep before update on public.shop_waits
  for each row execute function public.shop_waits_keep();

-- ---------------------------------------------------------------------------
-- Batas produk baru: Plus 25, Pro 50
-- ---------------------------------------------------------------------------

-- Sama dengan 20261210090000_harga_paket_toko.sql, hanya batasnya.
create or replace function public.admin_send_offer(
  p_shop text,
  p_plan text,
  p_months integer,
  p_discount integer default 0,
  p_note text default null,
  p_monthly_price integer default null,
  p_max_products integer default null
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  price integer;
  max_p integer;
  v_total integer;
  offer_id text;
begin
  if not public.is_admin() then
    raise exception 'Hanya admin yang bisa mengirim penawaran.' using errcode = '42501';
  end if;
  if p_months not in (1, 3, 6) then
    raise exception 'Lama langganan harus 1, 3, atau 6 bulan.' using errcode = '22023';
  end if;
  case p_plan
    when 'basic' then price := 29000; max_p := 5;
    when 'plus' then price := 49000; max_p := 25;
    when 'pro' then price := 99000; max_p := 50;
    when 'khusus' then price := p_monthly_price; max_p := p_max_products;
    else raise exception 'Paket tidak dikenal.' using errcode = '22023';
  end case;
  if price is null or price < 0 or max_p is null or max_p < 1 then
    raise exception 'Isi harga per bulan dan batas produk untuk kesepakatan khusus.' using errcode = '22023';
  end if;
  if coalesce(p_discount, 0) < 0 or coalesce(p_discount, 0) > price * p_months then
    raise exception 'Potongan tidak boleh lebih dari total.' using errcode = '22023';
  end if;
  v_total := price * p_months - coalesce(p_discount, 0);

  if not exists (
    select 1 from public.shops
    where id = p_shop and status in ('menunggu_tinjauan', 'ditawari', 'aktif')
  ) then
    raise exception 'Toko ini tidak sedang mengajukan kerja sama.' using errcode = 'P0002';
  end if;

  update public.shop_offers set status = 'diganti'
   where shop_id = p_shop and status = 'dikirim';
  -- Penawaran ini menanggapi permintaan ganti paket, kalau ada.
  update public.shops
     set plan_request = null, plan_request_note = null, plan_requested_at = null
   where id = p_shop;
  insert into public.shop_offers (shop_id, plan, monthly_price, max_products,
                                  months, discount, total, note)
  values (p_shop, p_plan, price, max_p, p_months, coalesce(p_discount, 0),
          v_total, nullif(left(trim(coalesce(p_note, '')), 300), ''))
  returning id into offer_id;

  if v_total = 0 then
    perform public.activate_offer(offer_id);
  else
    update public.shops set status = 'ditawari', review_note = null
     where id = p_shop and status <> 'aktif';
  end if;
  return offer_id;
end;
$$;

-- Sama dengan 20261226090000_hapus_dan_nonaktif.sql, hanya batasnya.
create or replace function public.renew_shop_plan(p_months integer)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  s public.shops;
  o public.shop_offers;
  v_price integer;
  v_max integer;
  v_id text;
begin
  select * into s from public.shops where owner_id = auth.uid() for update;
  if not found then
    raise exception 'Akun ini belum punya toko.' using errcode = 'P0002';
  end if;
  if p_months not in (1, 3, 6) then
    raise exception 'Lama langganan harus 1, 3, atau 6 bulan.' using errcode = '22023';
  end if;
  if s.hidden or s.delete_at is not null or s.status <> 'aktif' then
    raise exception 'Paket toko ini belum bisa diperpanjang sekarang.' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from public.shop_offers
     where shop_id = s.id and status = 'dikirim' and not self_renewal
       and created_at > now() - interval '7 days'
  ) then
    raise exception 'Ada penawaran dari tim YukBadmin. Jawab penawaran itu dulu.' using errcode = 'P0001';
  end if;
  select * into o from public.shop_offers
   where shop_id = s.id and status = 'lunas' order by paid_at desc nulls last limit 1;
  -- Harga yang sama dengan admin_send_offer.
  case o.plan
    when 'basic' then v_price := 29000; v_max := 5;
    when 'plus' then v_price := 49000; v_max := 25;
    when 'pro' then v_price := 99000; v_max := 50;
    else raise exception 'Paket ini memakai harga khusus. Minta penawaran ke tim YukBadmin.'
      using errcode = 'P0001';
  end case;

  -- Tertekan dua kali, atau kembali dari halaman bayar.
  select id into v_id from public.shop_offers
   where shop_id = s.id and status = 'dikirim' and self_renewal
     and plan = o.plan and months = p_months and monthly_price = v_price
     and created_at > now() - interval '6 days';
  if found then
    return v_id;
  end if;
  update public.shop_offers set status = 'diganti'
   where shop_id = s.id and status = 'dikirim';
  insert into public.shop_offers (shop_id, plan, monthly_price, max_products,
                                  months, discount, total, self_renewal)
  values (s.id, o.plan, v_price, v_max, p_months, 0, v_price * p_months, true)
  returning id into v_id;
  return v_id;
end;
$$;

-- Penawaran yang belum dibayar dan toko yang sedang berlangganan ikut batas
-- baru. Kesepakatan khusus tidak disentuh.
update public.shop_offers
   set max_products = case plan when 'plus' then 25 else 50 end
 where status = 'dikirim' and plan in ('plus', 'pro');

update public.shops s
   set max_products = case o.plan when 'plus' then 25 else 50 end
  from (
    select distinct on (shop_id) shop_id, plan from public.shop_offers
     where status = 'lunas' order by shop_id, paid_at desc nulls last
  ) o
 where o.shop_id = s.id and s.status = 'aktif' and o.plan in ('plus', 'pro')
   and s.max_products < case o.plan when 'plus' then 25 else 50 end;

commit;

-- ---------------------------------------------------------------------------
-- Kapan pengajuan toko ditolak, untuk layar Pengajuan toko
-- ---------------------------------------------------------------------------

alter table public.shops add column if not exists reviewed_at timestamptz;

create or replace function public.stamp_shop_review()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.status = 'ditolak' and old.status is distinct from 'ditolak' then
    new.reviewed_at := now();
  elsif new.status <> 'ditolak' then
    new.reviewed_at := null;
  end if;
  return new;
end;
$$;
revoke all on function public.stamp_shop_review() from public, anon, authenticated;

drop trigger if exists stamp_shop_review on public.shops;
create trigger stamp_shop_review
  before update of status on public.shops
  for each row execute function public.stamp_shop_review();

-- ---------------------------------------------------------------------------
-- Nama peminat ikut paket Plus, tidak hanya Pro
-- ---------------------------------------------------------------------------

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
     where public.is_admin()
        or public.shop_stats_level(p_shop) in ('plus', 'pro');
end;
$$;
revoke all on function public.shop_interested(text) from public, anon;
grant execute on function public.shop_interested(text) to authenticated;
