-- Uji pelanggan toko: siapa yang boleh membaca, jatah catatan per paket, dan
-- batas produk baru. Jalankan setelah tiruan dan semua migrasi. Jangan
-- dijalankan di project Supabase sungguhan: tes ini menambah pengguna palsu
-- ke auth.users.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_pelanggan (no serial, label text, ok boolean);
create function public._okp(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_pelanggan (label, ok) values (label, coalesce(ok, false)) $$;
-- True kalau perintahnya ditolak dengan pesan yang memuat [pesan].
create function public._tolak(label text, perintah text, pesan text) returns void
language plpgsql as $$
begin
  execute perintah;
  perform public._okp(label, false);
exception when others then
  perform public._okp(label || ' (' || sqlerrm || ')', sqlerrm ilike '%' || pesan || '%');
end $$;
grant insert, select on public._hasil_pelanggan to authenticated, anon;
grant usage on sequence public._hasil_pelanggan_no_seq to authenticated, anon;

insert into auth.users (id, email, raw_user_meta_data) values
  ('88888888-0000-0000-0000-00000000000a', 'toko8@contoh.id', '{"name":"Pemilik"}'),
  ('88888888-0000-0000-0000-00000000000b', 'lain8@contoh.id', '{"name":"Toko lain"}'),
  ('88888888-0000-0000-0000-00000000000c', 'admin8@contoh.id', '{"name":"Admin"}');
insert into public.admins (user_id) values ('88888888-0000-0000-0000-00000000000c');

insert into public.shops (id, owner_id, name, whatsapp, address, district, hours, status, max_products, subscribed_until) values
  ('toko-a', '88888888-0000-0000-0000-00000000000a', 'Toko A', '6281234567890', 'Jl. Uji No. 1', 'Klojen', '09.00', 'aktif', 5, now() + interval '30 days'),
  ('toko-b', '88888888-0000-0000-0000-00000000000b', 'Toko B', '6281234567891', 'Jl. Uji No. 2', 'Klojen', '09.00', 'aktif', 25, now() + interval '30 days');
insert into public.shop_offers (shop_id, plan, monthly_price, max_products, months, discount, total, status, paid_at) values
  ('toko-a', 'basic', 29000, 5, 1, 0, 29000, 'lunas', now() - interval '2 days');
insert into public.products (id, shop_id, name, category, price, description) values
  ('produk-b', 'toko-b', 'Raket B', 'raket', 100000, '');

-- ---------------- Paket Basic: 10 catatan per bulan ----------------
set role authenticated;
set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000a';
insert into public.shop_customers (id, shop_id, name, phone) values
  ('p-andi', 'toko-a', 'Andi Pratama', '6281234567892');
select public._okp('izin promosi mati sampai pelanggannya mau',
  (select not promo_ok from public.shop_customers where id = 'p-andi'));
select public._tolak('nomor yang sama tidak dobel di satu toko',
  $$insert into public.shop_customers (shop_id, name, phone) values ('toko-a', 'Andi lagi', '6281234567892')$$, 'duplicate');
insert into public.shop_services (shop_id, customer_id, item, tension, price)
  select 'toko-a', 'p-andi', 'BG-66', 24, 45000 from generate_series(1, 10);
select public._okp('10 catatan pertama diterima', (select count(*) = 10 from public.shop_services));
select public._okp('pemakaiannya terbaca', (select used = 10 from public.shop_service_usage));
select public._tolak('catatan ke-11 ditolak',
  $$insert into public.shop_services (shop_id, customer_id, item, tension) values ('toko-a', 'p-andi', 'BG-65', 23)$$, 'Jatah 10 catatan');
delete from public.shop_services where id = (select id from public.shop_services limit 1);
select public._tolak('menghapus catatan tidak menambah jatah',
  $$insert into public.shop_services (shop_id, customer_id, item, tension) values ('toko-a', 'p-andi', 'BG-65', 23)$$, 'Jatah 10 catatan');
select public._tolak('pemakaian tidak bisa diatur sendiri',
  $$update public.shop_service_usage set used = 0$$, 'permission denied');
select public._tolak('catatan pembelian hanya untuk Pro',
  $$insert into public.shop_services (shop_id, customer_id, kind, item) values ('toko-a', 'p-andi', 'grip', 'Grip handuk')$$, 'paket Pro');
select public._tolak('daftar tunggu hanya untuk Pro',
  $$insert into public.shop_waits (shop_id, customer_id, item) values ('toko-a', 'p-andi', 'Raket Titan')$$, 'paket Pro');
update public.shop_services set kind = 'grip', created_at = now() - interval '90 days', notified_at = now();
select public._okp('catatan lama tetap bisa dikabari, jenis dan waktunya tetap',
  (select bool_and(kind = 'senar' and notified_at is not null and created_at > now() - interval '1 day') from public.shop_services));

-- ---------------- Paket Pro ----------------
reset role;
insert into public.shop_offers (shop_id, plan, monthly_price, max_products, months, discount, total, status, paid_at) values
  ('toko-a', 'pro', 99000, 50, 1, 0, 99000, 'lunas', now() - interval '1 day');
set role authenticated;
insert into public.shop_services (shop_id, customer_id, item, tension) values ('toko-a', 'p-andi', 'BG-65', 23);
insert into public.shop_services (shop_id, customer_id, kind, item, remind_months, taken_at)
  values ('toko-a', 'p-andi', 'shuttlecock', 'Shuttlecock, 4 slop', 1, now());
select public._okp('Pro mencatat tanpa batas, termasuk pembelian',
  (select count(*) = 11 from public.shop_services));
insert into public.products (id, shop_id, name, category, price, description) values
  ('produk-a', 'toko-a', 'Sepatu A', 'sepatu', 100000, '');
insert into public.shop_waits (id, shop_id, customer_id, product_id, item, variant)
  values ('w1', 'toko-a', 'p-andi', 'produk-a', 'Sepatu A', '42');
select public._tolak('tidak bisa menunggu produk toko lain',
  $$insert into public.shop_waits (shop_id, customer_id, product_id, item) values ('toko-a', 'p-andi', 'produk-b', 'Raket B')$$, 'bukan dari tokomu');
delete from public.products where id = 'produk-a';
select public._okp('produk dihapus, yang menunggu tetap tercatat',
  (select product_id is null and item = 'Sepatu A' from public.shop_waits where id = 'w1'));

-- ---------------- Orang lain tidak bisa melihat ----------------
set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000b';
select public._okp('toko lain tidak melihat pelanggannya',
  (select count(*) = 0 from public.shop_customers) and (select count(*) = 0 from public.shop_services)
  and (select count(*) = 0 from public.shop_waits) and (select count(*) = 0 from public.shop_service_usage));
select public._tolak('toko lain tidak bisa menulis ke sini',
  $$insert into public.shop_customers (shop_id, name, phone) values ('toko-a', 'Penyusup', '6281234567899')$$, 'row-level security');
insert into public.shop_customers (id, shop_id, name, phone) values ('p-b', 'toko-b', 'Budi', '6281234567892');
select public._tolak('catatan tidak bisa menunjuk pelanggan toko lain',
  $$insert into public.shop_services (shop_id, customer_id, item, tension) values ('toko-b', 'p-andi', 'BG-65', 23)$$, 'foreign key');
set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000c';
select public._okp('admin juga tidak melihat nomor pelanggan',
  (select count(*) = 0 from public.shop_customers));
reset role;
set role anon;
select public._tolak('tamu ditolak', $$select count(*) from public.shop_customers$$, 'permission denied');
reset role;

-- ---------------- Paket habis ----------------
update public.shops set subscribed_until = now() - interval '1 day' where id = 'toko-a';
set role authenticated;
set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000a';
select public._tolak('paket habis tidak bisa mencatat',
  $$insert into public.shop_services (shop_id, customer_id, item, tension) values ('toko-a', 'p-andi', 'BG-65', 23)$$, 'sudah habis');
select public._okp('catatan lama tetap terbaca', (select count(*) = 11 from public.shop_services));

-- ---------------- Batas produk baru ----------------
set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000c';
select public.admin_send_offer('toko-a', 'plus', 1) \g /dev/null
select public.admin_send_offer('toko-b', 'pro', 1) \g /dev/null
reset role;
select public._okp('penawaran Plus 25 dan Pro 50 produk',
  (select array_agg(max_products order by max_products) = '{25,50}' from public.shop_offers where status = 'dikirim'));

-- ---------------- Tanggal pengajuan dijawab ----------------
update public.shops set status = 'ditolak', review_note = 'Alamat belum lengkap' where id = 'toko-b';
select public._okp('pengajuan ditolak mencatat tanggalnya',
  (select reviewed_at is not null from public.shops where id = 'toko-b'));
update public.shops set status = 'menunggu_tinjauan' where id = 'toko-b';
select public._okp('diajukan lagi: tanggalnya dikosongkan',
  (select reviewed_at is null from public.shops where id = 'toko-b'));

delete from public.shops where id = 'toko-a';
select public._okp('toko dihapus, data pelanggannya ikut terhapus',
  (select count(*) = 0 from public.shop_customers where shop_id = 'toko-a')
  and (select count(*) = 0 from public.shop_services where shop_id = 'toko-a')
  and (select count(*) = 0 from public.shop_waits where shop_id = 'toko-a'));

select no || ' ' || case when ok then 'LOLOS ' else 'GAGAL ' end || label from public._hasil_pelanggan order by no;
