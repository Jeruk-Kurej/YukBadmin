-- Uji permintaan gabung PB. Jalankan setelah tiruan, semua migrasi, dan seed.sql.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_gabung (no serial, label text, ok boolean);
grant insert, select on public._hasil_gabung to authenticated;
grant usage on sequence public._hasil_gabung_no_seq to authenticated;
create function public._ok(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_gabung (label, ok) values (label, ok) $$;
grant execute on function public._ok(text, boolean) to authenticated;
create function public._gagal(q text) returns boolean language plpgsql as $$
declare n bigint;
begin
  execute q;
  get diagnostics n = row_count;
  return n = 0;
exception when others then
  return true;
end $$;
grant execute on function public._gagal(text) to authenticated;

-- P pengurus, Q pemain lama (sudah dicatat manual), R pemain baru, S orang asing.
insert into auth.users (id, email, raw_user_meta_data) values
  ('11111111-0000-0000-0000-000000000001', 'p@contoh.id', '{"name":"Pak Bambang"}'),
  ('11111111-0000-0000-0000-000000000002', 'q@contoh.id', '{"name":"Andi"}'),
  ('11111111-0000-0000-0000-000000000003', 'r@contoh.id', '{"name":"Rina"}'),
  ('11111111-0000-0000-0000-000000000004', 's@contoh.id', '{"name":"Sari"}');

insert into public.pbs (id, owner_id, name, venue, district, area, quota, min_level, max_level,
  member_types, fee_per_session, manager_name, manager_whatsapp)
values ('pb-uji', '11111111-0000-0000-0000-000000000001', 'PB Uji Gabung', 'GOR Uji', 'Gubeng',
  'Surabaya Timur', 30, 'd', 'b', array['tetap', 'insidental'], 150000, 'Pak Bambang', '6281234567890');
insert into public.members (id, pb_id, name, type, whatsapp)
values ('m-andi-lama', 'pb-uji', 'Andi P.', 'tetap', '6281111111111');

set role authenticated;

-- Q (Andi) minta gabung.
set request.jwt.claim.sub = '11111111-0000-0000-0000-000000000002';
insert into public.join_requests (id, pb_id, name, whatsapp, level)
values ('jr-andi', 'pb-uji', 'Andi Pratama', '6281111111111', 'd');
select public._ok('pemain bisa minta gabung', (select count(*) from public.join_requests where id = 'jr-andi') = 1);
select public._ok('permintaan menunggu kedua ditolak', public._gagal(
  $q$insert into public.join_requests (pb_id, name, whatsapp) values ('pb-uji', 'Andi', '6281111111111')$q$));
select public._ok('tidak bisa minta atas nama orang lain', public._gagal(
  $q$insert into public.join_requests (pb_id, user_id, name, whatsapp) values ('pb-uji', '11111111-0000-0000-0000-000000000003', 'Rina', '6282222222222')$q$));
select public._ok('tidak bisa langsung berstatus diterima', public._gagal(
  $q$insert into public.join_requests (pb_id, name, whatsapp, status) values ('pb-uji', 'Andi', '6281111111111', 'diterima')$q$));
select public._ok('pemain tidak bisa menerima sendiri', public._gagal(
  $q$select public.accept_join_request('jr-andi', 'm-andi-lama')$q$));

-- R (Rina) minta gabung lalu batal, lalu minta lagi.
set request.jwt.claim.sub = '11111111-0000-0000-0000-000000000003';
insert into public.join_requests (id, pb_id, name, whatsapp) values ('jr-rina-1', 'pb-uji', 'Rina', '6282222222222');
select public.cancel_join_request('jr-rina-1');
insert into public.join_requests (id, pb_id, name, whatsapp) values ('jr-rina-2', 'pb-uji', 'Rina', '6282222222222');
select public._ok('pemain bisa batal lalu minta lagi',
  (select count(*) from public.join_requests where pb_id = 'pb-uji' and user_id = auth.uid()) = 2);
select public._ok('pemain tidak melihat permintaan orang lain',
  (select count(*) from public.join_requests where id = 'jr-andi') = 0);

-- S orang asing tidak melihat apa pun dan tidak bisa menolak.
set request.jwt.claim.sub = '11111111-0000-0000-0000-000000000004';
select public._ok('orang asing tidak melihat permintaan', (select count(*) from public.join_requests) = 0);
select public._ok('orang asing tidak bisa menolak', public._gagal($q$select public.decline_join_request('jr-rina-2')$q$));

-- P pengurus.
set request.jwt.claim.sub = '11111111-0000-0000-0000-000000000001';
select public._ok('pengurus melihat permintaan PB-nya',
  (select count(*) from public.join_requests where pb_id = 'pb-uji' and status = 'menunggu') = 2);
select public._ok('pengurus tidak bisa menautkan member lewat update', public._gagal(
  $q$update public.members set user_id = '11111111-0000-0000-0000-000000000004' where id = 'm-andi-lama' and user_id is not null$q$)
  and (select user_id from public.members where id = 'm-andi-lama') is null);
update public.members set user_id = '11111111-0000-0000-0000-000000000004' where id = 'm-andi-lama';
select public._ok('update user_id oleh pengurus diabaikan',
  (select user_id from public.members where id = 'm-andi-lama') is null);
select public._ok('pengurus tidak bisa menambah member yang langsung tertaut', public._gagal(
  $q$insert into public.members (pb_id, name, type, user_id) values ('pb-uji', 'Sisipan', 'insidental', '11111111-0000-0000-0000-000000000004')$q$));

select public._ok('terima ke member lama mengembalikan id lama',
  public.accept_join_request('jr-andi', 'm-andi-lama') = 'm-andi-lama');
select public._ok('member lama kini tertaut ke Andi',
  (select user_id from public.members where id = 'm-andi-lama') = '11111111-0000-0000-0000-000000000002');
select public._ok('tidak bisa menerima dua kali', public._gagal($q$select public.accept_join_request('jr-andi')$q$));
select public.accept_join_request('jr-rina-2', null, 'tetap') as rina_member \gset
select public._ok('terima sebagai member baru membuat catatan',
  (select type from public.members where id = :'rina_member') = 'tetap');
select public._ok('jumlah member PB 3 (pemilik, Andi lama, dan Rina)',
  (select count(*) from public.members where pb_id = 'pb-uji') = 3);

-- Q kini member: tidak bisa minta gabung lagi, dan melihat statusnya diterima.
set request.jwt.claim.sub = '11111111-0000-0000-0000-000000000002';
select public._ok('member tertaut tidak bisa minta lagi', public._gagal(
  $q$insert into public.join_requests (pb_id, name, whatsapp) values ('pb-uji', 'Andi', '6281111111111')$q$));
select public._ok('pemain melihat permintaannya diterima',
  (select status from public.join_requests where id = 'jr-andi') = 'diterima');
select public._ok('my_member_id Andi = catatan lama', public.my_member_id('pb-uji') = 'm-andi-lama');

-- PB contoh tanpa pengurus tidak bisa diminta.
select public._ok('PB tanpa pengurus aktif tidak bisa diminta', public._gagal(
  $q$insert into public.join_requests (pb_id, name, whatsapp) select id, 'Andi', '6281111111111' from public.pbs where owner_id is null limit 1$q$));

reset role;
select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil_gabung order by no;
select count(*) filter (where ok) as lolos, count(*) filter (where not ok) as gagal from public._hasil_gabung;
