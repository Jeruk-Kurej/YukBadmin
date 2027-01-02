-- Uji daftar yang ikut satu sesi.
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
  ('77777777-0000-0000-0000-000000000001', 'andi@contoh.id', '{"name":"Andi"}'),
  ('77777777-0000-0000-0000-000000000002', 'citra@contoh.id', '{"name":"Citra"}'),
  ('77777777-0000-0000-0000-000000000003', 'eko@contoh.id', '{"name":"Eko"}'),
  ('77777777-0000-0000-0000-000000000004', 'fajar@contoh.id', '{"name":"Fajar"}'),
  ('77777777-0000-0000-0000-000000000005', 'luar@contoh.id', '{"name":"Luar"}'),
  ('77777777-0000-0000-0000-000000000006', 'urus@contoh.id', '{"name":"Urus"}'),
  ('77777777-0000-0000-0000-000000000007', 'keluar@contoh.id', '{"name":"Keluar"}');
update public.profiles set profile_public = true, level = 'c'
 where id in ('77777777-0000-0000-0000-000000000001', '77777777-0000-0000-0000-000000000002',
              '77777777-0000-0000-0000-000000000004', '77777777-0000-0000-0000-000000000007');
update public.profiles set profile_public = false
 where id = '77777777-0000-0000-0000-000000000003';
update public.profiles set avatar_url = 'https://contoh.id/citra.jpg'
 where id = '77777777-0000-0000-0000-000000000002';

insert into public.pbs (id, owner_id, name, venue, district, area, quota, min_level, max_level,
  member_types, fee_per_session, manager_name, manager_whatsapp)
values ('pb-ikut', null, 'PB Ikut', 'GOR Uji', 'Gubeng', 'Surabaya Timur', 30, 'd', 'b',
  array['tetap'], 30000, 'Urus', '6281234567890');
insert into public.pb_managers (pb_id, user_id, name, role, status)
values ('pb-ikut', '77777777-0000-0000-0000-000000000006', 'Urus', 'pengurus', 'aktif');
insert into public.members (id, pb_id, user_id, name, type, whatsapp, archived_at) values
  ('m-andi', 'pb-ikut', '77777777-0000-0000-0000-000000000001', 'Andi', 'tetap', '6281111111111', null),
  ('m-citra', 'pb-ikut', '77777777-0000-0000-0000-000000000002', 'Citra', 'tetap', '6281111111112', null),
  ('m-eko', 'pb-ikut', '77777777-0000-0000-0000-000000000003', 'Eko', 'tetap', '6281111111113', null),
  ('m-fajar', 'pb-ikut', '77777777-0000-0000-0000-000000000004', 'Fajar', 'tetap', '6281111111114', null),
  ('m-keluar', 'pb-ikut', '77777777-0000-0000-0000-000000000007', 'Keluar', 'tetap', '6281111111115', now()),
  ('m-tanpa', 'pb-ikut', null, 'Tanpa Akun', 'insidental', null, null);
insert into public.session_events (id, pb_id, title, start_at, duration_minutes, venue)
values ('s-ikut', 'pb-ikut', 'Latihan rutin', now() + interval '1 day', 180, 'GOR Uji');
insert into public.rsvps (event_id, member_id, status) values
  ('s-ikut', 'm-andi', 'ikut'), ('s-ikut', 'm-citra', 'ikut'), ('s-ikut', 'm-eko', 'ikut'),
  ('s-ikut', 'm-fajar', 'tidak'), ('s-ikut', 'm-keluar', 'ikut'), ('s-ikut', 'm-tanpa', 'ikut');

set role authenticated;
set request.jwt.claim.sub = '77777777-0000-0000-0000-000000000001';
select public._ok('member melihat yang ikut, tanpa dirinya, yang tertutup, yang menolak, dan yang sudah keluar',
  (select array_agg(name) from public.event_public_goers('s-ikut')) = array['Citra']);
select public._ok('foto dan levelnya ikut',
  (select avatar_url = 'https://contoh.id/citra.jpg' and level = 'c' from public.event_public_goers('s-ikut')));
select public._ok('sesi yang tidak ada: kosong',
  (select count(*) from public.event_public_goers('tidak-ada')) = 0);

set request.jwt.claim.sub = '77777777-0000-0000-0000-000000000006';
select public._ok('pengurus melihat semuanya yang terbuka',
  (select array_agg(name) from public.event_public_goers('s-ikut')) = array['Andi', 'Citra']);

set request.jwt.claim.sub = '77777777-0000-0000-0000-000000000005';
select public._ok('orang luar tidak melihat siapa pun',
  (select count(*) from public.event_public_goers('s-ikut')) = 0);
set request.jwt.claim.sub = '77777777-0000-0000-0000-000000000007';
select public._ok('yang sudah keluar dari PB tidak melihat siapa pun',
  (select count(*) from public.event_public_goers('s-ikut')) = 0);
reset role;

set role anon;
set request.jwt.claim.sub = '';
select public._ok('tamu ditolak',
  public._galat($q$select * from public.event_public_goers('s-ikut')$q$) is not null);
reset role;

select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil order by no;
select format('%s lolos, %s gagal', count(*) filter (where ok), count(*) filter (where not ok)) from public._hasil;
