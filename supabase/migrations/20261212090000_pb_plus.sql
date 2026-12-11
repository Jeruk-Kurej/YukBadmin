-- PB Plus (12 Desember 2026): paket berbayar untuk PB.
--
-- - Harga dan batas disimpan di pb_plus_config, bukan di kode, supaya bisa
--   diubah setelah wawancara tanpa merilis app. Angka awal bersifat
--   sementara: Rp49.000 per bulan, Rp490.000 per tahun, batas 35 member
--   aktif, masa tenggang 30 hari, pengurus 1 (Gratis) dan 5 (Plus).
-- - pbs.plan_until: Plus berlaku sampai kapan (null = Gratis). Hanya
--   server (pembayaran) yang mengisinya.
-- - pbs.limit_since: sejak kapan PB Gratis mencapai batas member aktif.
--   Masa tenggang dihitung dari sini. Null kalau belum mencapai batas.
-- - Member baru ditolak hanya kalau PB Gratis sudah mencapai batas dan masa
--   tenggang lewat. Kehadiran member yang sudah ada tidak pernah diblokir.
-- - Pengurus ganda yang sudah ada tetap dipertahankan; yang dibatasi hanya
--   penambahan baru.

begin;

-- ---------------------------------------------------------------------------
-- Pengaturan harga dan batas
-- ---------------------------------------------------------------------------

create table if not exists public.pb_plus_config (
  key text primary key,
  value integer not null check (value >= 0)
);

insert into public.pb_plus_config (key, value) values
  ('price_month', 49000),
  ('price_year', 490000),
  ('member_limit', 35),
  ('grace_days', 30),
  ('managers_free', 1),
  ('managers_plus', 5)
on conflict (key) do nothing;

alter table public.pb_plus_config enable row level security;

drop policy if exists pb_plus_config_select on public.pb_plus_config;
create policy pb_plus_config_select on public.pb_plus_config
  for select to anon, authenticated using (true);

drop policy if exists pb_plus_config_admin on public.pb_plus_config;
create policy pb_plus_config_admin on public.pb_plus_config
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

revoke all on public.pb_plus_config from anon, authenticated;
grant select on public.pb_plus_config to anon, authenticated;
grant insert, update, delete on public.pb_plus_config to authenticated;

create or replace function public.pb_plus_setting(p_key text)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select value from public.pb_plus_config where key = p_key;
$$;
revoke all on function public.pb_plus_setting(text) from public, anon;
grant execute on function public.pb_plus_setting(text) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Kolom paket
-- ---------------------------------------------------------------------------

alter table public.pbs
  add column if not exists plan_until timestamptz,
  add column if not exists limit_since timestamptz;

-- Pengurus tidak bisa mengubah paket atau masa tenggang dari app.
create or replace function public.pb_guard_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user in ('authenticated', 'anon') then
    new.owner_id := old.owner_id;
    new.member_count := old.member_count;
    new.plan_until := old.plan_until;
    new.limit_since := old.limit_since;
  end if;
  return new;
end;
$$;

create or replace function public.pb_guard_insert()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user in ('authenticated', 'anon') then
    new.owner_id := auth.uid();
    new.member_count := 0;
    new.plan_until := null;
    new.limit_since := null;
  end if;
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Member aktif dan status paket
-- ---------------------------------------------------------------------------

-- Member aktif: tidak diarsipkan dan hadir minimal sekali di sesi 30 hari
-- terakhir.
create or replace function public.pb_active_members(p_pb text)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::integer
    from public.members m
   where m.pb_id = p_pb
     and m.archived_at is null
     and exists (
       select 1
         from public.attendance a
         join public.session_events e on e.id = a.event_id
        where a.member_id = m.id
          and e.pb_id = p_pb
          and e.start_at <= now()
          and e.start_at >= now() - interval '30 days'
     );
$$;
revoke all on function public.pb_active_members(text) from public, anon;
grant execute on function public.pb_active_members(text) to authenticated, service_role;

-- Memulai atau mereset masa tenggang sesuai jumlah member aktif sekarang.
-- Mengembalikan limit_since terbaru.
create or replace function public.pb_refresh_limit(p_pb text)
returns timestamptz
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_plus boolean;
  v_since timestamptz;
  v_over boolean;
begin
  select plan_until is not null and plan_until > now(), limit_since
    into v_plus, v_since
    from public.pbs where id = p_pb;
  if not found then
    return null;
  end if;
  v_over := not v_plus
    and public.pb_active_members(p_pb) >= public.pb_plus_setting('member_limit');
  if v_over and v_since is null then
    update public.pbs set limit_since = now() where id = p_pb;
    return now();
  elsif not v_over and v_since is not null then
    update public.pbs set limit_since = null where id = p_pb;
    return null;
  end if;
  return v_since;
end;
$$;
revoke all on function public.pb_refresh_limit(text) from public, anon, authenticated;

-- Status paket untuk pengurus (dan admin): satu panggilan untuk halaman
-- Paket PB. blocked = true kalau member baru sedang ditahan.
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
    'managers_plus', public.pb_plus_setting('managers_plus')
  );
end;
$$;
revoke all on function public.pb_plus_status(text) from public, anon;
grant execute on function public.pb_plus_status(text) to authenticated;

-- ---------------------------------------------------------------------------
-- Penahanan member baru dan batas pengurus
-- ---------------------------------------------------------------------------

create or replace function public.members_plus_limit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_since timestamptz;
  v_grace integer := public.pb_plus_setting('grace_days');
begin
  if exists (
    select 1 from public.pbs
     where id = new.pb_id and plan_until is not null and plan_until > now()
  ) then
    return new;
  end if;
  v_since := public.pb_refresh_limit(new.pb_id);
  if v_since is not null and now() >= v_since + make_interval(days => v_grace) then
    raise exception 'PB Gratis sudah mencapai % member aktif dan masa tenggangnya habis. Naikkan ke PB Plus di Paket PB untuk menerima member baru.',
      public.pb_plus_setting('member_limit')
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

drop trigger if exists members_plus_limit on public.members;
create trigger members_plus_limit before insert on public.members
  for each row execute function public.members_plus_limit();

create or replace function public.pb_managers_plus_limit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_plus boolean;
  v_max integer;
begin
  select plan_until is not null and plan_until > now() into v_plus
    from public.pbs where id = new.pb_id;
  v_max := case when coalesce(v_plus, false)
    then public.pb_plus_setting('managers_plus')
    else public.pb_plus_setting('managers_free') end;
  if (select count(*) from public.pb_managers where pb_id = new.pb_id) >= v_max then
    if coalesce(v_plus, false) then
      raise exception 'PB Plus bisa punya sampai % pengurus.', v_max
        using errcode = 'P0001';
    end if;
    raise exception 'PB Gratis hanya punya % pengurus. Naikkan ke PB Plus di Paket PB untuk menambah pengurus.', v_max
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

drop trigger if exists pb_managers_plus_limit on public.pb_managers;
create trigger pb_managers_plus_limit before insert on public.pb_managers
  for each row execute function public.pb_managers_plus_limit();

-- ---------------------------------------------------------------------------
-- Pembayaran
-- ---------------------------------------------------------------------------

alter table public.payments drop constraint if exists payments_kind_check;
alter table public.payments
  add constraint payments_kind_check
  check (kind in ('promosi_lomba', 'langganan_toko', 'penawaran_toko',
                  'pb_plus_bulan', 'pb_plus_tahun'));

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
  elsif v_kind in ('pb_plus_bulan', 'pb_plus_tahun') then
    -- Perpanjangan dihitung dari yang lebih akhir: sekarang atau tanggal
    -- berakhir yang sekarang. Masa tenggang selesai begitu PB jadi Plus.
    update public.pbs
       set plan_until = greatest(now(), coalesce(plan_until, now()))
             + case when v_kind = 'pb_plus_tahun'
                 then interval '1 year' else interval '1 month' end,
           limit_since = null
     where id = v_ref;
  end if;

  return true;
end;
$$;
revoke all on function public.mark_payment_paid(text, text) from public, anon, authenticated;
grant execute on function public.mark_payment_paid(text, text) to service_role;

commit;
