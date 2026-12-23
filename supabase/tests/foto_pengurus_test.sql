-- Uji foto pengurus yang ikut foto profil pemilik PB. Jalankan setelah tiruan,
-- semua migrasi, dan seed.sql. Jangan dijalankan di project Supabase
-- sungguhan: tes ini menambah pengguna palsu ke auth.users.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_pengurus (no serial, label text, ok boolean);
grant insert, select on public._hasil_pengurus to authenticated, anon;
grant usage on sequence public._hasil_pengurus_no_seq to authenticated, anon;
create function public._okp(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_pengurus (label, ok) values (label, coalesce(ok, false)) $$;
create function public._foto_pb(p_pb text) returns text
language sql security definer as $$ select manager_photo_url from public.pbs where id = p_pb $$;

insert into auth.users (id, email, raw_user_meta_data) values
  ('88888888-0000-0000-0000-00000000000a', 'hana.pb@contoh.id', '{"name":"Hana Kirana"}'),
  ('88888888-0000-0000-0000-00000000000b', 'polos.pb@contoh.id', '{"name":"Citra Polos"}'),
  ('88888888-0000-0000-0000-00000000000c', 'lain.pb@contoh.id', '{"name":"Dodi Lain"}');
update public.profiles set avatar_url = 'https://contoh.id/hana-1.jpg'
  where id = '88888888-0000-0000-0000-00000000000a';
update public.profiles set avatar_url = 'https://contoh.id/dodi.jpg'
  where id = '88888888-0000-0000-0000-00000000000c';

-- ---------------- Mendaftarkan PB ----------------
set role authenticated;
set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000a';
insert into public.pbs (id, name, venue, district, area, quota, min_level, max_level, member_types, fee_per_session, manager_name, manager_whatsapp)
  values ('pb-hana', 'PB Hana', 'GOR Uji', 'Gubeng', 'Surabaya Timur', 20, 'f', 'c', '{tetap}', 150000, 'Hana', '628122223333');
select public._okp('PB baru: foto diisi dari profil pendaftar', public._foto_pb('pb-hana') = 'https://contoh.id/hana-1.jpg');
insert into public.pbs (id, owner_id, name, venue, district, area, quota, min_level, max_level, member_types, fee_per_session, manager_name, manager_whatsapp, manager_photo_url)
  values ('pb-hana-2', '88888888-0000-0000-0000-00000000000c', 'PB Hana Dua', 'GOR Uji', 'Gubeng', 'Surabaya Timur', 20, 'f', 'c', '{tetap}', 150000, 'Hana', '628122223333', 'https://contoh.id/palsu.jpg');
select public._okp('PB baru: foto kiriman app dan pemilik palsu diabaikan', public._foto_pb('pb-hana-2') = 'https://contoh.id/hana-1.jpg');

set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000b';
insert into public.pbs (id, name, venue, district, area, quota, min_level, max_level, member_types, fee_per_session, manager_name, manager_whatsapp, manager_photo_url)
  values ('pb-polos', 'PB Polos', 'GOR Uji', 'Gubeng', 'Surabaya Timur', 20, 'f', 'c', '{tetap}', 150000, 'Citra', '628122224444', 'https://contoh.id/palsu.jpg');
select public._okp('profil tanpa foto: kosong', public._foto_pb('pb-polos') is null);

-- ---------------- Mengubah PB ----------------
set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000a';
update public.pbs set manager_photo_url = 'https://contoh.id/palsu.jpg', about = 'Santai.' where id = 'pb-hana';
select public._okp('foto kiriman app saat mengubah PB diabaikan', public._foto_pb('pb-hana') = 'https://contoh.id/hana-1.jpg');
select public._okp('perubahan lain tetap tersimpan', (select about from public.pbs where id = 'pb-hana') = 'Santai.');
update public.pbs set owner_id = '88888888-0000-0000-0000-00000000000c' where id = 'pb-hana';
select public._okp('foto akun lain tidak bisa diambil dengan mengganti owner_id', public._foto_pb('pb-hana') = 'https://contoh.id/hana-1.jpg');

-- ---------------- Profil berubah ----------------
update public.profiles set avatar_url = 'https://contoh.id/hana-2.jpg' where id = '88888888-0000-0000-0000-00000000000a';
select public._okp('foto profil diganti: semua PB miliknya ikut',
  public._foto_pb('pb-hana') = 'https://contoh.id/hana-2.jpg' and public._foto_pb('pb-hana-2') = 'https://contoh.id/hana-2.jpg');
select public._okp('PB orang lain tidak berubah', public._foto_pb('pb-polos') is null);
reset role;
set role anon;
select public._okp('pengunjung tanpa akun bisa membaca foto pengurus',
  (select manager_photo_url from public.pbs where id = 'pb-hana') = 'https://contoh.id/hana-2.jpg');
reset role;
set role authenticated;
update public.profiles set avatar_url = null where id = '88888888-0000-0000-0000-00000000000a';
select public._okp('foto profil dihapus: foto pengurus ikut kosong', public._foto_pb('pb-hana') is null);
update public.profiles set avatar_url = 'https://contoh.id/hana-3.jpg' where id = '88888888-0000-0000-0000-00000000000a';
reset role;

-- ---------------- Data lama ----------------
-- Migrasi dijalankan sekali lagi terhadap data yang belum tersalin.
alter table public.pbs disable trigger pbs_manager_photo;
update public.pbs set manager_photo_url = null where id = 'pb-hana';
update public.pbs set manager_photo_url = 'https://contoh.id/basi.jpg' where id = 'pb-polos';
alter table public.pbs enable trigger pbs_manager_photo;
\ir ../migrations/20261223100000_foto_pengurus.sql
select public._okp('data lama: foto pemilik tersalin', public._foto_pb('pb-hana') = 'https://contoh.id/hana-3.jpg');
select public._okp('data lama: foto yang bukan dari profil dibersihkan', public._foto_pb('pb-polos') is null);
select public._okp('PB contoh tanpa pemilik: kosong',
  not exists (select 1 from public.pbs where owner_id is null and manager_photo_url is not null));

-- ---------------- Pemilik kosong ----------------
delete from auth.users where id = '88888888-0000-0000-0000-00000000000a';
select public._okp('akun pemilik dihapus: PB tetap, fotonya tidak tertinggal',
  exists (select 1 from public.pbs where id = 'pb-hana' and owner_id is null and manager_photo_url is null));

select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil_pengurus order by no;
select count(*) filter (where ok) as lolos, count(*) filter (where not ok) as gagal from public._hasil_pengurus;
