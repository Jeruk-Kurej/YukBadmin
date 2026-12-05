-- Uji "ditinjau dulu, bayar belakangan" untuk lomba dan toko partner.
-- Jalankan setelah tiruan, semua migrasi, dan seed.sql.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_tinjau (no serial, label text, ok boolean);
grant insert, select on public._hasil_tinjau to authenticated, anon;
grant usage on sequence public._hasil_tinjau_no_seq to authenticated, anon;
create function public._ok(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_tinjau (label, ok) values (label, ok) $$;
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

-- A admin, P penyelenggara, T pemilik toko, U pemilik toko lain.
insert into auth.users (id, email, raw_user_meta_data) values
  ('33333333-0000-0000-0000-00000000000a', 'admin@contoh.id', '{"name":"Admin"}'),
  ('33333333-0000-0000-0000-00000000000b', 'panitia@contoh.id', '{"name":"Panitia"}'),
  ('33333333-0000-0000-0000-00000000000c', 'toko@contoh.id', '{"name":"Toko"}'),
  ('33333333-0000-0000-0000-00000000000d', 'toko2@contoh.id', '{"name":"Toko Dua"}');
insert into public.admins (user_id) values ('33333333-0000-0000-0000-00000000000a');

select public._ok('toko contoh lama tetap tampil', (select count(*) from public.shops where status = 'aktif' and max_products = 25) >= 1);

set role authenticated;

-- ---------------- Lomba ----------------
set request.jwt.claim.sub = '33333333-0000-0000-0000-00000000000b';
insert into public.competitions (id, title, organizer, city, venue, start_date, end_date,
  registration_deadline, categories, contact_whatsapp, status)
values ('lomba-uji', 'Lomba Uji', 'Panitia', 'Surabaya', 'GOR Uji', current_date + 30,
  current_date + 31, current_date + 20, 'Ganda putra', '6281234567890', 'tayang');
select public._ok('pengajuan lomba selalu menunggu tinjauan',
  (select status from public.competitions where id = 'lomba-uji') = 'menunggu_tinjauan');
select public._ok('penyelenggara tidak bisa menyetujui sendiri', public._gagal(
  $q$select public.admin_review_competition('lomba-uji', true)$q$));
select public._ok('lomba belum disetujui tidak bisa dibayar', not public.competition_payable('lomba-uji'));

set request.jwt.claim.sub = '33333333-0000-0000-0000-00000000000a';
select public._ok('tolak tanpa alasan ditolak', public._gagal(
  $q$select public.admin_review_competition('lomba-uji', false, '')$q$));
select public.admin_review_competition('lomba-uji', false, 'Poster belum jelas');
select public._ok('lomba ditolak dengan alasan',
  (select status = 'ditolak' and review_note = 'Poster belum jelas' from public.competitions where id = 'lomba-uji'));

set request.jwt.claim.sub = '33333333-0000-0000-0000-00000000000b';
update public.competitions set title = 'Lomba Uji Diperbaiki' where id = 'lomba-uji';
select public._ok('perbaikan mengajukan ulang',
  (select status from public.competitions where id = 'lomba-uji') = 'menunggu_tinjauan');

set request.jwt.claim.sub = '33333333-0000-0000-0000-00000000000a';
select public.admin_review_competition('lomba-uji', true);
select public._ok('disetujui menunggu bayar',
  (select status = 'menunggu_bayar' and approved_at is not null from public.competitions where id = 'lomba-uji'));
select public._ok('lomba disetujui bisa dibayar', public.competition_payable('lomba-uji'));

set request.jwt.claim.sub = '33333333-0000-0000-0000-00000000000b';
select public._ok('penyelenggara tidak bisa mengubah lomba yang sudah disetujui', public._gagal(
  $q$update public.competitions set title = 'Ganti' where id = 'lomba-uji'$q$));
reset role;
update public.competitions set approved_at = now() - interval '8 days' where id = 'lomba-uji';
set role authenticated;
select public._ok('lewat 7 hari tidak bisa dibayar', not public.competition_payable('lomba-uji'));
select public.cancel_competition('lomba-uji');
select public._ok('penyelenggara bisa membatalkan',
  (select status from public.competitions where id = 'lomba-uji') = 'dibatalkan');

-- ---------------- Toko ----------------
set request.jwt.claim.sub = '33333333-0000-0000-0000-00000000000c';
select public.apply_partner('Toko Uji Raket', '6281111111111', 'Jl. Uji No. 1, Surabaya', 'Gubeng', '09.00–20.00') as toko_id \gset
select public._ok('pengajuan toko menunggu tinjauan',
  (select status = 'menunggu_tinjauan' and max_products = 0 from public.shops where id = :'toko_id'));
select public._ok('tidak bisa mengajukan dua toko', public._gagal(
  $q$select public.apply_partner('Toko Lain', '6281111111111', 'Jl. Uji No. 2, Surabaya', 'Gubeng', '09.00')$q$));
insert into public.products (id, shop_id, name, category, price) select 'p-' || g, :'toko_id', 'Produk ' || g, 'raket', 100000 from generate_series(1, 7) g;
select public._ok('pemilik bisa mengisi produk sebelum aktif',
  (select count(*) from public.products where shop_id = :'toko_id') = 7);
update public.shops set status = 'aktif', max_products = 500 where id = :'toko_id';
select public._ok('pemilik tidak bisa mengaktifkan tokonya sendiri',
  (select status = 'menunggu_tinjauan' and max_products = 0 from public.shops where id = :'toko_id'));

set request.jwt.claim.sub = '';
set role anon;
select public._ok('produk toko yang belum aktif tidak tampil ke pengunjung',
  (select count(*) from public.products where shop_id = :'toko_id') = 0);
set role authenticated;

set request.jwt.claim.sub = '33333333-0000-0000-0000-00000000000a';
select public._ok('kesepakatan khusus tanpa harga ditolak', public._gagal(
  format($q$select public.admin_send_offer(%L, 'khusus', 1)$q$, :'toko_id')));
select public.admin_reject_shop(:'toko_id', 'Data alamat kurang lengkap');

set request.jwt.claim.sub = '33333333-0000-0000-0000-00000000000c';
select public._ok('pemilik melihat alasan penolakan',
  (select review_note from public.shops where id = :'toko_id') = 'Data alamat kurang lengkap');
select public.resubmit_partner();

set request.jwt.claim.sub = '33333333-0000-0000-0000-00000000000a';
select public.admin_send_offer(:'toko_id', 'basic', 3, 49000, 'Bulan pertama gratis') as tawar_id \gset
select public._ok('harga paket dari server, potongan dihitung',
  (select total = 49000 * 3 - 49000 and max_products = 5 and monthly_price = 49000 from public.shop_offers where id = :'tawar_id'));
select public._ok('toko berstatus ditawari', (select status from public.shops where id = :'toko_id') = 'ditawari');

set request.jwt.claim.sub = '33333333-0000-0000-0000-00000000000d';
select public._ok('toko lain tidak melihat penawaran', (select count(*) from public.shop_offers) = 0);
select public._ok('toko lain tidak bisa menolak penawaran', public._gagal(
  format($q$select public.decline_offer(%L)$q$, :'tawar_id')));

set request.jwt.claim.sub = '33333333-0000-0000-0000-00000000000c';
select public._ok('pemilik melihat penawarannya', (select count(*) from public.shop_offers where id = :'tawar_id') = 1);
select public._ok('penawaran bisa dibayar', public.offer_payable(:'tawar_id'));
select public._ok('pemilik tidak bisa memanggil aktivasi langsung', public._gagal(
  format($q$select public.activate_offer(%L)$q$, :'tawar_id')));

reset role;
insert into public.payments (order_id, kind, ref_id, amount, payer_id)
values ('YB-UJI-0001', 'penawaran_toko', :'tawar_id', 98000, '33333333-0000-0000-0000-00000000000c');
select public.mark_payment_paid('YB-UJI-0001', 'settlement');
select public._ok('setelah lunas toko aktif dengan batas 5 dan 3 bulan',
  (select status = 'aktif' and max_products = 5
          and subscribed_until > now() + interval '85 days' from public.shops where id = :'toko_id'));

set request.jwt.claim.sub = '';
set role anon;
select public._ok('hanya 5 produk pertama yang tampil',
  (select count(*) from public.products where shop_id = :'toko_id') = 5);
set role authenticated;
set request.jwt.claim.sub = '33333333-0000-0000-0000-00000000000c';
select public._ok('pemilik tetap melihat semua produknya',
  (select count(*) from public.products where shop_id = :'toko_id') = 7);
select public._ok('produk baru ditolak kalau batas tercapai', public._gagal(
  format($q$insert into public.products (shop_id, name, category, price) values (%L, 'Produk 8', 'senar', 50000)$q$, :'toko_id')));

reset role;
select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil_tinjau order by no;
select count(*) filter (where ok) as lolos, count(*) filter (where not ok) as gagal from public._hasil_tinjau;
