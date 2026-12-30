-- Uji titik toko di peta: siapa yang boleh mengisinya, dan titik toko lama
-- yang dibaca dari link Google Maps. Jalankan setelah tiruan dan semua
-- migrasi. Jangan dijalankan di project Supabase sungguhan: tes ini menambah
-- pengguna palsu ke auth.users.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_titik (no serial, label text, ok boolean);
create function public._okt(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_titik (label, ok) values (label, coalesce(ok, false)) $$;
grant insert, select on public._hasil_titik to authenticated, anon;
grant usage on sequence public._hasil_titik_no_seq to authenticated, anon;

insert into auth.users (id, email, raw_user_meta_data) values
  ('99999999-0000-0000-0000-00000000000a', 'toko9@contoh.id', '{"name":"Pemilik"}'),
  ('99999999-0000-0000-0000-00000000000b', 'lain9@contoh.id', '{"name":"Orang lain"}');

-- ---------------- Pengajuan baru, lalu profilnya disimpan app ----------------
set role authenticated;
set request.jwt.claim.sub = '99999999-0000-0000-0000-00000000000a';
select public.apply_partner('Toko Uji', '6281234567890', 'Jl. Uji No. 1, Lumajang',
  'Lumajang', 'Setiap hari 09.00–21.00', '', 'https://maps.app.goo.gl/AbCdEf123') \g /dev/null
update public.shops set latitude = -8.1335, longitude = 113.2244
 where owner_id = '99999999-0000-0000-0000-00000000000a';
select public._okt('pemilik mengisi titik tokonya',
  (select (latitude, longitude) = (-8.1335, 113.2244) from public.shops
    where owner_id = '99999999-0000-0000-0000-00000000000a'));
-- App versi lama tidak mengirim titiknya, dan itu tidak menghapusnya.
update public.shops set name = 'Toko Uji Baru', description = 'Senar dan grip'
 where owner_id = '99999999-0000-0000-0000-00000000000a';
select public._okt('mengubah isian lain tidak menghapus titiknya',
  (select latitude = -8.1335 from public.shops
    where owner_id = '99999999-0000-0000-0000-00000000000a'));

set request.jwt.claim.sub = '99999999-0000-0000-0000-00000000000b';
update public.shops set latitude = 0, longitude = 0 where name = 'Toko Uji Baru';
reset role;
select public._okt('akun lain tidak bisa memindahkannya',
  (select latitude = -8.1335 from public.shops where name = 'Toko Uji Baru'));

update public.shops set status = 'aktif', max_products = 25,
  subscribed_until = now() + interval '30 days' where name = 'Toko Uji Baru';
set request.jwt.claim.sub = '';
set role anon;
select public._okt('tamu membaca titik toko yang tampil',
  (select longitude = 113.2244 from public.shops where name = 'Toko Uji Baru'));
reset role;

do $$
begin
  update public.shops set latitude = 91 where name = 'Toko Uji Baru';
  perform public._okt('titik di luar bumi ditolak', false);
exception when check_violation then
  perform public._okt('titik di luar bumi ditolak', true);
end $$;

-- ---------------- Toko lama: titik dari linknya ----------------
insert into public.shops (id, name, whatsapp, address, district, hours, maps_url, latitude, longitude) values
  ('lama-app', 'Dari app', '6281234567891', 'Jl. Uji', 'Klojen', '09.00', 'https://www.google.com/maps/search/?api=1&query=-7.9666%2C112.6326', null, null),
  ('lama-tempat', 'Halaman tempat', '6281234567892', 'Jl. Uji', 'Klojen', '09.00', 'https://www.google.com/maps/place/Toko/@-7.5,112.5,17z/data=!3m1!4b1!4m6!3m5!1s0x0!8m2!3d-7.2575!4d112.7521', null, null),
  ('lama-layar', 'Hanya layar', '6281234567893', 'Jl. Uji', 'Klojen', '09.00', 'https://www.google.com/maps/@-8.1335,113.2244,15z', null, null),
  ('lama-pendek', 'Link pendek', '6281234567894', 'Jl. Uji', 'Klojen', '09.00', 'https://maps.app.goo.gl/AbCdEf123', null, null),
  ('lama-nama', 'Hanya nama', '6281234567895', 'Jl. Uji', 'Klojen', '09.00', 'https://www.google.com/maps/search/?api=1&query=Toko+Uji', null, null),
  ('lama-aneh', 'Angka aneh', '6281234567896', 'Jl. Uji', 'Klojen', '09.00', 'https://www.google.com/maps?q=812,3456', null, null),
  ('lama-kosong', 'Tanpa link', '6281234567897', 'Jl. Uji', 'Klojen', '09.00', null, null, null),
  ('sudah-ada', 'Sudah bertitik', '6281234567898', 'Jl. Uji', 'Klojen', '09.00', 'https://www.google.com/maps/@1,2,15z', -7.1, 112.1);
\ir ../migrations/20261230090000_titik_toko.sql

select public._okt('titik terbaca dari ' || label, (select (latitude, longitude) = (lat, lon) from public.shops where id = shop))
  from (values
    ('link buatan app', 'lama-app', -7.9666::float8, 112.6326::float8),
    ('titik tempatnya, bukan tengah layarnya', 'lama-tempat', -7.2575, 112.7521),
    ('link yang hanya memuat layarnya', 'lama-layar', -8.1335, 113.2244)
  ) t(label, shop, lat, lon);
select public._okt('link tanpa titik dibiarkan kosong',
  (select count(*) = 4 from public.shops
    where id in ('lama-pendek', 'lama-nama', 'lama-aneh', 'lama-kosong')
      and latitude is null and longitude is null));
select public._okt('titik yang sudah ada tidak ditimpa',
  (select (latitude, longitude) = (-7.1, 112.1) from public.shops where id = 'sudah-ada'));

select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil_titik order by no;
