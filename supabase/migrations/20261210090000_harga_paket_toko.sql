-- Harga paket toko baru (model bisnis, 10 Desember 2026):
-- Basic Rp29.000, Plus Rp49.000, Pro Rp99.000 per bulan.
-- Masa coba 30 hari = penawaran Plus 1 bulan dengan potongan penuh (total 0),
-- yang langsung mengaktifkan toko lewat activate_offer.
--
-- Minta ganti paket: toko memilih paket dan menulis catatan, permintaan
-- tersimpan di baris toko dan dibaca admin (notifikasi di app admin).
-- Penawaran baru dari admin menutup permintaan itu.

alter table public.shops
  add column if not exists plan_request text
    check (plan_request in ('basic', 'plus', 'pro')),
  add column if not exists plan_request_note text,
  add column if not exists plan_requested_at timestamptz;

-- Pemilik toko mengirim atau membatalkan (p_plan null) permintaan.
create or replace function public.request_plan_change(
  p_plan text,
  p_note text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_plan is not null and p_plan not in ('basic', 'plus', 'pro') then
    raise exception 'Paket tidak dikenal.' using errcode = '22023';
  end if;
  if p_plan is not null and exists (
    select 1 from public.shops
     where owner_id = auth.uid() and (status = 'ditolak' or hidden)
  ) then
    raise exception 'Toko ini tidak bisa meminta ganti paket sekarang. Hubungi tim YukBadmin lewat Bantuan.'
      using errcode = '42501';
  end if;
  update public.shops
     set plan_request = p_plan,
         plan_request_note = case when p_plan is null then null
           else nullif(left(trim(coalesce(p_note, '')), 300), '') end,
         plan_requested_at = case when p_plan is null then null else now() end
   where owner_id = auth.uid();
  if not found then
    raise exception 'Akun ini belum punya toko.' using errcode = 'P0002';
  end if;
end;
$$;
revoke all on function public.request_plan_change(text, text) from public, anon;
grant execute on function public.request_plan_change(text, text) to authenticated;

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
    when 'plus' then price := 49000; max_p := 10;
    when 'pro' then price := 99000; max_p := 25;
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
revoke all on function public.admin_send_offer(text, text, integer, integer, text, integer, integer) from public, anon;
grant execute on function public.admin_send_offer(text, text, integer, integer, text, integer, integer) to authenticated;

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
    -- Permintaan ganti paket hanya lewat request_plan_change.
    new.plan_request := old.plan_request;
    new.plan_request_note := old.plan_request_note;
    new.plan_requested_at := old.plan_requested_at;
    if not public.is_admin() then
      new.hidden := old.hidden;
    end if;
  end if;
  return new;
end;
$$;

-- Pengajuan yang ditolak tidak membawa permintaan ganti paket yang tersangkut.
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
     set status = 'ditolak', review_note = left(trim(p_reason), 300),
         plan_request = null, plan_request_note = null, plan_requested_at = null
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
