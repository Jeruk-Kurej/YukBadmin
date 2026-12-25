-- Uji isi langganan: jatah foto catatan dan statistik toko per paket.
-- Jalankan setelah tiruan, semua migrasi, dan seed.sql. Jangan dijalankan di
-- project Supabase sungguhan: tes ini menambah pengguna palsu ke auth.users.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_isi (no serial, label text, ok boolean);
grant insert, select on public._hasil_isi to authenticated, anon;
grant usage on sequence public._hasil_isi_no_seq to authenticated, anon;
create function public._ok(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_isi (label, ok) values (label, ok) $$;
grant execute on function public._ok(text, boolean) to authenticated, anon;
-- Pesan galatnya, atau null kalau berhasil.
create function public._galat(q text) returns text language plpgsql as $$
begin
  execute q;
  return null;
exception when others then
  return sqlerrm;
end $$;
grant execute on function public._galat(text) to authenticated, anon;

insert into auth.users (id, email, raw_user_meta_data) values
  ('77777777-0000-0000-0000-00000000000a', 'pengurus7@contoh.id', '{"name":"Pengurus"}'),
  ('77777777-0000-0000-0000-00000000000b', 'lain7@contoh.id', '{"name":"Orang Lain"}'),
  ('77777777-0000-0000-0000-00000000000c', 'toko7@contoh.id', '{"name":"Pemilik Toko"}'),
  ('77777777-0000-0000-0000-00000000000d', 'admin7@contoh.id', '{"name":"Admin"}'),
  ('77777777-0000-0000-0000-00000000000e', 'minat7@contoh.id', '{"name":"Fira Peminat"}');
insert into public.admins (user_id) values ('77777777-0000-0000-0000-00000000000d');
update public.profiles set share_interest = true where id = '77777777-0000-0000-0000-00000000000e';

-- ---------------- Foto catatan ----------------
set role authenticated;
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000a';
insert into public.pbs (id, name, venue, district, area, quota, min_level, max_level, member_types, fee_per_session, manager_name, manager_whatsapp)
  values ('pb-foto', 'PB Foto', 'GOR Uji', 'Gubeng', 'Surabaya Timur', 50, 'f', 'c', '{tetap}', 50000, 'Andi', '628122223333');
select public._ok('lima foto pertama PB Gratis diterima',
  (select bool_and(public._galat($q$select public.claim_note_scan('pb-foto')$q$) is null)
     from generate_series(1, 5)));
select public._ok('foto keenam ditolak dan diarahkan ke Plus',
  public._galat($q$select public.claim_note_scan('pb-foto')$q$) like 'Foto percobaanmu sudah habis%');
select public._ok('app lama tanpa id PB memakai jatah yang sama',
  public._galat($q$select public.claim_note_scan()$q$) like 'Foto percobaanmu sudah habis%');
select public._ok('status menyebut jatahnya',
  (public.pb_plus_status('pb-foto')->>'notes_used')::int = 5
  and (public.pb_plus_status('pb-foto')->>'notes_free')::int = 5
  and (public.pb_plus_status('pb-foto')->>'notes_plus')::int = 100);
select public._ok('pengurus tidak bisa mengembalikan jatahnya sendiri',
  public._galat($q$select public.release_note_scan(1)$q$) is not null);
select public._ok('pengurus tidak bisa membaca atau menghapus catatan jatah',
  public._galat('select * from public.note_scans') is not null
  and public._galat('delete from public.note_scans') is not null);
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000b';
select public._ok('bukan pengurus ditolak',
  public._galat($q$select public.claim_note_scan('pb-foto')$q$) is not null
  and public._galat($q$select public.claim_note_scan()$q$) is not null);
set role anon;
select public._ok('tanpa akun ditolak',
  public._galat($q$select public.claim_note_scan('pb-foto')$q$) is not null);
reset role;

set role service_role;
select public.release_note_scan((select max(id) from public.note_scans));
reset role;
set role authenticated;
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000a';
select public._ok('foto yang gagal dibaca mengembalikan satu jatah',
  public._galat($q$select public.claim_note_scan('pb-foto')$q$) is null
  and public._galat($q$select public.claim_note_scan('pb-foto')$q$) is not null);
reset role;

update public.pbs set plan_until = now() + interval '30 days' where id = 'pb-foto';
update public.note_scans set created_at = now() - interval '40 days';
set role authenticated;
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000a';
select public._ok('Plus: foto bulan lalu tidak dihitung',
  (public.pb_plus_status('pb-foto')->>'notes_used')::int = 0
  and public._galat($q$select public.claim_note_scan('pb-foto')$q$) is null);
reset role;
update public.pb_plus_config set value = 3 where key = 'notes_plus';
set role authenticated;
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000a';
select public._ok('Plus: batas pengaman per bulan',
  public._galat($q$select public.claim_note_scan('pb-foto')$q$) is null
  and public._galat($q$select public.claim_note_scan('pb-foto')$q$) is null
  and public._galat($q$select public.claim_note_scan('pb-foto')$q$) like 'Sudah 3 foto bulan ini%');
reset role;
update public.pb_plus_config set value = 100 where key = 'notes_plus';
insert into public.note_scans (pb_id, ok) select 'pb-foto', false from generate_series(1, 60);
set role authenticated;
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000a';
select public._ok('foto gagal yang terlalu banyak tetap dihentikan',
  public._galat($q$select public.claim_note_scan('pb-foto')$q$) like 'Terlalu banyak foto hari ini%');

-- ---------------- Statistik toko ----------------
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000c';
select public.apply_partner('Toko Paket', '6281111111177', 'Jl. Uji No. 7, Surabaya', 'Gubeng', '09.00–20.00') as toko \gset
insert into public.products (id, shop_id, name, category, price) values ('tp-1', :'toko', 'Raket', 'raket', 100000);
reset role;
update public.shops set status = 'aktif', max_products = 5, subscribed_until = now() + interval '30 days' where id = :'toko';
set role authenticated;
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000e';
select public.record_product_event('tp-1', 'tekan', 'saran');
reset role;

create function public._paket(p_toko text, p_plan text) returns void language sql security definer as $$
  insert into public.shop_offers (shop_id, plan, monthly_price, max_products, months, discount, total, status, paid_at)
  values (p_toko, p_plan, 1000, 5, 1, 0, 1000, 'lunas', clock_timestamp());
$$;
select public._paket(:'toko', 'basic');
set role authenticated;
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000c';
select public.shop_stats(:'toko') as st \gset
select public._ok('Basic: angka dasar saja',
  :'st'::jsonb->>'level' = 'basic' and (:'st'::jsonb->>'taps')::int = 1
  and :'st'::jsonb->'top_products' = '[]' and :'st'::jsonb->'weekly' = '[]'
  and :'st'::jsonb->'sources' = '[]'
  and (select count(*) from public.shop_interested(:'toko')) = 0);
reset role;
select public._paket(:'toko', 'plus');
set role authenticated;
select public.shop_stats(:'toko') as st \gset
select public._ok('Plus: lengkap, tanpa nama peminat',
  :'st'::jsonb->>'level' = 'plus' and jsonb_array_length(:'st'::jsonb->'top_products') = 1
  and jsonb_array_length(:'st'::jsonb->'sources') = 1
  and (select count(*) from public.shop_interested(:'toko')) = 0);
reset role;
select public._paket(:'toko', 'pro');
set role authenticated;
select public._ok('Pro: nama peminat yang mengizinkan',
  (select string_agg(name, ',') from public.shop_interested(:'toko')) = 'Fira Peminat');
select public._ok('hitungan lengkap tidak bisa dipanggil langsung',
  public._galat(format('select public.shop_stats_full(%L)', :'toko')) is not null
  and public._galat(format('select * from public.shop_interested_full(%L)', :'toko')) is not null
  and public._galat(format('select public.shop_stats_level(%L)', :'toko')) is not null);
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000b';
select public._ok('orang lain tetap tidak bisa membaca statistik',
  public._galat(format('select public.shop_stats(%L)', :'toko')) is not null
  and public._galat(format('select * from public.shop_interested(%L)', :'toko')) is not null);
reset role;
update public.shops set subscribed_until = now() - interval '1 day' where id = :'toko';
set role authenticated;
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000c';
select public._ok('paket habis: kembali ke angka dasar',
  public.shop_stats(:'toko')->>'level' = 'basic');
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000d';
select public._ok('admin melihat semuanya', public.shop_stats(:'toko')->>'level' = 'pro');
reset role;

select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil_isi order by no;
select count(*) filter (where ok) as lolos, count(*) filter (where not ok) as gagal from public._hasil_isi;
