-- YukBadmin: langganan bulanan toko partner. Fase 3 dari desain
-- "Komunitas dan pendapatan" (2 Desember 2026). Jalankan setelah
-- 20261202100000_lomba_dan_pembayaran.sql.
--
-- - shops.subscribed_until: langganan aktif sampai kapan (null: belum
--   pernah). shops.hidden: diturunkan admin.
-- - Pengunjung dan pemain hanya melihat toko (dan produknya) yang
--   langganannya aktif dan tidak diturunkan. Pemilik toko selalu melihat
--   tokonya sendiri; admin melihat semua.
-- - Pemilik toko tidak bisa mengubah langganan atau status turun sendiri.
--   Langganan diperpanjang mark_payment_paid (30 hari dari sekarang, atau
--   dari akhir langganan yang masih berjalan).
--
-- Catatan: toko partner di app masih tersimpan di perangkat dan belum
-- memakai redeem_partner_invite, jadi pembayaran langganan lewat Midtrans
-- baru berjalan setelah toko tersinkron ke Supabase.
--
-- Aman dijalankan ulang.

begin;

alter table public.shops
  add column if not exists subscribed_until timestamptz,
  add column if not exists hidden boolean not null default false;

-- Toko yang sudah ada sebelum langganan berlaku diberi masa aktif 30 hari,
-- supaya produknya tidak langsung hilang dari Perlengkapan. Hanya mengenai
-- toko yang belum pernah punya tanggal langganan.
update public.shops
   set subscribed_until = now() + interval '30 days'
 where subscribed_until is null;

-- Toko yang tampil ke pemain.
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
      and not hidden
      and subscribed_until is not null
      and subscribed_until > now()
  );
$$;

revoke all on function public.shop_is_listed(text) from public;
grant execute on function public.shop_is_listed(text) to anon, authenticated;

-- Pemilik tidak bisa mengganti pemilik, langganan, atau status turun.
create or replace function public.shops_guard_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user in ('authenticated', 'anon') then
    new.owner_id := old.owner_id;
    if not public.is_admin() then
      new.subscribed_until := old.subscribed_until;
      new.hidden := old.hidden;
    else
      -- Admin boleh menurunkan, tetapi langganan hanya dari pembayaran.
      new.subscribed_until := old.subscribed_until;
    end if;
  end if;
  return new;
end;
$$;

drop policy if exists yb_shops_select on public.shops;
create policy yb_shops_select on public.shops
  for select to anon, authenticated
  using (
    public.shop_is_listed(id)
    or owner_id = (select auth.uid())
    or public.is_admin()
  );

drop policy if exists yb_shops_update on public.shops;
create policy yb_shops_update on public.shops
  for update to authenticated
  using (owner_id = (select auth.uid()) or public.is_admin())
  with check (owner_id = (select auth.uid()) or public.is_admin());

drop policy if exists yb_products_select on public.products;
create policy yb_products_select on public.products
  for select to anon, authenticated
  using (
    public.shop_is_listed(shop_id)
    or public.is_shop_owner(shop_id)
    or public.is_admin()
  );

-- Pembayaran: tambahkan langganan toko.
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
  end if;

  return true;
end;
$$;

revoke all on function public.mark_payment_paid(text, text) from public, anon, authenticated;
grant execute on function public.mark_payment_paid(text, text) to service_role;

commit;
