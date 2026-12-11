-- Uji Statistik Pengunjung toko.
-- Jalankan setelah tiruan, semua migrasi, dan seed.sql.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_statistik (no serial, label text, ok boolean);
grant insert, select on public._hasil_statistik to authenticated, anon;
grant usage on sequence public._hasil_statistik_no_seq to authenticated, anon;
create function public._ok(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_statistik (label, ok) values (label, ok) $$;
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

-- A admin, C pemilik toko A, D pemilik toko B, E pemain biasa,
-- F pemain yang mengizinkan toko melihat minatnya.
insert into auth.users (id, email, raw_user_meta_data) values
  ('44444444-0000-0000-0000-00000000000a', 'admin@contoh.id', '{"name":"Admin"}'),
  ('44444444-0000-0000-0000-00000000000c', 'tokoa@contoh.id', '{"name":"Pemilik A"}'),
  ('44444444-0000-0000-0000-00000000000d', 'tokob@contoh.id', '{"name":"Pemilik B"}'),
  ('44444444-0000-0000-0000-00000000000e', 'pemain@contoh.id', '{"name":"Eko Biasa"}'),
  ('44444444-0000-0000-0000-00000000000f', 'peminat@contoh.id', '{"name":"Fira Peminat"}');
insert into public.admins (user_id) values ('44444444-0000-0000-0000-00000000000a');
update public.profiles set share_interest = true where id = '44444444-0000-0000-0000-00000000000f';

set role authenticated;
set request.jwt.claim.sub = '44444444-0000-0000-0000-00000000000c';
select public.apply_partner('Toko Statistik A', '6281111111111', 'Jl. Uji No. 1, Surabaya', 'Gubeng', '09.00–20.00') as toko_a \gset
insert into public.products (id, shop_id, name, category, price) values
  ('sa-1', :'toko_a', 'Raket A', 'raket', 100000),
  ('sa-2', :'toko_a', 'Grip A', 'grip', 25000);
set request.jwt.claim.sub = '44444444-0000-0000-0000-00000000000d';
select public.apply_partner('Toko Statistik B', '6282222222222', 'Jl. Uji No. 2, Surabaya', 'Gubeng', '09.00–20.00') as toko_b \gset
insert into public.products (id, shop_id, name, category, price) values
  ('sb-1', :'toko_b', 'Raket B', 'raket', 100000);
reset role;
update public.shops set status = 'aktif', max_products = 25, subscribed_until = now() + interval '30 days'
  where id in (:'toko_a', :'toko_b');

-- ---------------- Pencatatan ----------------
set role authenticated;
set request.jwt.claim.sub = '44444444-0000-0000-0000-00000000000e';
select public.record_product_event('sa-1', 'tekan', 'saran');
select public.record_product_event('sa-1', 'tekan', 'saran');
set request.jwt.claim.sub = '44444444-0000-0000-0000-00000000000f';
select public.record_product_event('sa-1', 'tekan', 'perlengkapan');
select public.record_product_event('sa-1', 'kontak', 'perlengkapan');
set request.jwt.claim.sub = '';
set role anon;
select public.record_product_event('sa-2', 'tekan', 'beranda');
select public._ok('kejadian produk yang tidak ada diabaikan diam-diam, tanpa galat',
  not public._gagal($q$select public.record_product_event('tidak-ada', 'tekan', 'beranda')$q$));
set role authenticated;
set request.jwt.claim.sub = '44444444-0000-0000-0000-00000000000e';
select public._ok('jenis atau sumber tidak dikenal ditolak',
  public._gagal($q$select public.record_product_event('sa-1', 'beli', 'saran')$q$)
  and public._gagal($q$select public.record_product_event('sa-1', 'tekan', 'iklan')$q$));
select public.record_impressions('[{"product_id":"sa-1","source":"perlengkapan"},{"product_id":"sa-1","source":"perlengkapan"},{"product_id":"sa-2","source":"saran"}]'::jsonb);
select public._ok('51 baris tayangan ditolak', public._gagal(
  $q$select public.record_impressions((select jsonb_agg('{"product_id":"sa-1","source":"saran"}'::jsonb) from generate_series(1, 51)))$q$));

-- ---------------- Hak baca ----------------
select public._ok('pemain tidak bisa membaca baris kejadian', public._gagal('select * from public.product_events'));
select public._ok('pemain tidak bisa membaca penghitung tayangan', public._gagal('select * from public.product_impressions'));
select public._ok('pemain tidak bisa memanggil shop_stats', public._gagal(format('select public.shop_stats(%L)', :'toko_a')));

set request.jwt.claim.sub = '44444444-0000-0000-0000-00000000000c';
select public._ok('pemilik tidak bisa membaca baris kejadian', public._gagal('select * from public.product_events'));
select (public.shop_stats(:'toko_a')) as st \gset
select public._ok('tekan: pemain, peminat, dan anon terhitung 3 (identik 10 detik dibuang)',
  (:'st'::jsonb->>'taps')::int = 3);
select public._ok('kontak terhitung 1', (:'st'::jsonb->>'contacts')::int = 1);
select public._ok('tayangan terhitung 3 (2 + 1)', (:'st'::jsonb->>'impressions')::int = 3);
select public._ok('produk teratas memuat Raket A dengan 2 tekan',
  :'st'::jsonb->'top_products'->0->>'name' = 'Raket A' and (:'st'::jsonb->'top_products'->0->>'taps')::int = 2);
select public._ok('sumber kunjungan terhitung per sumber',
  jsonb_array_length(:'st'::jsonb->'sources') = 3);
select public._ok('tren mingguan ada', jsonb_array_length(:'st'::jsonb->'weekly') >= 1);

select public._ok('peminat hanya yang mengizinkan: satu nama',
  (select count(*) from public.shop_interested(:'toko_a')) = 1
  and (select name from public.shop_interested(:'toko_a')) = 'Fira Peminat');

set request.jwt.claim.sub = '44444444-0000-0000-0000-00000000000d';
select public._ok('pemilik toko lain tidak bisa melihat statistik toko A',
  public._gagal(format('select public.shop_stats(%L)', :'toko_a')));
select public._ok('pemilik toko lain tidak bisa melihat peminat toko A',
  public._gagal(format('select * from public.shop_interested(%L)', :'toko_a')));

set request.jwt.claim.sub = '44444444-0000-0000-0000-00000000000a';
select public._ok('admin bisa melihat statistik toko mana pun',
  (public.shop_stats(:'toko_a')->>'taps')::int = 3);

-- ---------------- Toko tersembunyi ----------------
reset role;
update public.shops set hidden = true where id = :'toko_b';
set role authenticated;
set request.jwt.claim.sub = '44444444-0000-0000-0000-00000000000e';
select public.record_product_event('sb-1', 'tekan', 'saran');
reset role;
select public._ok('produk toko tersembunyi tidak mencatat kejadian',
  (select count(*) from public.product_events where shop_id = :'toko_b') = 0);
select public._ok('baris tanpa akun tersimpan dengan user_id kosong',
  (select count(*) from public.product_events where user_id is null) = 1);

select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil_statistik order by no;
select count(*) filter (where ok) as lolos, count(*) filter (where not ok) as gagal from public._hasil_statistik;
