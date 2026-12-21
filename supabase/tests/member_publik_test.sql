\set QUIET on
\pset tuples_only on
\pset format unaligned
insert into auth.users (id, email, raw_user_meta_data) values
  ('22222222-0000-0000-0000-000000000001', 'publik@contoh.id', '{"name":"Dina Publik"}'),
  ('22222222-0000-0000-0000-000000000002', 'tertutup@contoh.id', '{"name":"Eko Tertutup"}');
update public.profiles set profile_public = true, level = 'd', area = 'Surabaya Timur', weekdays = '{3,6}',
  avatar_url = 'https://contoh.id/dina.jpg'
  where id = '22222222-0000-0000-0000-000000000001';
insert into public.pbs (id, owner_id, name, venue, district, area, quota, min_level, max_level,
  member_types, fee_per_session, manager_name, manager_whatsapp)
values ('pb-publik', null, 'PB Publik', 'GOR Uji', 'Gubeng', 'Surabaya Timur', 30, 'd', 'b',
  array['tetap'], 150000, 'Pak Bambang', '6281234567890');
insert into public.members (pb_id, user_id, name, type, whatsapp) values
  ('pb-publik', '22222222-0000-0000-0000-000000000001', 'Dina', 'tetap', '6281111111111'),
  ('pb-publik', '22222222-0000-0000-0000-000000000002', 'Eko', 'tetap', '6282222222222'),
  ('pb-publik', null, 'Tanpa Akun', 'insidental', null);
set role anon;
select case when (select count(*) from public.pb_public_members('pb-publik')) = 1
  and (select name from public.pb_public_members('pb-publik')) = 'Dina Publik'
  then 'LOLOS hanya profil publik yang tampil' else 'GAGAL hanya profil publik yang tampil' end;
select case when not exists (select 1 from public.pb_public_members('pb-publik') where name like 'Eko%')
  then 'LOLOS profil tertutup tidak tampil' else 'GAGAL profil tertutup tidak tampil' end;
reset role;
select case when (select avatar_url from public.pb_public_members('pb-publik')) = 'https://contoh.id/dina.jpg'
  then 'LOLOS foto profil ikut tampil' else 'GAGAL foto profil ikut tampil' end;
