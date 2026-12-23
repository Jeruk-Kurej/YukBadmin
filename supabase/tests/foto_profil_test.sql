-- Uji foto member yang ikut foto profil akunnya. Jalankan setelah tiruan,
-- semua migrasi, dan seed.sql. Jangan dijalankan di project Supabase
-- sungguhan: tes ini menambah pengguna palsu ke auth.users.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_foto (no serial, label text, ok boolean);
grant insert, select on public._hasil_foto to authenticated, anon;
grant usage on sequence public._hasil_foto_no_seq to authenticated, anon;
create function public._okf(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_foto (label, ok) values (label, coalesce(ok, false)) $$;
-- Dibaca sebagai pemilik tabel, supaya hasilnya tidak tersaring RLS.
create function public._foto(p_member text) returns text
language sql security definer as $$ select photo_url from public.members where id = p_member $$;

insert into auth.users (id, email, raw_user_meta_data) values
  ('77777777-0000-0000-0000-00000000000a', 'pengurus.foto@contoh.id', '{"name":"Andi Pengurus"}'),
  ('77777777-0000-0000-0000-00000000000b', 'brian.foto@contoh.id', '{"name":"Brian Foto"}'),
  ('77777777-0000-0000-0000-00000000000c', 'polos.foto@contoh.id', '{"name":"Citra Polos"}'),
  ('77777777-0000-0000-0000-00000000000d', 'luar.foto@contoh.id', '{"name":"Dodi Luar"}');
update public.profiles set avatar_url = 'https://contoh.id/brian-1.jpg', profile_public = false
  where id = '77777777-0000-0000-0000-00000000000b';
update public.profiles set avatar_url = 'https://contoh.id/dodi.jpg'
  where id = '77777777-0000-0000-0000-00000000000d';

set role authenticated;
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000a';
insert into public.pbs (id, name, venue, district, area, quota, min_level, max_level, member_types, fee_per_session, manager_name, manager_whatsapp)
  values ('pb-foto', 'PB Foto', 'GOR Uji', 'Gubeng', 'Surabaya Timur', 20, 'f', 'c', '{tetap}', 150000, 'Andi', '628122223333');
insert into public.members (id, pb_id, name, type, photo_url) values
  ('mf-brian', 'pb-foto', 'Brian', 'tetap', null),
  ('mf-polos', 'pb-foto', 'Citra', 'tetap', 'https://contoh.id/citra-manual.jpg'),
  ('mf-tanpa', 'pb-foto', 'Tanpa Akun', 'tetap', 'https://contoh.id/tanpa-manual.jpg');
reset role;

-- ---------------- Menautkan ke akun ----------------
set role authenticated;
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000b';
insert into public.join_requests (id, pb_id, name, whatsapp) values ('jf-1', 'pb-foto', 'Brian Foto', '628133334444');
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000c';
insert into public.join_requests (id, pb_id, name, whatsapp) values ('jf-2', 'pb-foto', 'Citra Polos', '628155556666');
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000a';
do $$ begin
  perform public.accept_join_request('jf-1', 'mf-brian');
  perform public.accept_join_request('jf-2', 'mf-polos');
end $$;
select public._okf('ditautkan: foto diisi dari profil', public._foto('mf-brian') = 'https://contoh.id/brian-1.jpg');
select public._okf('ditautkan ke profil tanpa foto: foto manual tetap',
  public._foto('mf-polos') = 'https://contoh.id/citra-manual.jpg');

-- ---------------- Kiriman app pengurus ----------------
update public.members set photo_url = null, level = 'd' where id = 'mf-brian';
select public._okf('app lama mengirim foto kosong: foto profil menang',
  public._foto('mf-brian') = 'https://contoh.id/brian-1.jpg');
select public._okf('perubahan lain tetap tersimpan', (select level from public.members where id = 'mf-brian') = 'd');
update public.members set photo_url = 'https://contoh.id/tanpa-baru.jpg' where id = 'mf-tanpa';
select public._okf('tanpa akun: foto tetap bisa diganti pengurus',
  public._foto('mf-tanpa') = 'https://contoh.id/tanpa-baru.jpg');
update public.members set user_id = '77777777-0000-0000-0000-00000000000d' where id = 'mf-tanpa';
select public._okf('foto akun orang lain tidak bisa diambil dengan mengganti user_id',
  public._foto('mf-tanpa') = 'https://contoh.id/tanpa-baru.jpg'
  and (select user_id is null from public.members where id = 'mf-tanpa'));

-- ---------------- Profil berubah ----------------
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000b';
update public.profiles set avatar_url = 'https://contoh.id/brian-2.jpg' where id = '77777777-0000-0000-0000-00000000000b';
select public._okf('foto profil diganti: foto member ikut', public._foto('mf-brian') = 'https://contoh.id/brian-2.jpg');

-- ---------------- Siapa yang bisa melihat ----------------
select public._okf('member melihat catatannya sendiri saja',
  (select array_agg(id) from public.members where pb_id = 'pb-foto') = array['mf-brian']);
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000c';
select public._okf('sesama member tidak bisa membaca foto profil yang ditutup',
  not exists (select 1 from public.members where photo_url like '%brian%')
  and not exists (select 1 from public.pb_public_members('pb-foto') where avatar_url like '%brian%'));
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000d';
select public._okf('orang luar tidak bisa membaca catatan member',
  not exists (select 1 from public.members where pb_id = 'pb-foto'));
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000a';
select public._okf('pengurus melihat foto member berakun',
  (select photo_url from public.members where id = 'mf-brian') = 'https://contoh.id/brian-2.jpg');

set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000b';
update public.profiles set avatar_url = null where id = '77777777-0000-0000-0000-00000000000b';
select public._okf('foto profil dihapus: foto member ikut kosong', public._foto('mf-brian') is null);
update public.profiles set avatar_url = 'https://contoh.id/brian-3.jpg' where id = '77777777-0000-0000-0000-00000000000b';
reset role;

-- ---------------- Pengurus baru dan tautan yang lepas ----------------
-- PB Plus, karena PB Gratis hanya boleh punya satu pengurus.
update public.pbs set plan_until = now() + interval '30 days' where id = 'pb-foto';
insert into public.pb_managers (pb_id, user_id, role, status, name, whatsapp)
  values ('pb-foto', '77777777-0000-0000-0000-00000000000d', 'pengurus', 'aktif', 'Dodi Luar', '628177778888');
select public._okf('pengurus yang otomatis jadi member langsung berfoto',
  (select photo_url from public.members where pb_id = 'pb-foto' and user_id = '77777777-0000-0000-0000-00000000000d')
  = 'https://contoh.id/dodi.jpg');

insert into public.session_events (id, pb_id, title, start_at, duration_minutes, venue)
  values ('ef-1', 'pb-foto', 'Latihan rutin', '2026-12-19 12:00+00', 120, 'GOR Uji');
insert into public.dues (event_id, member_id, amount, paid) values ('ef-1', 'mf-polos', 150000, true);
delete from public.members where id = 'mf-polos';
select public._okf('member diarsipkan: foto manual tetap', public._foto('mf-polos') = 'https://contoh.id/citra-manual.jpg'
  and (select archived_at is not null from public.members where id = 'mf-polos'));

delete from auth.users where id = '77777777-0000-0000-0000-00000000000b';
select public._okf('akun dihapus: catatan member tetap, foto akunnya tidak tertinggal',
  exists (select 1 from public.members where id = 'mf-brian' and user_id is null and photo_url is null));

insert into auth.users (id, email) values ('77777777-0000-0000-0000-00000000000e', 'eka.foto@contoh.id');
update public.profiles set avatar_url = 'https://contoh.id/eka.jpg' where id = '77777777-0000-0000-0000-00000000000e';
insert into public.members (id, pb_id, user_id, name, type)
  values ('mf-eka', 'pb-foto', '77777777-0000-0000-0000-00000000000e', 'Eka', 'tetap');
insert into public.dues (event_id, member_id, amount, paid) values ('ef-1', 'mf-eka', 150000, true);
delete from public.members where id = 'mf-eka';
select public._okf('member berakun diarsipkan: foto akunnya tidak tertinggal',
  exists (select 1 from public.members where id = 'mf-eka' and archived_at is not null and photo_url is null));

-- ---------------- Data lama ----------------
-- Migrasi dijalankan sekali lagi terhadap data yang belum tersalin.
alter table public.members disable trigger members_photo_from_profile;
update public.members set photo_url = null where user_id = '77777777-0000-0000-0000-00000000000d';
insert into public.members (id, pb_id, user_id, name, type, photo_url)
  values ('mf-lama', 'pb-foto', '77777777-0000-0000-0000-00000000000c', 'Citra', 'tetap', 'https://contoh.id/lama-manual.jpg');
alter table public.members enable trigger members_photo_from_profile;
\ir ../migrations/20261223090000_foto_ikut_profil.sql
select public._okf('data lama: foto profil tersalin',
  (select photo_url from public.members where pb_id = 'pb-foto' and user_id = '77777777-0000-0000-0000-00000000000d')
  = 'https://contoh.id/dodi.jpg');
select public._okf('data lama: foto manual tidak dihapus',
  public._foto('mf-lama') = 'https://contoh.id/lama-manual.jpg'
  and public._foto('mf-tanpa') = 'https://contoh.id/tanpa-baru.jpg');

select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil_foto order by no;
select count(*) filter (where ok) as lolos, count(*) filter (where not ok) as gagal from public._hasil_foto;
