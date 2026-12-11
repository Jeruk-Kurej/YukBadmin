-- Uji PB Plus.
-- Jalankan setelah tiruan, semua migrasi, dan seed.sql. Jangan dijalankan di
-- project Supabase sungguhan: tes ini menambah pengguna palsu ke auth.users.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_plus (no serial, label text, ok boolean);
grant insert, select on public._hasil_plus to authenticated, anon;
grant usage on sequence public._hasil_plus_no_seq to authenticated, anon;
create function public._ok(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_plus (label, ok) values (label, ok) $$;
grant execute on function public._ok(text, boolean) to authenticated, anon;
create function public._gagal(q text) returns boolean language plpgsql as $$
declare n bigint;
begin
  execute q;
  get diagnostics n = row_count;
  return n = 0;
exception when others then
  return true;
end $$;
grant execute on function public._gagal(text) to authenticated, anon;

-- A pengurus PB, B pemain lain, ADM admin.
insert into auth.users (id, email, raw_user_meta_data) values
  ('55555555-0000-0000-0000-00000000000a', 'pengurus@contoh.id', '{"name":"Pengurus"}'),
  ('55555555-0000-0000-0000-00000000000b', 'lain@contoh.id', '{"name":"Orang Lain"}'),
  ('55555555-0000-0000-0000-00000000000c', 'admin2@contoh.id', '{"name":"Admin"}');
insert into public.admins (user_id) values ('55555555-0000-0000-0000-00000000000c');

-- Batas dikecilkan supaya tes ringkas: 3 member aktif.
update public.pb_plus_config set value = 3 where key = 'member_limit';

set role authenticated;
set request.jwt.claim.sub = '55555555-0000-0000-0000-00000000000a';
insert into public.pbs (id, name, venue, district, area, quota, min_level, max_level, member_types, fee_per_session, manager_name, manager_whatsapp)
  values ('pb-plus-uji', 'PB Plus Uji', 'GOR Uji', 'Gubeng', 'Surabaya Timur', 50, 'f', 'c', '{tetap}', 50000, 'Andi', '628122223333');
reset role;

-- Lima member; sesi baru dan satu sesi lama (45 hari lalu).
insert into public.members (id, pb_id, name, type) values
  ('mp-1', 'pb-plus-uji', 'Satu', 'tetap'),
  ('mp-2', 'pb-plus-uji', 'Dua', 'tetap'),
  ('mp-3', 'pb-plus-uji', 'Tiga', 'tetap'),
  ('mp-4', 'pb-plus-uji', 'Empat', 'tetap'),
  ('mp-5', 'pb-plus-uji', 'Lima', 'tetap');
insert into public.session_events (id, pb_id, title, start_at, duration_minutes, venue) values
  ('ev-baru', 'pb-plus-uji', 'Sesi baru', now() - interval '3 days', 120, 'GOR Uji'),
  ('ev-lama', 'pb-plus-uji', 'Sesi lama', now() - interval '45 days', 120, 'GOR Uji'),
  ('ev-depan', 'pb-plus-uji', 'Sesi depan', now() + interval '3 days', 120, 'GOR Uji');
-- Hadir di sesi baru: 1 dan 2. Hadir hanya di sesi lama: 4. Sesi depan: 5.
insert into public.attendance (event_id, member_id) values
  ('ev-baru', 'mp-1'), ('ev-baru', 'mp-2'), ('ev-lama', 'mp-4'), ('ev-depan', 'mp-5');

-- ---------------- Member aktif ----------------
select public._ok('member aktif hanya yang hadir di sesi 30 hari terakhir',
  public.pb_active_members('pb-plus-uji') = 2);
update public.members set archived_at = now() where id = 'mp-2';
select public._ok('member yang diarsipkan tidak dihitung aktif',
  public.pb_active_members('pb-plus-uji') = 1);
update public.members set archived_at = null where id = 'mp-2';

-- ---------------- Status ----------------
set role authenticated;
set request.jwt.claim.sub = '55555555-0000-0000-0000-00000000000b';
select public._ok('bukan pengurus tidak bisa melihat status paket',
  public._gagal($q$select public.pb_plus_status('pb-plus-uji')$q$));
set role anon;
select public._ok('anon tidak bisa melihat status paket',
  public._gagal($q$select public.pb_plus_status('pb-plus-uji')$q$));
set role authenticated;
set request.jwt.claim.sub = '55555555-0000-0000-0000-00000000000a';
select (public.pb_plus_status('pb-plus-uji')) as st \gset
select public._ok('status Gratis: bukan Plus, 2 aktif, batas 3, belum ditahan',
  (:'st'::jsonb ->> 'plus') = 'false'
  and (:'st'::jsonb ->> 'active_members') = '2'
  and (:'st'::jsonb ->> 'member_limit') = '3'
  and (:'st'::jsonb ->> 'blocked') = 'false'
  and (:'st'::jsonb -> 'grace_until') = 'null'::jsonb);
select public._ok('status memuat harga dari pengaturan server',
  (:'st'::jsonb ->> 'price_month') = '49000' and (:'st'::jsonb ->> 'price_year') = '490000');
set request.jwt.claim.sub = '55555555-0000-0000-0000-00000000000c';
select public._ok('admin bisa melihat status paket',
  not public._gagal($q$select public.pb_plus_status('pb-plus-uji')$q$));

-- ---------------- Masa tenggang dan penahanan ----------------
reset role;
insert into public.attendance (event_id, member_id) values ('ev-baru', 'mp-3');
set role authenticated;
set request.jwt.claim.sub = '55555555-0000-0000-0000-00000000000a';
select (public.pb_plus_status('pb-plus-uji')) as st \gset
select public._ok('mencapai batas memulai masa tenggang 30 hari, belum ditahan',
  (:'st'::jsonb ->> 'blocked') = 'false' and (:'st'::jsonb -> 'grace_until') <> 'null'::jsonb
  and (select limit_since is not null from public.pbs where id = 'pb-plus-uji'));
insert into public.members (id, pb_id, name, type) values ('mp-6', 'pb-plus-uji', 'Enam', 'tetap');
select public._ok('selama masa tenggang member baru tetap diterima',
  (select count(*) from public.members where id = 'mp-6') = 1);
select public._ok('pengurus tidak bisa mengubah masa tenggang sendiri',
  not public._gagal($q$update public.pbs set limit_since = null where id = 'pb-plus-uji'$q$)
  and (select limit_since is not null from public.pbs where id = 'pb-plus-uji'));

reset role;
update public.pbs set limit_since = now() - interval '31 days' where id = 'pb-plus-uji';
set role authenticated;
set request.jwt.claim.sub = '55555555-0000-0000-0000-00000000000a';
select (public.pb_plus_status('pb-plus-uji')) as st \gset
select public._ok('masa tenggang lewat: status ditahan', (:'st'::jsonb ->> 'blocked') = 'true');
select public._ok('masa tenggang lewat: member baru ditolak',
  public._gagal($q$insert into public.members (id, pb_id, name, type) values ('mp-7', 'pb-plus-uji', 'Tujuh', 'tetap')$q$));
reset role;
select public._ok('masa tenggang lewat: kehadiran member lama tetap bisa dicatat',
  not public._gagal($q$insert into public.attendance (event_id, member_id) values ('ev-depan', 'mp-1')$q$));

-- Turun di bawah batas mereset masa tenggang.
delete from public.attendance where member_id = 'mp-3' and event_id = 'ev-baru';
set role authenticated;
set request.jwt.claim.sub = '55555555-0000-0000-0000-00000000000a';
select public.pb_plus_status('pb-plus-uji');
select public._ok('di bawah batas lagi: masa tenggang direset',
  (select limit_since is null from public.pbs where id = 'pb-plus-uji'));

-- ---------------- Pengurus ----------------
reset role;
select public._ok('PB Gratis tidak bisa menambah pengurus kedua',
  public._gagal($q$insert into public.pb_managers (pb_id, name) values ('pb-plus-uji', 'Pengurus Dua')$q$));

-- ---------------- Pembayaran ----------------
insert into public.payments (order_id, kind, ref_id, amount, payer_id)
  values ('YB-T-uji-bulan', 'pb_plus_bulan', 'pb-plus-uji', 49000, '55555555-0000-0000-0000-00000000000a');
select public._ok('jenis pembayaran pb_plus_bulan diterima tabel payments',
  (select count(*) from public.payments where kind = 'pb_plus_bulan') = 1);
select public.mark_payment_paid('YB-T-uji-bulan', 'settlement');
select public._ok('lunas satu bulan: plan_until sekitar 1 bulan ke depan',
  (select plan_until between now() + interval '27 days' and now() + interval '32 days'
     from public.pbs where id = 'pb-plus-uji'));
select public._ok('notifikasi ganda tidak memperpanjang dua kali',
  not public.mark_payment_paid('YB-T-uji-bulan', 'settlement'));
select plan_until as sebelum from public.pbs where id = 'pb-plus-uji' \gset
insert into public.payments (order_id, kind, ref_id, amount, payer_id)
  values ('YB-T-uji-tahun', 'pb_plus_tahun', 'pb-plus-uji', 490000, '55555555-0000-0000-0000-00000000000a');
select public.mark_payment_paid('YB-T-uji-tahun', 'settlement');
select public._ok('lunas setahun: dihitung dari tanggal berakhir yang lama',
  (select plan_until between :'sebelum'::timestamptz + interval '364 days'
                         and :'sebelum'::timestamptz + interval '366 days'
     from public.pbs where id = 'pb-plus-uji'));

-- Plus: batas member tidak berlaku, pengurus sampai 5.
update public.pbs set limit_since = now() - interval '40 days' where id = 'pb-plus-uji';
insert into public.members (id, pb_id, name, type) values ('mp-8', 'pb-plus-uji', 'Delapan', 'tetap');
select public._ok('PB Plus menerima member baru walau batas Gratis terlewati',
  (select count(*) from public.members where id = 'mp-8') = 1);
insert into public.pb_managers (pb_id, name) values
  ('pb-plus-uji', 'P2'), ('pb-plus-uji', 'P3'), ('pb-plus-uji', 'P4'), ('pb-plus-uji', 'P5');
select public._ok('PB Plus punya sampai 5 pengurus',
  (select count(*) from public.pb_managers where pb_id = 'pb-plus-uji') = 5);
select public._ok('pengurus keenam ditolak',
  public._gagal($q$insert into public.pb_managers (pb_id, name) values ('pb-plus-uji', 'P6')$q$));

set role authenticated;
set request.jwt.claim.sub = '55555555-0000-0000-0000-00000000000a';
update public.pbs set plan_until = now() + interval '10 years' where id = 'pb-plus-uji';
select public._ok('pengurus tidak bisa menulis plan_until sendiri',
  (select plan_until < now() + interval '2 years' from public.pbs where id = 'pb-plus-uji'));

-- ---------------- Pengaturan ----------------
set role anon;
select public._ok('harga dan batas bisa dibaca siapa saja',
  (select value from public.pb_plus_config where key = 'price_month') = 49000);
select public._ok('anon tidak bisa mengubah pengaturan',
  public._gagal($q$update public.pb_plus_config set value = 1 where key = 'price_month'$q$)
  or (select value from public.pb_plus_config where key = 'price_month') = 49000);
set role authenticated;
set request.jwt.claim.sub = '55555555-0000-0000-0000-00000000000a';
update public.pb_plus_config set value = 1 where key = 'price_month';
select public._ok('pengurus biasa tidak bisa mengubah pengaturan',
  (select value from public.pb_plus_config where key = 'price_month') = 49000);
set request.jwt.claim.sub = '55555555-0000-0000-0000-00000000000c';
update public.pb_plus_config set value = 59000 where key = 'price_month';
select public._ok('admin bisa mengubah harga',
  (select value from public.pb_plus_config where key = 'price_month') = 59000);
reset role;

select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil_plus order by no;
select count(*) filter (where ok) as lolos, count(*) filter (where not ok) as gagal from public._hasil_plus;
