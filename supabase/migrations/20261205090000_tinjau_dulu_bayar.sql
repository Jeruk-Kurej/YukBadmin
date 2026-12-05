-- Ditinjau dulu, bayar belakangan (5 Desember 2026).
--
-- Lomba: penyelenggara mengajukan (dengan poster), admin menyetujui atau
-- menolak dengan alasan, lalu penyelenggara membayar promosi. Lomba yang
-- disetujui dan tidak dibayar 7 hari dianggap kedaluwarsa.
--
-- Toko partner: tanpa kode undangan. Pemilik mengajukan kerja sama, admin
-- bernegosiasi lewat WhatsApp lalu mengirim penawaran (Basic, Plus, Pro,
-- atau Khusus), pemilik membayar, toko aktif dengan batas produk sesuai
-- penawaran. Toko lama tetap aktif dengan batas 25 produk.
--
-- Aman dijalankan ulang.

begin;

-- ---------------------------------------------------------------------------
-- Lomba
-- ---------------------------------------------------------------------------

alter table public.competitions
  add column if not exists poster_url text
    check (poster_url is null or poster_url ~ '^https://'),
  add column if not exists review_note text
    check (review_note is null or char_length(review_note) <= 300),
  add column if not exists approved_at timestamptz;

alter table public.competitions drop constraint if exists competitions_status_check;
alter table public.competitions
  add constraint competitions_status_check check (status in (
    'menunggu_tinjauan', 'ditolak', 'menunggu_bayar', 'dibatalkan',
    'tayang', 'diturunkan'
  ));
alter table public.competitions alter column status set default 'menunggu_tinjauan';

-- Lomba lama yang menunggu bayar dianggap sudah disetujui hari ini.
update public.competitions
   set approved_at = now()
 where status = 'menunggu_bayar' and approved_at is null;

-- Penyelenggara hanya mengajukan. Mengubah lomba yang ditolak berarti
-- mengajukan ulang. Status lain hanya lewat fungsi atau admin.
create or replace function public.competitions_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user in ('authenticated', 'anon') and not public.is_admin() then
    if tg_op = 'INSERT' then
      new.status := 'menunggu_tinjauan';
      new.promoted := false;
      new.created_by := auth.uid();
      new.review_note := null;
      new.approved_at := null;
    else
      new.promoted := old.promoted;
      new.created_by := old.created_by;
      new.approved_at := old.approved_at;
      if old.status = 'ditolak' then
        new.status := 'menunggu_tinjauan';
        new.review_note := old.review_note;
      else
        new.status := old.status;
        new.review_note := old.review_note;
      end if;
    end if;
  elsif current_user in ('authenticated', 'anon') then
    if tg_op = 'INSERT' then
      new.promoted := false;
      new.created_by := auth.uid();
    else
      new.promoted := old.promoted;
      new.created_by := old.created_by;
    end if;
  end if;
  return new;
end;
$$;

drop policy if exists competitions_update on public.competitions;
create policy competitions_update on public.competitions
  for update to authenticated
  using (
    public.is_admin()
    or (created_by = auth.uid() and status in ('menunggu_tinjauan', 'ditolak'))
  )
  with check (
    public.is_admin()
    or (created_by = auth.uid() and status in ('menunggu_tinjauan', 'ditolak'))
  );

drop policy if exists competitions_delete on public.competitions;
create policy competitions_delete on public.competitions
  for delete to authenticated
  using (
    public.is_admin()
    or (created_by = auth.uid()
        and status in ('menunggu_tinjauan', 'ditolak', 'dibatalkan'))
  );

-- Lomba disetujui yang masih boleh dibayar (belum lewat 7 hari).
create or replace function public.competition_payable(p_id text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.competitions
    where id = p_id
      and status = 'menunggu_bayar'
      and approved_at is not null
      and approved_at > now() - interval '7 days'
  );
$$;
revoke all on function public.competition_payable(text) from public;
grant execute on function public.competition_payable(text) to authenticated, service_role;

create or replace function public.admin_review_competition(
  p_id text,
  p_approve boolean,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'Hanya admin yang bisa meninjau lomba.' using errcode = '42501';
  end if;
  if not p_approve and coalesce(trim(p_reason), '') = '' then
    raise exception 'Tulis alasan penolakan supaya penyelenggara bisa memperbaikinya.' using errcode = '22023';
  end if;
  update public.competitions
     set status = case when p_approve then 'menunggu_bayar' else 'ditolak' end,
         approved_at = case when p_approve then now() else null end,
         review_note = case when p_approve then null else left(trim(p_reason), 300) end
   where id = p_id and status = 'menunggu_tinjauan';
  if not found then
    raise exception 'Lomba ini tidak sedang menunggu tinjauan.' using errcode = 'P0002';
  end if;
end;
$$;
revoke all on function public.admin_review_competition(text, boolean, text) from public, anon;
grant execute on function public.admin_review_competition(text, boolean, text) to authenticated;

create or replace function public.cancel_competition(p_id text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.competitions
     set status = 'dibatalkan'
   where id = p_id
     and created_by = auth.uid()
     and status in ('menunggu_tinjauan', 'menunggu_bayar', 'ditolak');
  if not found then
    raise exception 'Lomba ini tidak bisa dibatalkan.' using errcode = 'P0002';
  end if;
end;
$$;
revoke all on function public.cancel_competition(text) from public, anon;
grant execute on function public.cancel_competition(text) to authenticated;

-- Poster lomba: penyelenggara menulis ke folder akunnya sendiri.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('lomba-media', 'lomba-media', true, 5242880,
        array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

drop policy if exists yb_lomba_media_write on storage.objects;
create policy yb_lomba_media_write on storage.objects
  for all to authenticated
  using (
    bucket_id = 'lomba-media'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'lomba-media'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

-- ---------------------------------------------------------------------------
-- Toko partner
-- ---------------------------------------------------------------------------

-- Toko lama (dari kode undangan) tetap aktif dengan batas setara Pro.
-- Hanya saat kolom pertama kali dibuat, supaya aman dijalankan ulang.
do $$
begin
  if not exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'shops' and column_name = 'status'
  ) then
    alter table public.shops add column status text not null default 'aktif';
    alter table public.shops add column max_products integer not null default 25;
    alter table public.shops alter column status set default 'menunggu_tinjauan';
    alter table public.shops alter column max_products set default 0;
  end if;
end;
$$;

alter table public.shops
  add column if not exists review_note text
    check (review_note is null or char_length(review_note) <= 300);

alter table public.shops drop constraint if exists shops_status_check;
alter table public.shops
  add constraint shops_status_check
  check (status in ('menunggu_tinjauan', 'ditolak', 'ditawari', 'aktif'));
alter table public.shops drop constraint if exists shops_max_products_check;
alter table public.shops
  add constraint shops_max_products_check check (max_products between 0 and 500);

create table if not exists public.shop_offers (
  id text primary key default public.new_id('tawar'),
  shop_id text not null references public.shops (id) on delete cascade,
  plan text not null check (plan in ('basic', 'plus', 'pro', 'khusus')),
  monthly_price integer not null check (monthly_price between 0 and 50000000),
  max_products integer not null check (max_products between 1 and 500),
  months integer not null check (months in (1, 3, 6)),
  discount integer not null default 0 check (discount >= 0),
  total integer not null check (total >= 0),
  note text check (note is null or char_length(note) <= 300),
  status text not null default 'dikirim'
    check (status in ('dikirim', 'lunas', 'ditolak', 'kedaluwarsa', 'diganti')),
  created_at timestamptz not null default now(),
  paid_at timestamptz
);
create index if not exists shop_offers_shop_idx on public.shop_offers (shop_id, created_at desc);

alter table public.shop_offers enable row level security;
grant select on public.shop_offers to authenticated;

drop policy if exists yb_shop_offers_select on public.shop_offers;
create policy yb_shop_offers_select on public.shop_offers
  for select to authenticated
  using (public.is_shop_owner(shop_id) or public.is_admin());

-- Tampil ke pemain hanya toko aktif dengan langganan berjalan.
create or replace function public.shop_is_listed(p_shop text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.shops
    where id = p_shop
      and status = 'aktif'
      and not hidden
      and subscribed_until is not null
      and subscribed_until > now()
  );
$$;

-- Produk yang tampil: sebanyak batas paket, yang paling lama dibuat dulu.
create or replace function public.product_is_visible(p_product text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.products p
    join public.shops s on s.id = p.shop_id
    where p.id = p_product
      and public.shop_is_listed(s.id)
      and (
        select count(*) from public.products q
        where q.shop_id = p.shop_id
          and (q.created_at, q.id) < (p.created_at, p.id)
      ) < s.max_products
  );
$$;
revoke all on function public.product_is_visible(text) from public;
grant execute on function public.product_is_visible(text) to anon, authenticated;

drop policy if exists yb_products_select on public.products;
create policy yb_products_select on public.products
  for select to anon, authenticated
  using (
    public.product_is_visible(id)
    or public.is_shop_owner(shop_id)
    or public.is_admin()
  );

-- Pemilik toko tidak bisa mengubah status, batas produk, atau langganan.
create or replace function public.shops_guard_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user in ('authenticated', 'anon') then
    new.owner_id := old.owner_id;
    new.subscribed_until := old.subscribed_until;
    new.status := old.status;
    new.max_products := old.max_products;
    new.review_note := old.review_note;
    if not public.is_admin() then
      new.hidden := old.hidden;
    end if;
  end if;
  return new;
end;
$$;

-- Setelah aktif, produk baru ditolak kalau batas paket sudah tercapai.
create or replace function public.products_limit_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  s public.shops;
  n integer;
begin
  select * into s from public.shops where id = new.shop_id;
  if s.status = 'aktif' then
    select count(*) into n from public.products where shop_id = new.shop_id;
    if n >= s.max_products then
      raise exception 'Batas % produk di paketmu sudah tercapai. Hubungi tim YukBadmin untuk naik paket.', s.max_products
        using errcode = '23514';
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists products_limit_guard on public.products;
create trigger products_limit_guard before insert on public.products
  for each row execute function public.products_limit_guard();

create or replace function public.apply_partner(
  p_name text,
  p_whatsapp text,
  p_address text,
  p_district text,
  p_hours text,
  p_description text default '',
  p_maps_url text default null
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  shop_id text;
begin
  if auth.uid() is null then
    raise exception 'Masuk dulu untuk mengajukan kerja sama.' using errcode = '28000';
  end if;
  if exists (select 1 from public.shops where owner_id = auth.uid()) then
    raise exception 'Akun ini sudah punya toko.' using errcode = '23505';
  end if;
  insert into public.shops (owner_id, name, whatsapp, address, district, hours,
                            description, maps_url, status, max_products)
  values (auth.uid(), p_name, p_whatsapp, p_address, p_district, p_hours,
          coalesce(p_description, ''), p_maps_url, 'menunggu_tinjauan', 0)
  returning id into shop_id;
  return shop_id;
end;
$$;
revoke all on function public.apply_partner(text, text, text, text, text, text, text) from public, anon;
grant execute on function public.apply_partner(text, text, text, text, text, text, text) to authenticated;

-- Pemilik mengajukan ulang setelah ditolak atau menolak penawaran.
create or replace function public.resubmit_partner()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.shops
     set status = 'menunggu_tinjauan', review_note = null
   where owner_id = auth.uid() and status = 'ditolak';
  if not found then
    raise exception 'Tidak ada pengajuan yang bisa dikirim ulang.' using errcode = 'P0002';
  end if;
end;
$$;
revoke all on function public.resubmit_partner() from public, anon;
grant execute on function public.resubmit_partner() to authenticated;

create or replace function public.admin_reject_shop(p_shop text, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'Hanya admin yang bisa menolak pengajuan.' using errcode = '42501';
  end if;
  if coalesce(trim(p_reason), '') = '' then
    raise exception 'Tulis alasan penolakan.' using errcode = '22023';
  end if;
  update public.shops
     set status = 'ditolak', review_note = left(trim(p_reason), 300)
   where id = p_shop and status in ('menunggu_tinjauan', 'ditawari');
  if not found then
    raise exception 'Pengajuan ini tidak sedang ditinjau.' using errcode = 'P0002';
  end if;
  update public.shop_offers set status = 'diganti'
   where shop_id = p_shop and status = 'dikirim';
end;
$$;
revoke all on function public.admin_reject_shop(text, text) from public, anon;
grant execute on function public.admin_reject_shop(text, text) to authenticated;

-- Penawaran dari admin. Harga paket ditentukan di sini, bukan dari app.
-- Total 0 (misalnya gratis promo) langsung mengaktifkan toko.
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
    when 'basic' then price := 49000; max_p := 5;
    when 'plus' then price := 99000; max_p := 10;
    when 'pro' then price := 149000; max_p := 25;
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
revoke all on function public.admin_send_offer(text, text, integer, integer, text, integer, integer) from public, anon;
grant execute on function public.admin_send_offer(text, text, integer, integer, text, integer, integer) to authenticated;

-- Menandai penawaran lunas dan mengaktifkan toko. Dipanggil dari
-- mark_payment_paid (service role) atau admin_send_offer (total 0).
create or replace function public.activate_offer(p_offer text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  o public.shop_offers;
begin
  update public.shop_offers
     set status = 'lunas', paid_at = now()
   where id = p_offer and status = 'dikirim'
  returning * into o;
  if o.id is null then
    return;
  end if;
  update public.shops
     set status = 'aktif',
         max_products = o.max_products,
         review_note = null,
         subscribed_until =
           greatest(now(), coalesce(subscribed_until, now()))
           + make_interval(months => o.months)
   where id = o.shop_id;
end;
$$;
revoke all on function public.activate_offer(text) from public, anon, authenticated;
grant execute on function public.activate_offer(text) to service_role;

-- Penawaran yang masih boleh dibayar (dikirim, belum lewat 7 hari).
create or replace function public.offer_payable(p_offer text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.shop_offers
    where id = p_offer
      and status = 'dikirim'
      and created_at > now() - interval '7 days'
  );
$$;
revoke all on function public.offer_payable(text) from public;
grant execute on function public.offer_payable(text) to authenticated, service_role;

-- Pemilik menolak penawaran: pengajuan kembali menunggu tinjauan admin.
create or replace function public.decline_offer(p_offer text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  o public.shop_offers;
begin
  select * into o from public.shop_offers where id = p_offer;
  if o.id is null or not public.is_shop_owner(o.shop_id) or o.status <> 'dikirim' then
    raise exception 'Penawaran ini tidak bisa ditolak.' using errcode = 'P0002';
  end if;
  update public.shop_offers set status = 'ditolak' where id = p_offer;
  update public.shops set status = 'menunggu_tinjauan'
   where id = o.shop_id and status = 'ditawari';
end;
$$;
revoke all on function public.decline_offer(text) from public, anon;
grant execute on function public.decline_offer(text) to authenticated;

-- ---------------------------------------------------------------------------
-- Pembayaran
-- ---------------------------------------------------------------------------

alter table public.payments drop constraint if exists payments_kind_check;
alter table public.payments
  add constraint payments_kind_check
  check (kind in ('promosi_lomba', 'langganan_toko', 'penawaran_toko'));

create or replace function public.mark_payment_paid(p_order_id text, p_midtrans_status text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_kind text;
  v_ref text;
begin
  update public.payments
     set status = 'lunas', paid_at = now(), midtrans_status = p_midtrans_status
   where order_id = p_order_id and status <> 'lunas'
  returning kind, ref_id into v_kind, v_ref;

  if v_kind is null then
    return false;
  end if;

  if v_kind = 'promosi_lomba' then
    update public.competitions
       set status = 'tayang', promoted = true
     where id = v_ref and status = 'menunggu_bayar';
  elsif v_kind = 'langganan_toko' then
    update public.shops
       set subscribed_until =
         greatest(now(), coalesce(subscribed_until, now())) + interval '30 days'
     where id = v_ref;
  elsif v_kind = 'penawaran_toko' then
    perform public.activate_offer(v_ref);
  end if;

  return true;
end;
$$;
revoke all on function public.mark_payment_paid(text, text) from public, anon, authenticated;
grant execute on function public.mark_payment_paid(text, text) to service_role;

commit;
