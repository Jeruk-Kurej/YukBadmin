-- YukBadmin: Info Lomba dan pembayaran Midtrans. Fase 2 dari desain
-- "Komunitas dan pendapatan" (2 Desember 2026). Jalankan setelah
-- 20261202090000_admin_dan_artikel.sql (memakai is_admin()).
--
-- - competitions: lomba yang dipromosikan. Penyelenggara (akun yang masuk)
--   hanya bisa membuat lomba berstatus menunggu_bayar; lomba tayang setelah
--   Edge Function notifikasi-midtrans memanggil mark_payment_paid. Admin
--   bisa menambah lomba yang langsung tayang, menurunkan, dan menayangkan
--   lagi.
-- - payments: catatan pembayaran. Hanya ditulis Edge Function (service
--   role); pembayar dan admin bisa membaca.
-- - mark_payment_paid(): menandai lunas dan menyalakan yang dibayar, sekali
--   saja walau notifikasi datang berulang.
--
-- Aman dijalankan ulang.

begin;

-- ---------------------------------------------------------------------------
-- Lomba
-- ---------------------------------------------------------------------------

create table if not exists public.competitions (
  id text primary key default public.new_id('lomba'),
  title text not null check (char_length(title) between 1 and 80),
  organizer text not null check (char_length(organizer) between 1 and 80),
  city text not null check (char_length(city) between 1 and 40),
  venue text not null check (char_length(venue) between 1 and 100),
  start_date date not null,
  end_date date not null,
  registration_deadline date not null,
  categories text not null check (char_length(categories) between 1 and 300),
  entry_fee integer not null default 0 check (entry_fee between 0 and 100000000),
  contact_whatsapp text not null check (contact_whatsapp ~ '^62[0-9]{8,13}$'),
  registration_url text check (registration_url is null or registration_url ~ '^https?://'),
  status text not null default 'menunggu_bayar'
    check (status in ('menunggu_bayar', 'tayang', 'diturunkan')),
  promoted boolean not null default false,
  created_by uuid references auth.users (id) on delete set null default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint competitions_dates check (
    end_date >= start_date and registration_deadline <= start_date
  )
);

create index if not exists competitions_status_start_idx
  on public.competitions (status, start_date);
create index if not exists competitions_created_by_idx
  on public.competitions (created_by);

drop trigger if exists competitions_touch on public.competitions;
create trigger competitions_touch before update on public.competitions
  for each row execute function public.touch_updated_at();

-- Penyelenggara tidak bisa menayangkan lombanya sendiri, menandainya
-- berbayar, atau mengganti pembuatnya. Admin dan service role bebas.
create or replace function public.competitions_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user in ('authenticated', 'anon') and not public.is_admin() then
    if tg_op = 'INSERT' then
      new.status := 'menunggu_bayar';
      new.promoted := false;
      new.created_by := auth.uid();
    else
      new.status := old.status;
      new.promoted := old.promoted;
      new.created_by := old.created_by;
    end if;
  elsif current_user in ('authenticated', 'anon') then
    -- Admin boleh mengubah status, tetapi "berbayar" hanya dari pembayaran.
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

drop trigger if exists competitions_guard on public.competitions;
create trigger competitions_guard before insert or update on public.competitions
  for each row execute function public.competitions_guard();

alter table public.competitions enable row level security;

drop policy if exists competitions_select on public.competitions;
create policy competitions_select on public.competitions
  for select to anon, authenticated
  using (
    status = 'tayang'
    or created_by = auth.uid()
    or public.is_admin()
  );

drop policy if exists competitions_insert on public.competitions;
create policy competitions_insert on public.competitions
  for insert to authenticated
  with check (created_by = auth.uid());

-- Penyelenggara hanya mengubah atau menghapus lombanya selama belum dibayar.
drop policy if exists competitions_update on public.competitions;
create policy competitions_update on public.competitions
  for update to authenticated
  using (
    public.is_admin()
    or (created_by = auth.uid() and status = 'menunggu_bayar')
  )
  with check (
    public.is_admin()
    or (created_by = auth.uid() and status = 'menunggu_bayar')
  );

drop policy if exists competitions_delete on public.competitions;
create policy competitions_delete on public.competitions
  for delete to authenticated
  using (
    public.is_admin()
    or (created_by = auth.uid() and status = 'menunggu_bayar')
  );

grant select on public.competitions to anon;
grant select, insert, update, delete on public.competitions to authenticated;

-- ---------------------------------------------------------------------------
-- Pembayaran
-- ---------------------------------------------------------------------------

create table if not exists public.payments (
  order_id text primary key check (char_length(order_id) between 6 and 50),
  kind text not null check (kind in ('promosi_lomba', 'langganan_toko')),
  ref_id text not null,
  amount integer not null check (amount > 0),
  status text not null default 'menunggu'
    check (status in ('menunggu', 'lunas', 'gagal', 'kedaluwarsa')),
  payer_id uuid references auth.users (id) on delete set null,
  -- Status mentah terakhir dari Midtrans, untuk pelacakan.
  midtrans_status text,
  created_at timestamptz not null default now(),
  paid_at timestamptz,
  updated_at timestamptz not null default now()
);

create index if not exists payments_payer_idx on public.payments (payer_id);
create index if not exists payments_ref_idx on public.payments (kind, ref_id);

drop trigger if exists payments_touch on public.payments;
create trigger payments_touch before update on public.payments
  for each row execute function public.touch_updated_at();

alter table public.payments enable row level security;

drop policy if exists payments_select on public.payments;
create policy payments_select on public.payments
  for select to authenticated
  using (payer_id = auth.uid() or public.is_admin());

revoke all on public.payments from anon, authenticated;
grant select on public.payments to authenticated;

-- Menandai pembayaran lunas lalu menyalakan yang dibayar. Hanya untuk
-- service role (Edge Function notifikasi-midtrans). Mengembalikan false
-- kalau pembayaran tidak ada atau sudah lunas sebelumnya.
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
  end if;
  -- langganan_toko ditangani di fase 3.

  return true;
end;
$$;

revoke all on function public.mark_payment_paid(text, text) from public, anon, authenticated;
grant execute on function public.mark_payment_paid(text, text) to service_role;

commit;
