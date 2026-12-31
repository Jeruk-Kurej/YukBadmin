-- Uji isi iuran, biaya pelatih, pengeluaran per sesi, dan bayar dulu baru ikut.
-- Jalankan setelah tiruan dan semua migrasi. Jangan dijalankan di project
-- Supabase sungguhan: tes ini membuat dan menghapus pengguna palsu.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_uang (no serial, label text, ok boolean);
create function public._okk(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_uang (label, ok) values (label, coalesce(ok, false)) $$;
create function public._u(n integer) returns uuid language sql immutable as $$
  select ('eeeeeeee-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid
$$;

-- Menjalankan satu perintah sebagai pengguna app. Hasilnya nilai pertama dari
-- select, jumlah baris untuk perintah lain, atau pesan galatnya.
create function public._sebagai(n integer, perintah text) returns text
language plpgsql as $$
declare
  hasil text;
  baris bigint;
begin
  perform set_config('request.jwt.claim.sub', public._u(n)::text, true);
  set local role authenticated;
  begin
    if perintah ~ '^select ' then
      execute perintah into hasil;
    else
      execute perintah;
      get diagnostics baris = row_count;
      hasil := baris::text;
    end if;
  exception when others then
    hasil := 'galat: ' || sqlerrm;
  end;
  reset role;
  perform set_config('request.jwt.claim.sub', '', true);
  return hasil;
end $$;

create function public._ikut(n integer, sesi text) returns text language sql as $$
  select public._sebagai(n, format('select public.member_set_rsvp(%L, ''ikut'')', sesi))
$$;
create function public._bayar(n integer, sesi text, berkas text default 'a.jpg') returns text language sql as $$
  select public._sebagai(n, format('select public.member_join_paid(%L, %L)', sesi,
    format('us-satu/%s/%s/%s', sesi, public._u(n), berkas)))
$$;
-- "jawaban, nominal, status bukti" satu member di satu sesi.
create function public._isi(n integer, sesi text) returns text language sql as $$
  select concat_ws(', ',
    coalesce((select status from public.rsvps where event_id = sesi and member_id = 'mu-' || n), '-'),
    coalesce((select amount || coalesce(' ' || proof_status, '') || case when paid then ' lunas' else '' end
                from public.dues where event_id = sesi and member_id = 'mu-' || n), '-'))
$$;

-- 1 pemilik, 2 pengurus, 3 sampai 6 member, 7 pemilik PB lain.
insert into auth.users (id, email, raw_user_meta_data)
select public._u(n), 'uang' || n || '@contoh.id', jsonb_build_object('name', nama)
  from (values (1, 'Pak Hendra'), (2, 'Wawan'), (3, 'Rina'), (4, 'Dodi'), (5, 'Sari'),
               (6, 'Tono'), (7, 'Pemilik lain')) v(n, nama);
insert into public.pbs (id, owner_id, name, venue, district, area, quota, min_level,
    max_level, member_types, fee_per_session, manager_name, manager_whatsapp, plan_until) values
  ('us-satu', public._u(1), 'PB East', 'GOR East', 'Gubeng', 'Surabaya', 60, 'f', 'c',
   '{tetap,insidental}', 30000, 'Pak Hendra', '6281144440001', now() + interval '90 days'),
  ('us-dua', public._u(7), 'PB Lain', 'GOR Lain', 'Klojen', 'Malang', 60, 'f', 'c',
   '{tetap}', 20000, 'Pemilik lain', '6281144440007', now() + interval '90 days');
insert into public.members (id, pb_id, user_id, name, type, whatsapp)
select 'mu-' || n, 'us-satu', public._u(n), nama, 'tetap', '62811444400' || lpad(n::text, 2, '0')
  from (values (3, 'Rina'), (4, 'Dodi'), (5, 'Sari'), (6, 'Tono')) v(n, nama);
insert into public.members (id, pb_id, name, type) values ('mu-9', 'us-satu', 'Tanpa Akun', 'tetap');
insert into public.pb_managers (pb_id, user_id, role, status, name, whatsapp)
values ('us-satu', public._u(2), 'pengurus', 'aktif', 'Wawan', '6281144440002');
insert into public.session_events (id, pb_id, title, start_at, duration_minutes, venue, quota) values
  ('su-biasa', 'us-satu', 'Latihan rutin', '2030-01-02 12:00+00', 120, 'GOR East', 2),
  ('su-pelatih', 'us-satu', 'Latihan pelatih', '2030-01-03 12:00+00', 120, 'GOR East', 1),
  ('su-dulu', 'us-satu', 'Sparing', '2030-01-05 12:00+00', 120, 'GOR East', 2),
  ('su-lalu', 'us-satu', 'Latihan rutin', now() - interval '1 hour', 120, 'GOR East', null),
  ('su-lain', 'us-dua', 'Latihan rutin', '2030-01-02 12:00+00', 120, 'GOR Lain', null);

-- ---------------------------------------------------------------------------
-- Profil PB
-- ---------------------------------------------------------------------------
select public._okk('PB lama: lapangan, isi iuran, dan pelatih belum diisi',
  (select courts is null and fee_covers is null and coach_fee is null from public.pbs where id = 'us-satu'));
select public._okk('pengurus mengisi lapangan, isi iuran, dan pelatih',
  public._sebagai(2, $$update public.pbs set courts = 3, fee_covers = '{lapangan,shuttlecock}', coach_fee = 15000 where id = 'us-satu'$$) = '1');
select public._okk('isi iuran yang tidak dikenal ditolak',
  public._sebagai(2, $$update public.pbs set fee_covers = '{lapangan,parkir}' where id = 'us-satu'$$) like 'galat:%');
select public._okk('nol lapangan ditolak',
  public._sebagai(2, $$update public.pbs set courts = 0 where id = 'us-satu'$$) like 'galat:%');
select public._okk('biaya pelatih minus atau terlalu besar ditolak',
  public._sebagai(2, $$update public.pbs set coach_fee = -1 where id = 'us-satu'$$) like 'galat:%'
  and public._sebagai(2, $$update public.pbs set coach_fee = 5000001 where id = 'us-satu'$$) like 'galat:%');
select public._okk('member tidak bisa mengubahnya',
  public._sebagai(3, $$update public.pbs set coach_fee = 0 where id = 'us-satu'$$) = '0');

-- ---------------------------------------------------------------------------
-- Pengeluaran per sesi
-- ---------------------------------------------------------------------------
create table public._versi as
  select 1 as no, public.revision(e) as nilai from public.session_events e where id = 'su-biasa';
select public._okk('pengurus mencatat pengeluaran',
  public._sebagai(2, $$insert into public.session_expenses (id, event_id, kind, amount, note)
    values ('xu-1', 'su-biasa', 'lapangan', 60000, '2 lapangan, 2 jam')$$) = '1');
insert into public._versi select 2, public.revision(e) from public.session_events e where id = 'su-biasa';
select public._okk('pengurus lain di PB yang sama melihatnya',
  public._sebagai(1, $$select amount from public.session_expenses where id = 'xu-1'$$) = '60000');
select public._okk('pengurus mengubahnya',
  public._sebagai(1, $$update public.session_expenses set amount = 70000 where id = 'xu-1'$$) = '1');
insert into public._versi select 3, public.revision(e) from public.session_events e where id = 'su-biasa';
select public._okk('member dan pengurus PB lain tidak melihatnya',
  public._sebagai(3, $$select count(*) from public.session_expenses$$) = '0'
  and public._sebagai(7, $$select count(*) from public.session_expenses$$) = '0');
select public._okk('member dan pengurus PB lain tidak bisa mencatat',
  public._sebagai(3, $$insert into public.session_expenses (id, event_id, kind, amount) values ('xu-2', 'su-biasa', 'lainnya', 1000)$$) like 'galat:%'
  and public._sebagai(7, $$insert into public.session_expenses (id, event_id, kind, amount) values ('xu-3', 'su-biasa', 'lainnya', 1000)$$) like 'galat:%');
select public._okk('member dan pengurus PB lain tidak bisa menghapus',
  public._sebagai(3, $$delete from public.session_expenses where id = 'xu-1'$$) = '0'
  and public._sebagai(7, $$delete from public.session_expenses where id = 'xu-1'$$) = '0');
select public._okk('tidak bisa dipindah ke sesi PB lain',
  public._sebagai(2, $$update public.session_expenses set event_id = 'su-lain' where id = 'xu-1'$$) like 'galat:%');
select public._okk('nominal nol dan jenis yang tidak dikenal ditolak',
  public._sebagai(2, $$insert into public.session_expenses (id, event_id, kind, amount) values ('xu-4', 'su-biasa', 'lainnya', 0)$$) like 'galat:%'
  and public._sebagai(2, $$insert into public.session_expenses (id, event_id, kind, amount) values ('xu-5', 'su-biasa', 'parkir', 1000)$$) like 'galat:%');
select public._okk('pengurus menghapusnya',
  public._sebagai(2, $$delete from public.session_expenses where id = 'xu-1'$$) = '1');
insert into public._versi select 4, public.revision(e) from public.session_events e where id = 'su-biasa';
select public._okk('versi sesinya berganti tiap pengeluaran dicatat, diubah, dan dihapus',
  (select count(distinct nilai) = 4 from public._versi));
insert into public.session_events (id, pb_id, title, start_at, duration_minutes, venue)
values ('su-buang', 'us-satu', 'Latihan batal', '2030-02-01 12:00+00', 120, 'GOR East');
insert into public.session_expenses (id, event_id, kind, amount) values ('xu-6', 'su-buang', 'konsumsi', 5000);
select public._sebagai(2, $$delete from public.session_events where id = 'su-buang'$$);
select public._okk('sesi dihapus, pengeluarannya ikut terhapus',
  not exists (select 1 from public.session_events where id = 'su-buang')
  and not exists (select 1 from public.session_expenses where id = 'xu-6'));

-- ---------------------------------------------------------------------------
-- Biaya pelatih
-- ---------------------------------------------------------------------------
select public._ikut(3, 'su-biasa');
select public._okk('sesi tanpa pelatih: tagihannya iuran PB', public._isi(3, 'su-biasa') = 'ikut, 30000');
select public._okk('pengurus memasang biaya pelatih di satu sesi',
  public._sebagai(2, $$update public.session_events set coach_fee = 15000 where id = 'su-pelatih'$$) = '1');
select public._ikut(3, 'su-pelatih');
select public._ikut(4, 'su-pelatih');
select public._okk('sesi dengan pelatih: tagihannya ditambah pelatih', public._isi(3, 'su-pelatih') = 'ikut, 45000');
select public._okk('yang masuk daftar tunggu belum ditagih', public._isi(4, 'su-pelatih') = 'tunggu, -');
select public._sebagai(3, $$select public.member_set_rsvp('su-pelatih', 'tidak')$$);
select public._okk('yang naik dari daftar tunggu juga ditagih dengan pelatihnya',
  public._isi(4, 'su-pelatih') = 'ikut, 45000');
update public.session_events set coach_fee = 0 where id = 'su-pelatih';
delete from public.dues where event_id = 'su-pelatih';
delete from public.rsvps where event_id = 'su-pelatih';
select public._ikut(5, 'su-pelatih');
select public._okk('pelatih yang sudah termasuk iuran tidak menambah tagihan',
  public._isi(5, 'su-pelatih') = 'ikut, 30000');
update public.session_events set coach_fee = 5000000 where id = 'su-pelatih';
delete from public.dues where event_id = 'su-pelatih';
delete from public.rsvps where event_id = 'su-pelatih';
select public._ikut(5, 'su-pelatih');
select public._okk('tagihan tidak melewati batas nominal', public._isi(5, 'su-pelatih') = 'ikut, 5000000');

-- ---------------------------------------------------------------------------
-- Bayar dulu, baru ikut
-- ---------------------------------------------------------------------------
update public.pbs set dues_system = coalesce(dues_system, '{}'::jsonb)
    || '{"timing": "sebelum", "payFirst": true}'::jsonb where id = 'us-satu';
update public.session_events set coach_fee = 15000 where id = 'su-dulu';
insert into public.push_devices (fid, user_id, platform)
select 'hp-uji-uang-' || lpad(n::text, 8, '0'), public._u(n), 'android' from generate_series(1, 6) n;
delete from public.push_queue;

select public._okk('belum bayar: jawaban ikut ditolak dengan alasannya',
  public._ikut(3, 'su-dulu') = 'galat: Kirim bukti bayar dulu supaya tercatat ikut.');
select public._okk('tidak ada yang tercatat', public._isi(3, 'su-dulu') = '-, -');
select public._okk('menjawab tidak ikut tetap bisa',
  public._sebagai(3, $$select public.member_set_rsvp('su-dulu', 'tidak')$$) is not distinct from ''
  and public._isi(3, 'su-dulu') = 'tidak, -');
select public._okk('bukti di folder akun lain ditolak dan tidak ada yang tercatat',
  public._sebagai(3, format($$select public.member_join_paid('su-dulu', 'us-satu/su-dulu/%s/a.jpg')$$, public._u(4)))
    = 'galat: Letak berkas bukti tidak sesuai.'
  and public._isi(3, 'su-dulu') = 'tidak, -');
select public._okk('bukti untuk sesi lain ditolak',
  public._sebagai(3, format($$select public.member_join_paid('su-dulu', 'us-satu/su-biasa/%s/a.jpg')$$, public._u(3)))
    = 'galat: Letak berkas bukti tidak sesuai.');
select public._okk('bukan member ditolak',
  public._bayar(7, 'su-dulu') = 'galat: Kamu bukan member PB ini.');
select public._okk('sesi yang sudah mulai ditolak',
  public._bayar(3, 'su-lalu') = 'galat: Sesi sudah dimulai.');
select public._okk('sesi yang tidak ada ditolak',
  public._bayar(3, 'su-hilang') = 'galat: Sesi tidak ditemukan.');

select public._okk('kirim bukti: langsung tercatat ikut', public._bayar(3, 'su-dulu') = 'ikut');
select public._okk('tagihannya termasuk pelatih dan buktinya menunggu dicek',
  public._isi(3, 'su-dulu') = 'ikut, 45000 menunggu');
select public._okk('pengurus dikabari sekali untuk satu bukti',
  (select count(*) = 2 and count(distinct user_id) = 2
     from public.push_queue where topic = 'bukti|us-satu|su-dulu'));
select public._bayar(3, 'su-dulu', 'b.jpg');
select public._okk('dikirim lagi: tidak dobel, buktinya yang terbaru',
  (select count(*) from public.dues where event_id = 'su-dulu') = 1
  and (select count(*) from public.rsvps where event_id = 'su-dulu') = 1
  and (select proof_path like '%/b.jpg' from public.dues where event_id = 'su-dulu' and member_id = 'mu-3'));

select public._okk('pengurus tetap bisa mengikutkan yang belum bayar',
  public._sebagai(2, $$insert into public.rsvps (event_id, member_id, status) values ('su-dulu', 'mu-9', 'ikut')$$) = '1');
select public._okk('sudah penuh: buktinya tidak dicatat, supaya tidak ada yang tercatat setengah',
  public._bayar(4, 'su-dulu') = 'penuh' and public._isi(4, 'su-dulu') = '-, -');
select public._okk('sudah penuh: masuk daftar tunggu tanpa bayar dulu',
  public._ikut(4, 'su-dulu') is not distinct from '' and public._isi(4, 'su-dulu') = 'tunggu, -');
delete from public.rsvps where event_id = 'su-dulu' and member_id = 'mu-9';
select public._okk('dapat tempat dari daftar tunggu: tercatat ikut dan ditagih',
  public._isi(4, 'su-dulu') = 'ikut, 45000');
select public._okk('yang sudah tercatat ikut tetap bisa mengirim buktinya',
  public._bayar(4, 'su-dulu') = 'ikut' and public._isi(4, 'su-dulu') = 'ikut, 45000 menunggu');

-- Batal setelah bayar, uangnya masih di pengurus: tidak diminta bayar lagi.
update public.session_events set quota = 5 where id = 'su-dulu';
update public.dues set paid = true, paid_at = now(), proof_status = 'disetujui' where event_id = 'su-dulu' and member_id = 'mu-3';
select public._sebagai(3, $$select public.member_set_rsvp('su-dulu', 'tidak')$$);
select public._okk('sudah bayar lalu batal: ikut lagi tanpa bayar dua kali',
  public._ikut(3, 'su-dulu') is not distinct from '' and public._isi(3, 'su-dulu') = 'ikut, 45000 disetujui lunas');
select public._sebagai(3, $$select public.member_set_rsvp('su-dulu', 'tidak')$$);
update public.dues set refund_status = 'selesai', refund_done_at = now() where event_id = 'su-dulu' and member_id = 'mu-3';
select public._okk('uangnya sudah dikembalikan: bayar dulu lagi',
  public._ikut(3, 'su-dulu') = 'galat: Kirim bukti bayar dulu supaya tercatat ikut.'
  and public._bayar(3, 'su-dulu', 'c.jpg') = 'ikut'
  and public._isi(3, 'su-dulu') = 'ikut, 45000 menunggu');
-- Baru dibayar sebagian, batal, lalu mau ikut lagi: sisanya dulu.
update public.dues set received = 20000, received_at = now(), proof_status = 'disetujui' where event_id = 'su-dulu' and member_id = 'mu-3';
select public._sebagai(3, $$select public.member_set_rsvp('su-dulu', 'tidak')$$);
select public._okk('baru dibayar sebagian: sisanya dulu',
  public._ikut(3, 'su-dulu') = 'galat: Kirim bukti bayar dulu supaya tercatat ikut.');

update public.session_events set coach_fee = null where id = 'su-dulu';
update public.pbs set fee_per_session = 0 where id = 'us-satu';
select public._okk('sesi gratis: langsung ikut', public._ikut(5, 'su-dulu') is not distinct from '' and public._isi(5, 'su-dulu') = 'ikut, 0');
update public.pbs set fee_per_session = 30000,
  dues_system = dues_system || '{"timing": "setelahTetap"}'::jsonb where id = 'us-satu';
select public._okk('dibayar setelah main: langsung ikut walau pilihannya masih menyala',
  public._ikut(6, 'su-dulu') is not distinct from '' and public._isi(6, 'su-dulu') = 'ikut, -');
delete from public.rsvps where event_id = 'su-dulu' and member_id = 'mu-6';
select public._okk('aturannya baru diganti saat bukti dikirim: uangnya tetap tercatat',
  public._bayar(6, 'su-dulu') = 'ikut' and public._isi(6, 'su-dulu') = 'ikut, 30000 menunggu');
update public.pbs set dues_system = dues_system || '{"timing": "sebelum", "payFirst": false}'::jsonb where id = 'us-satu';
delete from public.rsvps where event_id = 'su-biasa';
delete from public.dues where event_id = 'su-biasa';
select public._okk('PB yang tidak meminta bayar dulu: langsung ikut dan ditagih',
  public._ikut(4, 'su-biasa') is not distinct from '' and public._isi(4, 'su-biasa') = 'ikut, 30000');
select public._okk('fungsi hitungannya tidak bisa dipanggil dari app',
  public._sebagai(3, $$select public.pay_first_amount('su-dulu', 'mu-3')$$) like 'galat: permission denied%');
select public._okk('yang belum masuk tidak bisa mengirim bukti atau melihat pengeluaran',
  not has_function_privilege('anon', 'public.member_join_paid(text, text)', 'execute')
  and not has_table_privilege('anon', 'public.session_expenses', 'select'));

select case when ok then 'LOLOS ' else 'GAGAL ' end || label from public._hasil_uang order by no;
drop table public._hasil_uang, public._versi;
drop function public._okk(text, boolean), public._ikut(integer, text), public._bayar(integer, text, text),
  public._isi(integer, text), public._sebagai(integer, text);
delete from auth.users where id::text like 'eeeeeeee-%';
drop function public._u(integer);
