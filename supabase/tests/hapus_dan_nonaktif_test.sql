-- Uji hapus PB dan toko, nonaktif, keluar dari PB, laporan, perpanjangan paket,
-- riwayat lomba, dan kabar jadwal berubah.
-- Jalankan setelah tiruan, semua migrasi, dan seed.sql. Jangan dijalankan di
-- project Supabase sungguhan: tes ini membuat dan menghapus pengguna palsu.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_tutup (no serial, label text, ok boolean);
create function public._okt(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_tutup (label, ok) values (label, coalesce(ok, false)) $$;

-- Akun dan nomor WhatsApp nomor sekian.
create function public._u(n integer) returns uuid language sql immutable as $$
  select ('eeeeeeee-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid
$$;
create function public._wa(n integer) returns text language sql immutable as $$
  select '62811200' || lpad(n::text, 4, '0')
$$;

-- Menjalankan satu perintah sebagai pengguna app. Hasilnya nilai pertama dari
-- select, kosong untuk perintah lain, atau pesan galatnya.
create function public._sebagai(n integer, perintah text) returns text
language plpgsql as $$
declare
  hasil text;
begin
  perform set_config('request.jwt.claim.sub', public._u(n)::text, true);
  set local role authenticated;
  begin
    if perintah ~ '^select ' then
      execute perintah into hasil;
    else
      execute perintah;
    end if;
  exception when others then
    hasil := 'galat: ' || sqlerrm;
  end;
  reset role;
  perform set_config('request.jwt.claim.sub', '', true);
  return hasil;
end $$;

-- Judul notifikasi HP untuk satu akun, dari yang pertama.
create function public._kabar(n integer) returns text language sql as $$
  select coalesce(string_agg(title, ', ' order by created_at, title), '-')
    from public.push_queue where user_id = public._u(n)
$$;

-- 1 pemilik PB, 2 pengurusnya, 3 dan 4 member, 5 orang luar, 6 pemilik toko,
-- 7 penyelenggara lomba, 9 admin.
insert into auth.users (id, email, raw_user_meta_data)
select public._u(n), 'tutup' || n || '@contoh.id', jsonb_build_object('name', nama)
  from (values (1, 'Pak Hendra'), (2, 'Wawan Pengurus'), (3, 'Sari Dewi'), (4, 'Dimas Pratama'),
    (5, 'Orang Luar'), (6, 'Pemilik Toko'), (7, 'Panitia'), (9, 'Admin')) v(n, nama);
insert into public.push_devices (fid, user_id, platform)
select 'hp-uji-tutup-' || lpad(n::text, 8, '0'), public._u(n), 'android'
  from unnest(array[1, 2, 3, 4, 5, 6, 7, 9]) n;
insert into public.admins (user_id) values (public._u(9));

insert into public.pbs (id, owner_id, name, venue, district, area, quota, min_level,
    max_level, member_types, fee_per_session, manager_name, manager_whatsapp, plan_until)
values ('pt-satu', public._u(1), 'PB Uji', 'GOR Uji', 'Gubeng', 'Surabaya Timur', 60, 'f', 'c',
  '{tetap,insidental}', 30000, 'Pak Hendra', public._wa(1), now() + interval '90 days');
select public._okt('admin dikabari ada PB baru', public._kabar(9) = 'PB baru: PB Uji');
insert into public.members (id, pb_id, user_id, name, type, whatsapp) values
  ('mt-3', 'pt-satu', public._u(3), 'Sari Dewi', 'tetap', public._wa(3)),
  ('mt-4', 'pt-satu', public._u(4), 'Dimas Pratama', 'insidental', null);
insert into public.pb_managers (pb_id, user_id, role, status, name, whatsapp)
values ('pt-satu', public._u(2), 'pengurus', 'aktif', 'Wawan Pengurus', public._wa(2));
insert into public.session_events (id, pb_id, title, start_at, duration_minutes, venue) values
  ('et-lalu', 'pt-satu', 'Latihan rutin', now() - interval '3 days', 120, 'GOR Uji'),
  ('et-nanti', 'pt-satu', 'Latihan rutin', now() + interval '3 days', 120, 'GOR Uji');

-- ---------------------------------------------------------------------------
-- Jadwal berubah
-- ---------------------------------------------------------------------------
delete from public.push_queue;
insert into public.rsvps (event_id, member_id, status) values ('et-nanti', 'mt-3', 'ikut');
delete from public.push_queue;
select public._sebagai(1, $$update public.session_events set title = 'Sparing', quota = 20 where id = 'et-nanti'$$);
select public._okt('nama dan kuota saja tidak dikabarkan',
  public._kabar(3) = '-' and (select schedule_changed_at is null from public.session_events where id = 'et-nanti'));
select public._sebagai(1, $$update public.session_events set start_at = '2030-11-19 13:00+00', venue = 'GOR Baru' where id = 'et-nanti'$$);
select public._okt('yang ikut dikabari jadwal barunya',
  (select title || '. ' || body from public.push_queue where user_id = public._u(3))
    = 'Jadwal PB Uji berubah. Sparing sekarang Selasa, 19 November 2030, 20.00 di GOR Baru.');
select public._okt('yang tidak ikut dan yang mengubah tidak dikabari',
  public._kabar(4) = '-' and public._kabar(1) = '-');
select public._okt('jawaban ikutnya tetap',
  (select status from public.rsvps where event_id = 'et-nanti' and member_id = 'mt-3') = 'ikut');
delete from public.push_queue;
select public._sebagai(1, $$update public.session_events set venue = 'GOR Lama' where id = 'et-lalu'$$);
select public._okt('sesi yang sudah lewat tidak ditandai',
  (select schedule_changed_at is null from public.session_events where id = 'et-lalu'));

-- ---------------------------------------------------------------------------
-- Laporan, nonaktif, dan tinjau ulang
-- ---------------------------------------------------------------------------
select public._okt('pengurus tidak bisa melaporkan PB-nya sendiri',
  public._sebagai(2, $$select public.report_pb('pt-satu', 'spam')$$) = 'galat: Kamu pengurus PB ini.');
select public._okt('alasan lainnya wajib diceritakan',
  public._sebagai(5, $$select public.report_pb('pt-satu', 'lain', '  ')$$) = 'galat: Ceritakan dulu masalahnya.');
select public._sebagai(5, $$select public.report_pb('pt-satu', 'spam')$$);
select public._sebagai(5, $$select public.report_pb('pt-satu', 'fiktif', 'GOR-nya kosong')$$);
select public._okt('melapor dua kali tetap satu laporan, dan admin dikabari',
  (select count(*) = 1 and max(reason) = 'fiktif' from public.pb_reports)
  and public._kabar(9) like 'PB Uji dilaporkan%');
select public._okt('isi laporan tidak bisa dibaca pemain',
  public._sebagai(1, $$select count(*) from public.pb_reports$$) like 'galat: permission denied%');
select public._okt('admin melihat laporan di daftar PB',
  public._sebagai(9, $$select x -> 'reports' -> 0 ->> 'note' from jsonb_array_elements(public.admin_pbs()) x where x ->> 'id' = 'pt-satu'$$)
    = 'GOR-nya kosong');
select public._okt('selain admin ditolak',
  public._sebagai(1, $$select public.admin_pbs()$$) like 'galat: Hanya admin%'
  and public._sebagai(1, $$select public.admin_suspend('pb', 'pt-satu', 'spam')$$) like 'galat: Hanya admin%'
  and public._sebagai(1, $$select public.admin_restore('pb', 'pt-satu')$$) like 'galat: Hanya admin%');

delete from public.push_queue;
select public._sebagai(9, $$select public.admin_suspend('pb', 'pt-satu', 'fiktif', 'Alamat GOR tidak ditemukan.')$$);
select public._okt('PB nonaktif hilang dari pemain dan tamu, tetap terlihat orang di dalamnya',
  public._sebagai(5, $$select count(*) from public.pbs where id = 'pt-satu'$$) = '0'
  and public._sebagai(3, $$select count(*) from public.pbs where id = 'pt-satu'$$) = '1'
  and public._sebagai(1, $$select count(*) from public.pbs where id = 'pt-satu'$$) = '1'
  and public._sebagai(9, $$select count(*) from public.pbs where id = 'pt-satu'$$) = '1');
set role anon;
select count(*) as tamu from public.pbs where id = 'pt-satu' \gset
reset role;
select public._okt('tamu bisa membuka daftar PB tanpa galat', :tamu = 0);
select public._okt('pengurusnya dikabari dan bisa membaca alasannya, member tidak',
  public._kabar(1) = 'PB Uji dinonaktifkan admin' and public._kabar(2) = 'PB Uji dinonaktifkan admin'
  and public._kabar(3) = '-'
  and public._sebagai(2, $$select note from public.moderations$$) = 'Alamat GOR tidak ditemukan.'
  and public._sebagai(3, $$select count(*) from public.moderations$$) = '0');
select public._okt('laporannya ikut selesai',
  not exists (select 1 from public.pb_reports where handled_at is null));
select public._okt('member baru ditolak, member lama tetap bisa diubah',
  public._sebagai(1, $$insert into public.members (id, pb_id, name, type) values ('mt-baru', 'pt-satu', 'Baru', 'tetap')$$)
    = 'galat: PB ini sedang tidak menerima member.'
  and public._sebagai(1, $$insert into public.members (id, pb_id, name, type) values ('mt-4', 'pt-satu', 'Dimas P.', 'tetap')
      on conflict (id) do update set name = excluded.name$$) is null);
select public._okt('perubahan member lamanya tersimpan',
  (select name from public.members where id = 'mt-4') = 'Dimas P.');
select public._okt('pengurus tidak bisa mengaktifkan sendiri',
  public._sebagai(1, $$update public.pbs set suspended_at = null, delete_at = now() where id = 'pt-satu'$$) is null
  and (select suspended_at is not null and delete_at is null from public.pbs where id = 'pt-satu'));

delete from public.push_queue;
select public._okt('member tidak bisa mengajukan tinjau ulang',
  public._sebagai(3, $$select public.appeal_suspension('pb', 'pt-satu', 'Tolong')$$) like 'galat: Hanya pengurusnya%');
select public._sebagai(1, $$select public.appeal_suspension('pb', 'pt-satu', 'Kami main di GOR Uji tiap Rabu.')$$);
select public._okt('admin dikabari, dan pengajuan kedua ditahan',
  public._kabar(9) = 'PB Uji minta ditinjau ulang'
  and public._sebagai(2, $$select public.appeal_suspension('pb', 'pt-satu', 'Lagi')$$)
    = 'galat: Pengajuan sebelumnya masih ditinjau admin.');
select public._sebagai(9, $$select public.admin_decline_appeal('pb', 'pt-satu', 'Kirim alamat lengkap GOR-nya.')$$);
select public._okt('jawabannya sampai ke pengurus',
  public._kabar(1) = 'Tinjau ulang PB Uji sudah dijawab'
  and public._sebagai(1, $$select answer from public.moderations$$) = 'Kirim alamat lengkap GOR-nya.');
select public._okt('boleh mengajukan lagi setelah dijawab',
  coalesce(public._sebagai(1, $$select public.appeal_suspension('pb', 'pt-satu', 'Jl. Uji 1')$$), '') = '');
select public._sebagai(9, $$select public.admin_restore('pb', 'pt-satu')$$);
select public._okt('aktif lagi dan tampil ke semua orang',
  public._sebagai(5, $$select count(*) from public.pbs where id = 'pt-satu'$$) = '1'
  and not exists (select 1 from public.moderations));

-- ---------------------------------------------------------------------------
-- Keluar dari PB
-- ---------------------------------------------------------------------------
select public._okt('pemilik dan pengurus tidak bisa langsung keluar',
  public._sebagai(1, $$select public.leave_pb('pt-satu')$$) like 'galat: Kamu pemilik%'
  and public._sebagai(2, $$select public.leave_pb('pt-satu')$$) like 'galat: Kamu pengurus%');
insert into public.dues (event_id, member_id, amount) values ('et-lalu', 'mt-4', 30000);
select public._okt('iuran yang belum lunas dibayar dulu',
  public._sebagai(4, $$select public.leave_pb('pt-satu')$$) like 'galat: Masih ada iuran%');
update public.dues set paid = true, received = 30000, paid_at = now() where member_id = 'mt-4';
delete from public.push_queue;
select public._sebagai(4, $$select public.leave_pb('pt-satu')$$);
select public._okt('keluar: tidak lagi member, uang lunasnya tetap tercatat, pengurus dikabari',
  public._sebagai(4, $$select public.is_pb_member('pt-satu')$$) = 'false'
  and (select count(*) = 1 from public.dues where member_id = 'mt-4' and paid)
  and public._kabar(1) = 'Dimas P. keluar dari PB Uji' and public._kabar(2) = 'Dimas P. keluar dari PB Uji');
select public._okt('tertekan dua kali tidak galat',
  coalesce(public._sebagai(4, $$select public.leave_pb('pt-satu')$$), '') = '');

-- ---------------------------------------------------------------------------
-- Hapus PB
-- ---------------------------------------------------------------------------
select public._okt('hanya pemilik yang bisa menghapus',
  public._sebagai(2, $$select public.request_close_pb('pt-satu')$$) like 'galat: Hanya pemilik%'
  and public._sebagai(9, $$select public.request_close_pb('pt-satu')$$) like 'galat: Hanya pemilik%');
select public._sebagai(1, $$delete from public.pbs where id = 'pt-satu'$$);
select public._okt('tidak bisa dihapus langsung dari tabelnya',
  exists (select 1 from public.pbs where id = 'pt-satu'));
update public.dues set refund_cancelled_at = now(), refund_status = 'perlu' where member_id = 'mt-4';
select public._okt('pengembalian uang diselesaikan dulu',
  public._sebagai(1, $$select public.request_close_pb('pt-satu')$$) like 'galat: Masih ada uang member%');
update public.dues set refund_status = 'tidakKembali' where member_id = 'mt-4';
delete from public.push_queue;
select public._sebagai(1, $$select public.request_close_pb('pt-satu')$$);
select public._okt('langsung hilang dari pemain dan member dikabari',
  public._sebagai(5, $$select count(*) from public.pbs where id = 'pt-satu'$$) = '0'
  and public._sebagai(3, $$select count(*) from public.pbs where id = 'pt-satu'$$) = '1'
  and public._kabar(3) = 'PB Uji akan dihapus' and public._kabar(1) = '-');
select public._okt('masa batalnya 7 hari',
  (select delete_at between now() + interval '6 days 23 hours' and now() + interval '7 days 1 hour'
     from public.pbs where id = 'pt-satu'));
select public._okt('tidak diteruskan ke orang lain selama dihapus',
  not exists (select 1 from public.pb_successors('pt-satu', public._u(1))));
select public.run_cleanup();
select public._okt('belum terhapus sebelum waktunya', exists (select 1 from public.pbs where id = 'pt-satu'));
select public._sebagai(1, $$select public.cancel_close_pb('pt-satu')$$);
select public._okt('batal dihapus: tampil lagi, tidak ada yang hilang',
  public._sebagai(5, $$select count(*) from public.pbs where id = 'pt-satu'$$) = '1'
  and (select count(*) = 2 from public.session_events where pb_id = 'pt-satu')
  and exists (select 1 from public.pb_successors('pt-satu', public._u(1))));
select public._sebagai(1, $$select public.request_close_pb('pt-satu')$$);
update public.pbs set delete_at = now() - interval '1 minute' where id = 'pt-satu';
insert into storage.objects (bucket_id, name) values ('pb-media', 'pt-satu/logo.jpg');
select public.run_cleanup();
select public._okt('lewat 7 hari terhapus permanen beserta isinya',
  not exists (select 1 from public.pbs where id = 'pt-satu')
  and not exists (select 1 from public.members where pb_id = 'pt-satu')
  and not exists (select 1 from public.session_events where pb_id = 'pt-satu')
  and exists (select 1 from public.deleted_files where name = 'pt-satu/logo.jpg'));

-- ---------------------------------------------------------------------------
-- Toko
-- ---------------------------------------------------------------------------
insert into public.shops (id, owner_id, name, whatsapp, address, district, hours, status, max_products, subscribed_until)
values ('tt-satu', public._u(6), 'Toko Uji', public._wa(6), 'Jl. Uji 1', 'Gubeng', 'Setiap hari', 'aktif', 5, now() + interval '6 days');
insert into public.products (id, shop_id, name, category, price) values ('prt-1', 'tt-satu', 'Raket Uji', 'raket', 100000);
select public._okt('tanpa paket yang pernah dibayar, minta penawaran dulu',
  public._sebagai(6, $$select public.renew_shop_plan(1)$$) like 'galat: Paket ini memakai harga khusus%');
insert into public.shop_offers (id, shop_id, plan, monthly_price, max_products, months, discount, total, status, paid_at)
values ('of-lama', 'tt-satu', 'plus', 49000, 10, 1, 49000, 0, 'lunas', now() - interval '24 days');
create table public._perpanjang as select public._sebagai(6, $$select public.renew_shop_plan(3)$$) as id;
select public._okt('perpanjang memakai paket yang sama dengan harga penuh',
  (select plan || ' ' || months || ' ' || total || ' ' || status from public.shop_offers o join public._perpanjang p on p.id = o.id)
    = 'plus 3 147000 dikirim'
  and public.offer_payable((select id from public._perpanjang)));
select public._okt('ditekan lagi memakai penawaran yang sama, ganti lama membuat yang baru',
  public._sebagai(6, $$select public.renew_shop_plan(3)$$) = (select id from public._perpanjang)
  and public._sebagai(6, $$select public.renew_shop_plan(1)$$) <> (select id from public._perpanjang)
  and (select count(*) = 1 from public.shop_offers where shop_id = 'tt-satu' and status = 'dikirim'));
select public.activate_offer((select id from public.shop_offers where shop_id = 'tt-satu' and status = 'dikirim'));
select public._okt('setelah dibayar, sisa hari yang lama tidak hangus',
  (select subscribed_until > now() + interval '33 days' and max_products = 10 from public.shops where id = 'tt-satu'));
select public._okt('orang lain tidak bisa memperpanjang',
  public._sebagai(5, $$select public.renew_shop_plan(1)$$) like 'galat: Akun ini belum punya toko.');

delete from public.push_queue;
update public.shops set subscribed_until = now() + interval '6 days' where id = 'tt-satu';
select public.run_shop_plan_notices();
select public.run_shop_plan_notices();
select public._okt('diingatkan sekali seminggu sebelumnya', public._kabar(6) = 'Paket Toko Uji hampir habis');
delete from public.push_queue;
update public.shops set subscribed_until = now() + interval '20 hours' where id = 'tt-satu';
select public.run_shop_plan_notices();
select public._okt('diingatkan sehari sebelumnya', public._kabar(6) = 'Paket Toko Uji habis besok');
delete from public.push_queue;
update public.shops set subscribed_until = now() - interval '1 hour' where id = 'tt-satu';
select public.run_shop_plan_notices();
select public._okt('dikabari saat habis, produknya tetap ada',
  public._kabar(6) = 'Paket Toko Uji sudah habis'
  and public._sebagai(6, $$select count(*) from public.products$$) >= '1'
  and public._sebagai(5, $$select count(*) from public.products where id = 'prt-1'$$) = '0');
update public.shops set subscribed_until = now() + interval '30 days' where id = 'tt-satu';

delete from public.push_queue;
select public._sebagai(9, $$select public.admin_suspend('toko', 'tt-satu', 'lain', 'Foto produk milik toko lain.')$$);
select public._okt('toko nonaktif dengan alasan yang bisa dibaca pemiliknya',
  not public.shop_is_listed('tt-satu') and public._kabar(6) = 'Toko Uji dinonaktifkan admin'
  and public._sebagai(6, $$select note from public.moderations$$) = 'Foto produk milik toko lain.'
  and public._sebagai(6, $$select public.renew_shop_plan(1)$$) like 'galat: Paket toko ini belum bisa%');
select public._okt('pemilik toko mengajukan tinjau ulang',
  coalesce(public._sebagai(6, $$select public.appeal_suspension('toko', 'tt-satu', 'Fotonya sudah kuganti.')$$), '') = '');
select public._sebagai(9, $$select public.admin_restore('toko', 'tt-satu')$$);
select public._okt('toko tampil lagi', public.shop_is_listed('tt-satu'));

select public._sebagai(6, $$select public.request_close_shop()$$);
select public._okt('toko yang dihapus langsung hilang dari pemain',
  not public.shop_is_listed('tt-satu') and public._sebagai(6, $$select count(*) from public.shops where id = 'tt-satu'$$) = '1');
select public._sebagai(6, $$select public.cancel_close_shop()$$);
select public._okt('batal dihapus: tampil lagi', public.shop_is_listed('tt-satu'));
select public._sebagai(6, $$select public.request_close_shop()$$);
update public.shops set delete_at = now() - interval '1 minute' where id = 'tt-satu';
insert into storage.objects (bucket_id, name) values ('toko-media', 'tt-satu/raket.jpg');
select public.run_cleanup();
select public._okt('lewat 7 hari toko dan produknya terhapus, akunnya tetap ada',
  not exists (select 1 from public.shops where id = 'tt-satu')
  and not exists (select 1 from public.products where id = 'prt-1')
  and exists (select 1 from public.deleted_files where name = 'tt-satu/raket.jpg')
  and exists (select 1 from auth.users where id = public._u(6)));

-- ---------------------------------------------------------------------------
-- Lomba
-- ---------------------------------------------------------------------------
insert into public.competitions (id, title, organizer, city, venue, start_date, end_date,
    registration_deadline, categories, contact_whatsapp, status, created_by, approved_at)
select id, 'Lomba ' || id, 'Panitia', 'Surabaya', 'GOR Uji', mulai, mulai, mulai, 'Ganda', '6281234567890',
       status, public._u(7), setuju
  from (values
    ('lt-tayang', 'tayang', current_date + 10, now()),
    ('lt-batal', 'dibatalkan', current_date + 10, null),
    ('lt-batal-lama', 'dibatalkan', current_date + 10, null),
    ('lt-selesai', 'tayang', current_date - 20, now() - interval '30 days'),
    ('lt-selesai-lama', 'tayang', current_date - 40, now() - interval '50 days'),
    ('lt-tak-dibayar', 'menunggu_bayar', current_date + 10, now() - interval '38 days')
  ) v(id, status, mulai, setuju);
insert into public.payments (order_id, kind, ref_id, amount, status, payer_id)
values ('uji-lomba-1', 'promosi_lomba', 'lt-tayang', 25000, 'lunas', public._u(7));
alter table public.competitions disable trigger competitions_touch;
update public.competitions set updated_at = now() - interval '31 days' where id in ('lt-batal-lama', 'lt-tayang');
alter table public.competitions enable trigger competitions_touch;
select public.run_cleanup();
select public._okt('hanya riwayat yang lewat 30 hari terhapus sendiri',
  (select string_agg(id, ', ' order by id) from public.competitions where created_by = public._u(7))
    = 'lt-batal, lt-selesai, lt-tayang');
select public._okt('orang lain tidak bisa menghapus lombanya',
  public._sebagai(5, $$select public.delete_competition('lt-tayang')$$) like 'galat: Hanya pembuatnya%');
select public._sebagai(7, $$select public.delete_competition('lt-tayang')$$);
select public._sebagai(9, $$select public.delete_competition('lt-batal')$$);
select public._okt('pembuat dan admin bisa menghapus, catatan bayarnya tetap ada',
  (select string_agg(id, ', ') from public.competitions where created_by = public._u(7)) = 'lt-selesai'
  and exists (select 1 from public.payments where order_id = 'uji-lomba-1'));

select public._okt('tamu tidak bisa memanggil fungsinya',
  not has_function_privilege('anon', 'public.request_close_pb(text)', 'execute')
  and not has_function_privilege('anon', 'public.report_pb(text, text, text)', 'execute')
  and not has_function_privilege('anon', 'public.admin_pbs()', 'execute')
  and not has_function_privilege('authenticated', 'public.run_cleanup()', 'execute')
  and not has_function_privilege('authenticated', 'public.drop_competition(text)', 'execute'));
\ir ../migrations/20261226090000_hapus_dan_nonaktif.sql

select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil_tutup order by no;
select count(*) filter (where ok) as lolos, count(*) filter (where not ok) as gagal from public._hasil_tutup;
