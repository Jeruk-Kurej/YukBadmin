-- Hapus PB dan toko dengan masa batal, nonaktif oleh admin beserta alasannya,
-- keluar dari PB, laporan PB, perpanjangan paket toko, dan riwayat lomba.
--
-- - Pemilik PB atau toko bisa menghapusnya. Langsung hilang dari pemain, lalu
--   terhapus permanen setelah 7 hari. Selama itu pemiliknya bisa membatalkan.
-- - Admin hanya bisa menonaktifkan, tidak menghapus: admin tidak bisa memastikan
--   sebuah PB palsu, jadi datanya tetap utuh dan bisa diaktifkan lagi.
--   Pengurusnya melihat alasannya dan bisa mengajukan tinjau ulang.
-- - Member bisa keluar sendiri dari PB.
-- - Toko memperpanjang paket yang sama tanpa menunggu penawaran admin.
-- - Lomba yang batal, ditolak, diturunkan, atau selesai terhapus otomatis
--   setelah 30 hari. Catatan pembayarannya tetap ada.
--
-- Jalankan setelah 20261225100000_undangan_pengurus.sql. Aman dijalankan ulang.

begin;

-- ---------------------------------------------------------------------------
-- Kolom dan tabel
-- ---------------------------------------------------------------------------

alter table public.pbs
  add column if not exists suspended_at timestamptz,
  add column if not exists delete_at timestamptz;
alter table public.shops
  add column if not exists delete_at timestamptz;
alter table public.session_events
  add column if not exists schedule_changed_at timestamptz;
alter table public.shop_offers
  add column if not exists self_renewal boolean not null default false;

comment on column public.pbs.suspended_at is 'Dinonaktifkan admin. Alasannya di tabel moderations.';
comment on column public.pbs.delete_at is 'Terhapus permanen mulai waktu ini. Null berarti tidak sedang dihapus.';

-- Alasan nonaktif PB dan toko, beserta satu putaran tinjau ulangnya.
create table if not exists public.moderations (
  target text not null check (target in ('pb', 'toko')),
  ref_id text not null,
  reason text not null check (reason in ('nama', 'penipuan', 'fiktif', 'spam', 'lain')),
  note text check (note is null or char_length(note) <= 300),
  created_at timestamptz not null default now(),
  appeal text check (appeal is null or char_length(appeal) between 1 and 500),
  appeal_at timestamptz,
  answer text check (answer is null or char_length(answer) <= 300),
  answered_at timestamptz,
  primary key (target, ref_id)
);

alter table public.moderations enable row level security;
revoke all on public.moderations from anon, authenticated;
grant select on public.moderations to authenticated;

drop policy if exists yb_moderations_select on public.moderations;
create policy yb_moderations_select on public.moderations
  for select to authenticated
  using (
    public.is_admin()
    or (target = 'pb' and public.is_pb_manager(ref_id))
    or (target = 'toko' and public.is_shop_owner(ref_id))
  );

-- Laporan pemain tentang sebuah PB. Satu orang satu laporan per PB; melapor
-- lagi mengganti yang lama. Ikut terhapus bersama akun pelapornya.
create table if not exists public.pb_reports (
  pb_id text not null references public.pbs (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  reason text not null check (reason in ('nama', 'penipuan', 'fiktif', 'spam', 'lain')),
  note text check (note is null or char_length(note) <= 300),
  created_at timestamptz not null default now(),
  -- Sudah dilihat admin.
  handled_at timestamptz,
  primary key (pb_id, user_id)
);

alter table public.pb_reports enable row level security;
revoke all on public.pb_reports from anon, authenticated;

-- Pengingat paket toko yang sudah dikirim, supaya tiap tahap sekali saja.
create table if not exists public.shop_plan_notices (
  shop_id text not null references public.shops (id) on delete cascade,
  until_at timestamptz not null,
  stage text not null check (stage in ('h7', 'h1', 'habis')),
  primary key (shop_id, until_at, stage)
);
alter table public.shop_plan_notices enable row level security;
revoke all on public.shop_plan_notices from anon, authenticated;

-- ---------------------------------------------------------------------------
-- Fungsi bantu
-- ---------------------------------------------------------------------------

-- "Kamis, 19 November 2026" menurut waktu Surabaya.
create or replace function public.tanggal_id(p_at timestamptz)
returns text
language sql
stable
set search_path = ''
as $$
  select (array['Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu'])
           [extract(dow from t)::int + 1]
      || ', ' || extract(day from t)::int || ' '
      || (array['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli',
                'Agustus', 'September', 'Oktober', 'November', 'Desember'])
           [extract(month from t)::int]
      || ' ' || extract(year from t)::int
    from (select p_at at time zone 'Asia/Jakarta' as t) x;
$$;

create or replace function public.pb_is_open(p_pb text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.pbs
     where id = p_pb and suspended_at is null and delete_at is null
  );
$$;

-- PB yang tertutup hanya terlihat orang di dalamnya dan admin. Tamu ikut
-- menjalankannya karena policy yang sama berlaku untuk mereka.
create or replace function public.sees_closed_pb(p_pb text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null
     and (public.is_pb_manager(p_pb) or public.is_pb_member(p_pb) or public.is_admin());
$$;
revoke all on function public.sees_closed_pb(text) from public;
grant execute on function public.sees_closed_pb(text) to anon, authenticated;

drop policy if exists yb_pbs_select on public.pbs;
create policy yb_pbs_select on public.pbs
  for select to anon, authenticated
  using ((suspended_at is null and delete_at is null) or public.sees_closed_pb(id));

-- PB dan toko hanya terhapus lewat fungsi di bawah, dengan masa batalnya.
drop policy if exists yb_pbs_delete on public.pbs;
drop policy if exists yb_shops_delete on public.shops;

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
    new.suspended_at := old.suspended_at;
    new.delete_at := old.delete_at;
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
    new.suspended_at := null;
    new.delete_at := null;
  end if;
  return new;
end;
$$;

-- Penjaga tambahan di samping shops_guard_update.
create or replace function public.shops_guard_delete_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user in ('authenticated', 'anon') then
    new.delete_at := old.delete_at;
  end if;
  return new;
end;
$$;
drop trigger if exists shops_guard_delete_at on public.shops;
create trigger shops_guard_delete_at before update on public.shops
  for each row execute function public.shops_guard_delete_at();

-- PB yang tertutup tidak menerima member baru lewat jalan mana pun.
create or replace function public.pb_closed_guard()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- App menyimpan member dengan upsert, jadi trigger ini juga terpanggil untuk
  -- member lama yang hanya diubah.
  if tg_table_name = 'members' and exists (
    select 1 from public.members where id = new.id
  ) then
    return new;
  end if;
  if not public.pb_is_open(new.pb_id) then
    raise exception 'PB ini sedang tidak menerima member.' using errcode = 'P0001';
  end if;
  return new;
end;
$$;
drop trigger if exists members_pb_closed on public.members;
create trigger members_pb_closed before insert on public.members
  for each row execute function public.pb_closed_guard();
drop trigger if exists join_requests_pb_closed on public.join_requests;
create trigger join_requests_pb_closed before insert on public.join_requests
  for each row execute function public.pb_closed_guard();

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
      and delete_at is null
      and subscribed_until is not null
      and subscribed_until > now()
  );
$$;

-- App orang-orang di PB ini memuat ulang lewat Realtime.
create or replace function public.touch_pb_people(p_pb text)
returns void
language sql
security definer
set search_path = ''
as $$
  update public.members set type = type
   where pb_id = p_pb and user_id is not null and archived_at is null;
$$;

create or replace function public.push_admins(p_topic text, p_title text, p_body text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
begin
  for r in select user_id from public.admins loop
    perform public.push_manager_news(r.user_id, p_topic, p_title, p_body);
  end loop;
end;
$$;

-- ---------------------------------------------------------------------------
-- Hapus PB
-- ---------------------------------------------------------------------------

-- Memulai masa batal 7 hari. Mengembalikan kapan PB-nya terhapus permanen.
create or replace function public.request_close_pb(p_pb text)
returns timestamptz
language plpgsql
security definer
set search_path = ''
as $$
declare
  p public.pbs;
  r record;
begin
  if not public.is_pb_owner(p_pb) then
    raise exception 'Hanya pemilik PB yang bisa menghapusnya.' using errcode = '42501';
  end if;
  select * into p from public.pbs where id = p_pb for update;
  if p.delete_at is not null then
    return p.delete_at;
  end if;
  if exists (
    select 1 from public.dues d
      join public.session_events e on e.id = d.event_id
     where e.pb_id = p_pb and d.refund_status in ('perlu', 'diajukan')
  ) then
    raise exception 'Masih ada uang member yang harus dikembalikan. Selesaikan dulu di Iuran.'
      using errcode = 'P0001';
  end if;

  update public.pbs set delete_at = now() + interval '7 days'
   where id = p_pb returning * into p;
  perform public.touch_pb_people(p_pb);
  for r in
    select user_id from public.members
     where pb_id = p_pb and user_id is not null and archived_at is null
       and user_id <> auth.uid()
  loop
    perform public.push_manager_news(
      r.user_id, 'tutup|' || p_pb, format('%s akan dihapus', p.name),
      format('Pemiliknya menghapus PB ini. Jadwal dan catatan iuranmu bisa dilihat sampai %s.',
        public.tanggal_id(p.delete_at))
    );
  end loop;
  return p.delete_at;
end;
$$;

create or replace function public.cancel_close_pb(p_pb text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
  r record;
begin
  if not public.is_pb_owner(p_pb) then
    raise exception 'Hanya pemilik PB yang bisa membatalkannya.' using errcode = '42501';
  end if;
  update public.pbs set delete_at = null
   where id = p_pb and delete_at is not null returning name into v_name;
  if not found then
    return;
  end if;
  perform public.touch_pb_people(p_pb);
  for r in
    select user_id from public.members
     where pb_id = p_pb and user_id is not null and archived_at is null
       and user_id <> auth.uid()
  loop
    perform public.push_manager_news(
      r.user_id, 'tutup|' || p_pb, format('%s tidak jadi dihapus 🎉', v_name),
      'Jadwal dan catatan iuranmu tetap seperti semula.'
    );
  end loop;
end;
$$;

-- ---------------------------------------------------------------------------
-- Keluar dari PB
-- ---------------------------------------------------------------------------

-- Sama hasilnya dengan "Hapus member" oleh pengurus: catatan uang yang sudah
-- masuk tetap ada di PB.
create or replace function public.leave_pb(p_pb text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  m public.members;
  v_pb text;
  r record;
begin
  select * into m from public.members
   where pb_id = p_pb and user_id = auth.uid() and archived_at is null for update;
  if not found then
    return; -- Sudah keluar, atau tertekan dua kali.
  end if;
  if public.is_pb_owner(p_pb) then
    raise exception 'Kamu pemilik PB ini. Serahkan dulu ke orang lain.' using errcode = 'P0001';
  end if;
  if public.is_pb_manager(p_pb) then
    raise exception 'Kamu pengurus PB ini. Berhenti jadi pengurus dulu.' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from public.dues d
      join public.session_events e on e.id = d.event_id
     where d.member_id = m.id and not d.paid and d.amount > 0
       and d.cancelled_at is null and d.refund_status is null
       and e.start_at < now()
  ) then
    raise exception 'Masih ada iuran yang belum lunas. Bayar dulu, lalu keluar.' using errcode = 'P0001';
  end if;
  if exists (
    select 1 from public.dues
     where member_id = m.id and refund_status in ('perlu', 'diajukan')
  ) then
    raise exception 'Uangmu masih akan dikembalikan pengurus. Tunggu sampai selesai, lalu keluar.'
      using errcode = 'P0001';
  end if;

  delete from public.members where id = m.id;
  select name into v_pb from public.pbs where id = p_pb;
  perform public.touch_pb_people(p_pb);
  for r in
    select user_id from public.pb_managers
     where pb_id = p_pb and status = 'aktif' and user_id is not null
  loop
    perform public.push_manager_news(
      r.user_id, format('keluar|%s|%s', p_pb, m.id),
      format('%s keluar dari %s', m.name, v_pb),
      'Catatan iurannya yang sudah lunas tetap tersimpan.'
    );
  end loop;
end;
$$;

-- ---------------------------------------------------------------------------
-- Laporan PB
-- ---------------------------------------------------------------------------

create or replace function public.report_pb(p_pb text, p_reason text, p_note text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
  v_note text := nullif(left(btrim(coalesce(p_note, '')), 300), '');
begin
  if auth.uid() is null then
    raise exception 'Masuk dulu.' using errcode = '42501';
  end if;
  select name into v_name from public.pbs where id = p_pb;
  if not found then
    raise exception 'PB ini sudah tidak ada.' using errcode = 'P0002';
  end if;
  if public.is_pb_manager(p_pb) then
    raise exception 'Kamu pengurus PB ini.' using errcode = 'P0001';
  end if;
  if p_reason = 'lain' and v_note is null then
    raise exception 'Ceritakan dulu masalahnya.' using errcode = '22023';
  end if;
  insert into public.pb_reports (pb_id, user_id, reason, note)
  values (p_pb, auth.uid(), p_reason, v_note)
  on conflict (pb_id, user_id) do update
    set reason = excluded.reason, note = excluded.note,
        created_at = now(), handled_at = null;
  perform public.push_admins('lapor|' || p_pb, format('%s dilaporkan', v_name),
    'Buka tab PB di mode Admin untuk memeriksanya.');
end;
$$;

-- ---------------------------------------------------------------------------
-- Admin: daftar PB, nonaktifkan, aktifkan lagi
-- ---------------------------------------------------------------------------

create or replace function public.admin_pbs()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'Hanya admin yang bisa melihat daftar ini.' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', p.id, 'name', p.name, 'venue', p.venue, 'area', p.area,
             'district', p.district, 'logo_url', p.logo_url,
             'manager_name', p.manager_name, 'manager_whatsapp', p.manager_whatsapp,
             'member_count', p.member_count, 'created_at', p.created_at,
             'suspended_at', p.suspended_at, 'delete_at', p.delete_at,
             'moderation', case when p.suspended_at is not null then to_jsonb(m) end,
             'reports', coalesce((
               select jsonb_agg(jsonb_build_object(
                        'reason', r.reason, 'note', r.note, 'created_at', r.created_at)
                        order by r.created_at desc)
                 from public.pb_reports r
                where r.pb_id = p.id and r.handled_at is null
             ), '[]'::jsonb)
           ) order by p.created_at desc, p.id)
      from public.pbs p
      left join public.moderations m on m.target = 'pb' and m.ref_id = p.id
  ), '[]'::jsonb);
end;
$$;

-- Mengabari pengurus PB atau pemilik toko, dan menyuruh appnya memuat ulang.
create or replace function public.push_moderated(
  p_target text, p_id text, p_title text, p_body text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
begin
  if p_target = 'pb' then
    perform public.touch_pb_people(p_id);
  else
    update public.shops set name = name where id = p_id;
  end if;
  for r in
    select user_id from public.pb_managers
     where p_target = 'pb' and pb_id = p_id and status = 'aktif' and user_id is not null
    union
    select owner_id from public.shops
     where p_target = 'toko' and id = p_id and owner_id is not null
  loop
    perform public.push_manager_news(
      r.user_id, format('nonaktif|%s|%s', p_target, p_id), p_title, p_body);
  end loop;
end;
$$;

create or replace function public.moderated_name(p_target text, p_id text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select name from public.pbs where p_target = 'pb' and id = p_id
  union all
  select name from public.shops where p_target = 'toko' and id = p_id;
$$;

create or replace function public.admin_suspend(
  p_target text, p_id text, p_reason text, p_note text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text := public.moderated_name(p_target, p_id);
  v_note text := nullif(left(btrim(coalesce(p_note, '')), 300), '');
begin
  if not public.is_admin() then
    raise exception 'Hanya admin yang bisa menonaktifkan.' using errcode = '42501';
  end if;
  if v_name is null then
    raise exception 'Datanya sudah tidak ada. Muat ulang dulu.' using errcode = 'P0002';
  end if;
  if p_reason = 'lain' and v_note is null then
    raise exception 'Tulis alasannya.' using errcode = '22023';
  end if;
  insert into public.moderations (target, ref_id, reason, note)
  values (p_target, p_id, p_reason, v_note)
  on conflict (target, ref_id) do update
    set reason = excluded.reason, note = excluded.note, created_at = now(),
        appeal = null, appeal_at = null, answer = null, answered_at = null;
  if p_target = 'pb' then
    update public.pbs set suspended_at = now() where id = p_id;
    update public.pb_reports set handled_at = now() where pb_id = p_id and handled_at is null;
  else
    update public.shops set hidden = true where id = p_id;
  end if;
  perform public.push_moderated(p_target, p_id,
    format('%s dinonaktifkan admin', v_name),
    'Buka app untuk melihat alasannya dan mengajukan tinjau ulang.');
end;
$$;

create or replace function public.admin_restore(p_target text, p_id text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text := public.moderated_name(p_target, p_id);
begin
  if not public.is_admin() then
    raise exception 'Hanya admin yang bisa mengaktifkan lagi.' using errcode = '42501';
  end if;
  if v_name is null then
    raise exception 'Datanya sudah tidak ada. Muat ulang dulu.' using errcode = 'P0002';
  end if;
  delete from public.moderations where target = p_target and ref_id = p_id;
  if p_target = 'pb' then
    update public.pbs set suspended_at = null where id = p_id;
  else
    update public.shops set hidden = false where id = p_id;
  end if;
  perform public.push_moderated(p_target, p_id, format('%s aktif lagi 🎉', v_name),
    'Sekarang tampil lagi ke pemain.');
end;
$$;

-- Laporan yang sudah diperiksa dan ternyata tidak bermasalah.
create or replace function public.admin_dismiss_reports(p_pb text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.is_admin() then
    raise exception 'Hanya admin yang bisa menutup laporan.' using errcode = '42501';
  end if;
  update public.pb_reports set handled_at = now() where pb_id = p_pb and handled_at is null;
end;
$$;

-- ---------------------------------------------------------------------------
-- Tinjau ulang
-- ---------------------------------------------------------------------------

create or replace function public.appeal_suspension(p_target text, p_id text, p_text text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  m public.moderations;
  v_text text := left(btrim(coalesce(p_text, '')), 500);
begin
  if not (case p_target when 'pb' then public.is_pb_manager(p_id)
                        else public.is_shop_owner(p_id) end) then
    raise exception 'Hanya pengurusnya yang bisa mengajukan tinjau ulang.' using errcode = '42501';
  end if;
  if v_text = '' then
    raise exception 'Tulis penjelasannya dulu.' using errcode = '22023';
  end if;
  select * into m from public.moderations
   where target = p_target and ref_id = p_id for update;
  if not found then
    raise exception 'Sudah aktif lagi. Muat ulang dulu.' using errcode = 'P0002';
  end if;
  if m.appeal is not null and m.answered_at is null then
    raise exception 'Pengajuan sebelumnya masih ditinjau admin.' using errcode = 'P0001';
  end if;
  update public.moderations
     set appeal = v_text, appeal_at = now(), answer = null, answered_at = null
   where target = p_target and ref_id = p_id;
  perform public.push_admins(format('tinjau|%s|%s', p_target, p_id),
    format('%s minta ditinjau ulang', public.moderated_name(p_target, p_id)),
    'Baca penjelasannya di mode Admin.');
end;
$$;

-- Tetap nonaktif, dengan penjelasan. Kalau diterima, pakai admin_restore.
create or replace function public.admin_decline_appeal(p_target text, p_id text, p_answer text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_answer text := left(btrim(coalesce(p_answer, '')), 300);
begin
  if not public.is_admin() then
    raise exception 'Hanya admin yang bisa menjawab.' using errcode = '42501';
  end if;
  if v_answer = '' then
    raise exception 'Tulis jawabannya dulu.' using errcode = '22023';
  end if;
  update public.moderations set answer = v_answer, answered_at = now()
   where target = p_target and ref_id = p_id and appeal is not null and answered_at is null;
  if not found then
    raise exception 'Pengajuan ini sudah dijawab. Muat ulang dulu.' using errcode = 'P0002';
  end if;
  perform public.push_moderated(p_target, p_id,
    format('Tinjau ulang %s sudah dijawab', public.moderated_name(p_target, p_id)),
    v_answer);
end;
$$;

-- ---------------------------------------------------------------------------
-- Toko: hapus dan perpanjang
-- ---------------------------------------------------------------------------

create or replace function public.request_close_shop()
returns timestamptz
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_at timestamptz;
begin
  update public.shops set delete_at = coalesce(delete_at, now() + interval '7 days')
   where owner_id = auth.uid() returning delete_at into v_at;
  if not found then
    raise exception 'Akun ini belum punya toko.' using errcode = 'P0002';
  end if;
  return v_at;
end;
$$;

create or replace function public.cancel_close_shop()
returns void
language sql
security definer
set search_path = ''
as $$
  update public.shops set delete_at = null
   where owner_id = auth.uid() and delete_at is not null;
$$;

-- Penawaran perpanjangan untuk paket yang sama dengan harga paket sekarang.
-- Mengembalikan id penawaran yang langsung bisa dibayar.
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
    when 'plus' then v_price := 49000; v_max := 10;
    when 'pro' then v_price := 99000; v_max := 25;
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

-- Mengingatkan paket yang tinggal 7 hari, tinggal sehari, dan yang habis.
create or replace function public.run_shop_plan_notices()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  s record;
  v_stage text;
begin
  for s in
    select id, name, owner_id, subscribed_until as until_at from public.shops
     where status = 'aktif' and not hidden and delete_at is null and owner_id is not null
       and subscribed_until between now() - interval '2 days' and now() + interval '7 days'
  loop
    v_stage := case when s.until_at <= now() then 'habis'
                    when s.until_at <= now() + interval '1 day' then 'h1'
                    else 'h7' end;
    insert into public.shop_plan_notices (shop_id, until_at, stage)
    values (s.id, s.until_at, v_stage) on conflict do nothing;
    if found then
      perform public.push_manager_news(
        s.owner_id, 'paket|' || s.id,
        case v_stage
          when 'habis' then format('Paket %s sudah habis', s.name)
          when 'h1' then format('Paket %s habis besok', s.name)
          else format('Paket %s hampir habis', s.name)
        end,
        case v_stage
          when 'habis' then 'Produkmu tersimpan, tapi tidak tampil ke pemain. Perpanjang supaya tampil lagi.'
          else format('Berlaku sampai %s. Perpanjang supaya produkmu tetap tampil.',
            public.tanggal_id(s.until_at))
        end
      );
    end if;
  end loop;
end;
$$;

-- ---------------------------------------------------------------------------
-- Lomba
-- ---------------------------------------------------------------------------

-- Dipakai delete_competition dan pembersihan otomatis. Catatan pembayarannya
-- tidak terhubung lewat foreign key, jadi tetap ada.
create or replace function public.drop_competition(p_id text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  c public.competitions;
begin
  delete from public.competitions where id = p_id returning * into c;
  if c.poster_url is null then
    return;
  end if;
  insert into public.deleted_files (bucket_id, name, user_id)
  select o.bucket_id, o.name, coalesce(auth.uid(), c.created_by, '00000000-0000-0000-0000-000000000000')
    from storage.objects o
   where o.bucket_id = 'lomba-media' and position(o.name in c.poster_url) > 0
     and not exists (
       select 1 from public.competitions x where position(o.name in x.poster_url) > 0
     )
  on conflict do nothing;
end;
$$;

create or replace function public.delete_competition(p_id text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not exists (select 1 from public.competitions where id = p_id) then
    return; -- Sudah terhapus.
  end if;
  if not public.is_admin() and not exists (
    select 1 from public.competitions where id = p_id and created_by = auth.uid()
  ) then
    raise exception 'Hanya pembuatnya yang bisa menghapus lomba ini.' using errcode = '42501';
  end if;
  perform public.drop_competition(p_id);
end;
$$;

-- ---------------------------------------------------------------------------
-- Jadwal berubah
-- ---------------------------------------------------------------------------

create or replace function public.session_schedule_stamp()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.start_at > now()
     and (new.start_at, new.duration_minutes, new.venue)
         is distinct from (old.start_at, old.duration_minutes, old.venue) then
    new.schedule_changed_at := now();
  else
    new.schedule_changed_at := old.schedule_changed_at;
  end if;
  return new;
end;
$$;
drop trigger if exists session_schedule_stamp on public.session_events;
create trigger session_schedule_stamp before update on public.session_events
  for each row execute function public.session_schedule_stamp();

-- Mengabari yang ikut atau menunggu tempat, kecuali yang mengubahnya.
create or replace function public.session_schedule_push()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
begin
  for r in
    select m.user_id, p.name as pb
      from public.rsvps v
      join public.members m on m.id = v.member_id
      join public.pbs p on p.id = m.pb_id
     where v.event_id = new.id and v.status in ('ikut', 'tunggu')
       and m.user_id is not null and m.user_id is distinct from auth.uid()
  loop
    perform public.push_manager_news(
      r.user_id, 'jadwal|' || new.id, format('Jadwal %s berubah', r.pb),
      format('%s sekarang %s, %s di %s.', new.title, public.tanggal_id(new.start_at),
        to_char(new.start_at at time zone 'Asia/Jakarta', 'HH24.MI'), new.venue)
    );
  end loop;
  return null;
end;
$$;
drop trigger if exists session_schedule_push on public.session_events;
create trigger session_schedule_push after update on public.session_events
  for each row when (new.schedule_changed_at is distinct from old.schedule_changed_at)
  execute function public.session_schedule_push();

-- ---------------------------------------------------------------------------
-- PB baru, akun yang dihapus, dan pembersihan otomatis
-- ---------------------------------------------------------------------------

create or replace function public.pb_new_for_admins()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.push_admins('pb-baru|' || new.id, format('PB baru: %s', new.name),
    format('Didaftarkan %s di %s.', new.manager_name, new.district));
  return null;
end;
$$;
drop trigger if exists pbs_new_for_admins on public.pbs;
create trigger pbs_new_for_admins after insert on public.pbs
  for each row when (new.owner_id is not null)
  execute function public.pb_new_for_admins();

-- PB yang sedang dihapus pemiliknya tidak diteruskan ke orang lain. Isinya sama
-- dengan di 20261225100000_undangan_pengurus.sql selain syarat delete_at.
create or replace function public.pb_successors(p_pb text, p_owner uuid)
returns table (
  user_id uuid, name text, photo_url text, role text, since timestamptz, place bigint
)
language sql
stable
security definer
set search_path = ''
as $$
  with candidates as (
    select m.user_id, m.name, 'pengurus' as role, m.created_at as since, 1 as rank
      from public.pb_managers m
     where m.pb_id = p_pb and m.status = 'aktif' and m.user_id is not null
    union all
    select m.user_id, m.name,
           case when i.id is null then m.type else 'pengurus' end,
           m.created_at,
           case when i.id is not null then 2 when m.type = 'tetap' then 3 else 4 end
      from public.members m
      left join public.pb_managers i
        on i.pb_id = m.pb_id and i.status = 'diundang' and i.answered_at is null
       and (i.user_id = m.user_id or (i.user_id is null and i.whatsapp = m.whatsapp))
     where m.pb_id = p_pb and m.user_id is not null and m.archived_at is null
  ), best as (
    select distinct on (c.user_id) c.*
      from candidates c
     where c.user_id <> p_owner
     order by c.user_id, c.rank, c.since
  )
  select b.user_id, b.name, p.avatar_url, b.role, b.since,
         row_number() over (order by b.rank, b.since, b.user_id)
    from best b
    left join public.profiles p on p.id = b.user_id
   where not exists (
     select 1 from public.pbs x where x.id = p_pb and x.delete_at is not null
   )
   order by 6;
$$;

-- Alasan nonaktif ikut hilang bersama PB atau tokonya.
create or replace function public.moderation_drop()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.moderations where target = tg_argv[0] and ref_id = old.id;
  return null;
end;
$$;
drop trigger if exists pbs_moderation_drop on public.pbs;
create trigger pbs_moderation_drop after delete on public.pbs
  for each row execute function public.moderation_drop('pb');
drop trigger if exists shops_moderation_drop on public.shops;
create trigger shops_moderation_drop after delete on public.shops
  for each row execute function public.moderation_drop('toko');

-- Dipanggil pg_cron tiap jam. Satu yang gagal tidak menahan yang lain.
create or replace function public.run_cleanup()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  nobody constant uuid := '00000000-0000-0000-0000-000000000000';
  r record;
begin
  perform pg_advisory_xact_lock(hashtext('yukbadmin.hapus_akun'));
  for r in
    select p.id, p.owner_id from public.pbs p
     where p.delete_at <= now()
       -- Pengembalian uang yang muncul selama masa batal diselesaikan dulu.
       and not exists (
         select 1 from public.dues d
           join public.session_events e on e.id = d.event_id
          where e.pb_id = p.id and d.refund_status in ('perlu', 'diajukan')
       )
  loop
    begin
      perform public.close_pb(r.id, coalesce(r.owner_id, nobody));
    exception when others then
      raise warning 'PB % gagal dihapus: %', r.id, sqlerrm;
    end;
  end loop;

  for r in select id, owner_id from public.shops where delete_at <= now() loop
    begin
      perform public.mark_folder_deleted('toko-media', r.id, coalesce(r.owner_id, nobody));
      delete from public.shops where id = r.id;
    exception when others then
      raise warning 'Toko % gagal dihapus: %', r.id, sqlerrm;
    end;
  end loop;

  for r in
    select id from public.competitions
     where end_date < (now() at time zone 'Asia/Jakarta')::date - 30
        or (status in ('dibatalkan', 'ditolak', 'diturunkan')
            and updated_at < now() - interval '30 days')
        -- Disetujui tapi tidak dibayar: batas bayarnya 7 hari.
        or (status = 'menunggu_bayar' and approved_at < now() - interval '37 days')
  loop
    perform public.drop_competition(r.id);
  end loop;
end;
$$;

revoke all on function
  public.tanggal_id(timestamptz),
  public.pb_is_open(text),
  public.shops_guard_delete_at(),
  public.pb_closed_guard(),
  public.touch_pb_people(text),
  public.push_admins(text, text, text),
  public.push_moderated(text, text, text, text),
  public.moderated_name(text, text),
  public.run_shop_plan_notices(),
  public.drop_competition(text),
  public.session_schedule_stamp(),
  public.session_schedule_push(),
  public.pb_new_for_admins(),
  public.moderation_drop(),
  public.run_cleanup(),
  public.pb_successors(text, uuid)
from public, anon, authenticated;

revoke all on function
  public.request_close_pb(text),
  public.cancel_close_pb(text),
  public.leave_pb(text),
  public.report_pb(text, text, text),
  public.admin_pbs(),
  public.admin_suspend(text, text, text, text),
  public.admin_restore(text, text),
  public.admin_dismiss_reports(text),
  public.appeal_suspension(text, text, text),
  public.admin_decline_appeal(text, text, text),
  public.request_close_shop(),
  public.cancel_close_shop(),
  public.renew_shop_plan(integer),
  public.delete_competition(text)
from public, anon;
grant execute on function
  public.request_close_pb(text),
  public.cancel_close_pb(text),
  public.leave_pb(text),
  public.report_pb(text, text, text),
  public.admin_pbs(),
  public.admin_suspend(text, text, text, text),
  public.admin_restore(text, text),
  public.admin_dismiss_reports(text),
  public.appeal_suspension(text, text, text),
  public.admin_decline_appeal(text, text, text),
  public.request_close_shop(),
  public.cancel_close_shop(),
  public.renew_shop_plan(integer),
  public.delete_competition(text)
to authenticated;

do $$
begin
  if to_regprocedure('cron.schedule(text,text,text)') is null then
    raise notice 'pg_cron tidak tersedia: pembersihan otomatis tidak dijadwalkan.';
    return;
  end if;
  perform cron.schedule('bersih-bersih', '15 * * * *', 'select public.run_cleanup()');
  -- Pukul 08.00 sampai 20.00 WIB, supaya tidak membunyikan HP tengah malam.
  perform cron.schedule('paket-toko', '0 1-13 * * *', 'select public.run_shop_plan_notices()');
end $$;

commit;
