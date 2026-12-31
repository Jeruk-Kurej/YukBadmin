-- Uji grafik mingguan statistik toko: 8 minggu, bukan hanya 30 hari.
-- Jalankan setelah tiruan dan semua migrasi.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil (no serial, label text, ok boolean);
grant insert, select on public._hasil to authenticated, anon;
grant usage on sequence public._hasil_no_seq to authenticated, anon;
create function public._ok(label text, ok boolean) returns void
language sql as $$ insert into public._hasil (label, ok) values (label, coalesce(ok, false)) $$;
grant execute on function public._ok(text, boolean) to authenticated, anon;
create function public._galat(q text) returns text language plpgsql as $$
begin
  execute q;
  return null;
exception when others then
  return sqlerrm;
end $$;
grant execute on function public._galat(text) to authenticated, anon;

insert into auth.users (id, email, raw_user_meta_data) values
  ('88888888-0000-0000-0000-00000000000c', 'tokom@contoh.id', '{"name":"Pemilik"}'),
  ('88888888-0000-0000-0000-00000000000e', 'pemainm@contoh.id', '{"name":"Pemain"}');

set role authenticated;
set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000c';
select public.apply_partner('Toko Mingguan', '6281111111188', 'Jl. Uji No. 8, Surabaya', 'Gubeng', '09.00–20.00') as toko \gset
insert into public.products (id, shop_id, name, category, price)
  values ('tm-1', :'toko', 'Raket', 'raket', 100000);
reset role;
update public.shops
   set status = 'aktif', max_products = 10, subscribed_until = now() + interval '30 days'
 where id = :'toko';
insert into public.shop_offers (shop_id, plan, monthly_price, max_products, months, discount, total, status, paid_at)
  values (:'toko', 'plus', 1000, 10, 1, 0, 1000, 'lunas', now());

-- Senin minggu ini, waktu Jakarta.
select date_trunc('week', now() at time zone 'Asia/Jakarta')::date as senin \gset
-- Dua kali dibuka 7 minggu lalu, satu kontak 6 minggu lalu, dan satu yang
-- sudah terlalu lama.
insert into public.product_events (product_id, shop_id, kind, source, created_at) values
  ('tm-1', :'toko', 'tekan', 'saran', ((:'senin'::date - 49)::timestamp + interval '1 day') at time zone 'Asia/Jakarta'),
  ('tm-1', :'toko', 'tekan', 'saran', ((:'senin'::date - 49)::timestamp + interval '2 days') at time zone 'Asia/Jakarta'),
  ('tm-1', :'toko', 'kontak', 'saran', ((:'senin'::date - 42)::timestamp + interval '1 day') at time zone 'Asia/Jakarta'),
  ('tm-1', :'toko', 'tekan', 'saran', ((:'senin'::date - 50)::timestamp + interval '1 hour') at time zone 'Asia/Jakarta'),
  -- Senin pukul 03.00 WIB masih Minggu di UTC: tetap dihitung minggu ini.
  ('tm-1', :'toko', 'tekan', 'saran', ((:'senin'::date - 7)::timestamp + interval '3 hours') at time zone 'Asia/Jakarta');
insert into public.product_impressions (product_id, shop_id, source, day, count) values
  ('tm-1', :'toko', 'saran', :'senin'::date - 48, 30),
  ('tm-1', :'toko', 'beranda', :'senin'::date - 47, 12);

set role authenticated;
set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000c';
select public.shop_stats(:'toko')->'weekly' as w \gset
select public._ok('mulai dari 7 minggu sebelum minggu ini',
  (:'w'::jsonb->0->>'week_start')::date = :'senin'::date - 49);
select public._ok('tayangan dan tekan di minggu yang sama dijumlah',
  (:'w'::jsonb->0->>'impressions')::int = 42 and (:'w'::jsonb->0->>'taps')::int = 2);
select public._ok('kontak masuk minggunya sendiri',
  (:'w'::jsonb->1->>'week_start')::date = :'senin'::date - 42
  and (:'w'::jsonb->1->>'contacts')::int = 1);
select public._ok('batas minggunya memakai waktu Jakarta',
  (:'w'::jsonb->2->>'week_start')::date = :'senin'::date - 7
  and (:'w'::jsonb->2->>'taps')::int = 1);
select public._ok('yang lebih lama tidak ikut', jsonb_array_length(:'w'::jsonb) = 3);
select public._ok('angka 30 hari tetap 30 hari',
  (public.shop_stats(:'toko')->>'taps')::int = 1);
select public._ok('hitungan mingguan tidak bisa dipanggil langsung',
  public._galat(format('select public.shop_weekly(%L)', :'toko')) is not null);

set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000e';
select public._ok('pemain lain tetap ditolak',
  public._galat(format('select public.shop_stats(%L)', :'toko')) is not null);

reset role;
update public.shops set subscribed_until = now() - interval '1 day' where id = :'toko';
set role authenticated;
set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000c';
select public._ok('paket habis: grafiknya kosong',
  public.shop_stats(:'toko')->'weekly' = '[]');
reset role;

select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil order by no;
select format('%s lolos, %s gagal', count(*) filter (where ok), count(*) filter (where not ok)) from public._hasil;
