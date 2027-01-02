-- Uji pencatatan kunjungan halaman toko.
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
  ('99999999-0000-0000-0000-00000000000c', 'tokok@contoh.id', '{"name":"Pemilik"}'),
  ('99999999-0000-0000-0000-00000000000e', 'pemaink@contoh.id', '{"name":"Pemain"}');

set role authenticated;
set request.jwt.claim.sub = '99999999-0000-0000-0000-00000000000c';
select public.apply_partner('Toko Kunjungan', '6281111111199', 'Jl. Uji No. 9, Surabaya', 'Gubeng', '09.00–20.00') as toko \gset

-- Belum aktif: pemain belum bisa melihat tokonya.
set request.jwt.claim.sub = '99999999-0000-0000-0000-00000000000e';
select public.record_shop_visit(:'toko');
reset role;
select public._ok('toko yang belum aktif tidak dihitung',
  (select count(*) from public.shop_visits where shop_id = :'toko') = 0);
update public.shops
   set status = 'aktif', max_products = 5, subscribed_until = now() + interval '30 days'
 where id = :'toko';

set role authenticated;
select public.record_shop_visit(:'toko');
select public.record_shop_visit(:'toko');
reset role;
select public._ok('dua kali dalam 10 detik dihitung sekali',
  (select count(*) from public.shop_visits where shop_id = :'toko') = 1);
update public.shop_visits set created_at = now() - interval '1 minute' where shop_id = :'toko';
set role authenticated;
select public.record_shop_visit(:'toko');
reset role;
select public._ok('dibuka lagi setelahnya dihitung lagi',
  (select count(*) from public.shop_visits where shop_id = :'toko') = 2);

set role anon;
set request.jwt.claim.sub = '';
select public.record_shop_visit(:'toko');
reset role;
select public._ok('tamu ikut dihitung',
  (select count(*) from public.shop_visits where shop_id = :'toko') = 3);

set role authenticated;
set request.jwt.claim.sub = '99999999-0000-0000-0000-00000000000c';
select public.record_shop_visit(:'toko');
select public._ok('pemilik melihat tokonya sendiri tidak dihitung',
  (public.shop_stats(:'toko')->>'visits')::int = 3);
select public._ok('paket Basic tetap melihat angkanya',
  public.shop_stats(:'toko')->>'level' = 'basic'
  and public.shop_stats(:'toko') ? 'visits');
select public._ok('toko yang tidak ada diabaikan',
  public._galat($q$select public.record_shop_visit('tidak-ada')$q$) is null);
select public._ok('baris mentah tidak bisa dibaca',
  public._galat('select * from public.shop_visits') is not null);
reset role;

insert into public.shop_visits (shop_id, created_at) values (:'toko', now() - interval '31 days');
set role authenticated;
select public._ok('yang lebih dari 30 hari tidak ikut',
  (public.shop_stats(:'toko')->>'visits')::int = 3);
set request.jwt.claim.sub = '99999999-0000-0000-0000-00000000000e';
select public._ok('pemain lain tetap ditolak membaca statistik',
  public._galat(format('select public.shop_stats(%L)', :'toko')) is not null);
reset role;

select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil order by no;
select format('%s lolos, %s gagal', count(*) filter (where ok), count(*) filter (where not ok)) from public._hasil;
