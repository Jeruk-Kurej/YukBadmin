-- Uji pengambilan data yang ringan: izin baca per akun, bukan per baris, dan
-- jumlah yang ikut, urutan tunggu, serta penanda versi yang ikut di sesinya.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil (no serial, label text, ok boolean, detail text);
grant insert, select on public._hasil to anon, authenticated;
grant usage on sequence public._hasil_no_seq to anon, authenticated;
create function public._cek(label text, actual text, expected text) returns void
language sql as $$ insert into public._hasil (label, ok, detail)
  values (label, actual is not distinct from expected, format('dapat %s, harap %s', actual, expected)) $$;
create function public._cekb(label text, actual boolean) returns void
language sql as $$ insert into public._hasil (label, ok, detail) values (label, actual, '') $$;
create function public._ditolak(q text) returns boolean language plpgsql as $$
declare n bigint;
begin
  execute q;
  get diagnostics n = row_count;
  return n = 0;
exception when insufficient_privilege or check_violation or raise_exception then
  return true;
end $$;
grant execute on function public._cek(text, text, text), public._cekb(text, boolean), public._ditolak(text)
  to anon, authenticated;

-- A pemilik PB Uji, B dan C member, D pemilik PB lain, E pengurus undangan.
insert into auth.users (id, email, raw_user_meta_data) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'a@contoh.id', '{"name":"Andi"}'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'b@contoh.id', '{"name":"Budi"}'),
  ('cccccccc-0000-0000-0000-000000000003', 'c@contoh.id', '{"name":"Citra"}'),
  ('dddddddd-0000-0000-0000-000000000004', 'd@contoh.id', '{"name":"Dewi"}'),
  ('eeeeeeee-0000-0000-0000-000000000005', 'e@contoh.id', '{"name":"Eko"}');

create function public._pb(p_id text, p_name text) returns void language sql as $$
  insert into public.pbs (id, name, venue, district, area, quota, min_level, max_level, member_types, fee_per_session, manager_name, manager_whatsapp)
  values (p_id, p_name, 'GOR Uji', 'Gubeng', 'Surabaya Timur', 20, 'f', 'c', '{tetap}', 50000, 'Andi', '628122223333') $$;
grant execute on function public._pb(text, text) to authenticated;

select set_config('request.jwt.claim.sub', 'dddddddd-0000-0000-0000-000000000004', false);
set role authenticated;
select public._pb('pb-lain', 'PB Lain');
insert into public.members (id, pb_id, name, type) values ('m-lain', 'pb-lain', 'Lain', 'tetap');
insert into public.session_events (id, pb_id, title, start_at, duration_minutes, venue)
  values ('e-lain', 'pb-lain', 'Latihan', now() + interval '3 days', 120, 'GOR Uji');
insert into public.dues (event_id, member_id, amount) values ('e-lain', 'm-lain', 30000);
reset role;

select set_config('request.jwt.claim.sub', 'aaaaaaaa-0000-0000-0000-000000000001', false);
set role authenticated;
select public._pb('pb-uji', 'PB Uji');
insert into public.members (id, pb_id, name, type) values
  ('m-budi', 'pb-uji', 'Budi', 'tetap'), ('m-citra', 'pb-uji', 'Citra', 'tetap'), ('m-fani', 'pb-uji', 'Fani', 'tetap');
insert into public.session_events (id, pb_id, title, start_at, duration_minutes, venue, quota) values
  ('e-1', 'pb-uji', 'Latihan', now() + interval '3 days', 120, 'GOR Uji', 2),
  ('e-2', 'pb-uji', 'Latihan', now() + interval '10 days', 120, 'GOR Uji', null);
reset role;
select set_config('request.jwt.claim.sub', '', false);
update public.members set user_id = 'bbbbbbbb-0000-0000-0000-000000000002' where id = 'm-budi';
update public.members set user_id = 'cccccccc-0000-0000-0000-000000000003' where id = 'm-citra';
-- Lebih dari satu pengurus butuh PB Plus.
update public.pbs set plan_until = now() + interval '30 days' where id = 'pb-uji';
insert into public.pb_managers (pb_id, user_id, role, status, name)
  values ('pb-uji', 'eeeeeeee-0000-0000-0000-000000000005', 'pengurus', 'diundang', 'Eko');

create table public._versi (tahap text, id text, versi text);
grant select, insert on public._versi to authenticated;
create function public._catat(p_tahap text) returns void language sql as $$
  insert into public._versi select p_tahap, e.id, e.revision from public.session_events e where e.pb_id = 'pb-uji' $$;
create function public._berubah(p_dari text, p_ke text) returns text language sql stable as $$
  select coalesce(string_agg(a.id, ',' order by a.id), '-')
    from public._versi a join public._versi b using (id)
   where a.tahap = p_dari and b.tahap = p_ke and a.versi is distinct from b.versi $$;
grant execute on function public._catat(text), public._berubah(text, text) to authenticated;

-- ===== Dua orang mengisi kuota, Budi masuk daftar tunggu =====
select public._catat('awal');
select set_config('request.jwt.claim.sub', 'aaaaaaaa-0000-0000-0000-000000000001', false);
set role authenticated;
insert into public.rsvps (event_id, member_id, status) values ('e-1', 'm-fani', 'ikut');
select public._catat('fani ikut');
select public._cek('jawaban orang lain mengubah versi sesinya saja', public._berubah('awal', 'fani ikut'), 'e-1');
reset role;

select set_config('request.jwt.claim.sub', 'cccccccc-0000-0000-0000-000000000003', false);
set role authenticated;
select public.member_set_rsvp('e-1', 'ikut');
reset role;

select set_config('request.jwt.claim.sub', 'bbbbbbbb-0000-0000-0000-000000000002', false);
set role authenticated;
select public.member_set_rsvp('e-1', 'ikut');
select public._cek('member membaca jumlah yang ikut tanpa nama',
  (select e.going_count::text from public.session_events e where e.id = 'e-1'), '2');
select public._cek('sesi tanpa jawaban berjumlah nol',
  (select e.going_count::text from public.session_events e where e.id = 'e-2'), '0');
select public._cek('jumlahnya sama dengan fungsi lama',
  (select e.going_count::text from public.session_events e where e.id = 'e-1'), public.event_going_count('e-1')::text);
select public._cek('member membaca urutannya di daftar tunggu',
  (select e.my_wait_position::text from public.session_events e where e.id = 'e-1'), '1');
select public._cek('tidak menunggu: tanpa urutan',
  (select e.my_wait_position::text from public.session_events e where e.id = 'e-2'), null);
select public._cek('member hanya membaca jawabannya sendiri',
  (select string_agg(member_id, ',') from public.rsvps), 'm-budi');
select public._cek('member hanya membaca sesi PB-nya',
  (select string_agg(id, ',' order by id) from public.session_events), 'e-1,e-2');
reset role;

-- ===== Versi berganti untuk tiap jenis perubahan =====
select set_config('request.jwt.claim.sub', 'aaaaaaaa-0000-0000-0000-000000000001', false);
set role authenticated;
select public._catat('sebelum');
select public._catat('lagi');
select public._cek('tanpa perubahan versinya tetap', public._berubah('sebelum', 'lagi'), '-');
insert into public.dues (event_id, member_id, amount) values ('e-2', 'm-budi', 50000), ('e-2', 'm-citra', 50000);
select public._catat('tagihan');
select public._cek('tagihan baru', public._berubah('lagi', 'tagihan'), 'e-2');
update public.dues set paid = true, paid_at = now() where event_id = 'e-2' and member_id = 'm-budi';
select public._catat('lunas');
select public._cek('tanda lunas', public._berubah('tagihan', 'lunas'), 'e-2');
insert into public.attendance (event_id, member_id) values ('e-2', 'm-budi');
select public._catat('hadir');
select public._cek('kehadiran', public._berubah('lunas', 'hadir'), 'e-2');
delete from public.dues where event_id = 'e-2' and member_id = 'm-citra';
select public._catat('hapus');
select public._cek('tagihan dihapus', public._berubah('hadir', 'hapus'), 'e-2');
update public.session_events set venue = 'GOR Baru' where id = 'e-1';
select public._catat('jadwal');
select public._cek('jadwal diubah', public._berubah('hapus', 'jadwal'), 'e-1');

-- ===== Yang boleh dibaca dan ditulis tetap sama =====
-- Tagihan Citra di e-1 dibuat server saat Citra menjawab ikut.
select public._cek('pengurus membaca semua tagihan PB-nya, bukan PB lain',
  (select string_agg(event_id || '/' || member_id, ',' order by event_id, member_id) from public.dues), 'e-1/m-citra,e-2/m-budi');
select public._cek('pengurus membaca semua kehadiran', (select count(*)::text from public.attendance), '1');
select public._cek('pengurus membaca semua jawaban', (select count(*)::text from public.rsvps), '3');
select public._cekb('pengurus tidak bisa menagih di PB lain',
  public._ditolak($q$insert into public.dues (event_id, member_id, amount) values ('e-lain', 'm-lain', 1)$q$));
select public._cekb('pengurus tidak bisa menagih member PB lain di sesinya',
  public._ditolak($q$insert into public.dues (event_id, member_id, amount) values ('e-1', 'm-lain', 1)$q$));
select public._cekb('pengurus tidak bisa mengubah tagihan PB lain',
  public._ditolak($q$update public.dues set paid = true where event_id = 'e-lain'$q$));
select public._cekb('pengurus tidak bisa menghapus tagihan PB lain',
  public._ditolak($q$delete from public.dues where event_id = 'e-lain'$q$));
reset role;

select set_config('request.jwt.claim.sub', 'bbbbbbbb-0000-0000-0000-000000000002', false);
set role authenticated;
select public._cek('member hanya membaca tagihannya sendiri',
  (select string_agg(event_id || '/' || member_id, ',') from public.dues), 'e-2/m-budi');
select public._cekb('member tidak bisa menandai lunas', public._ditolak($q$update public.dues set paid = false$q$));
select public._cekb('member tidak bisa menghapus tagihannya', public._ditolak($q$delete from public.dues$q$));
select public._cekb('member tidak bisa mencatat kehadirannya',
  public._ditolak($q$insert into public.attendance (event_id, member_id) values ('e-1', 'm-budi')$q$));
select public._cekb('member tidak bisa menulis jawaban langsung',
  public._ditolak($q$insert into public.rsvps (event_id, member_id, status) values ('e-2', 'm-budi', 'ikut')$q$));
reset role;

select set_config('request.jwt.claim.sub', 'eeeeeeee-0000-0000-0000-000000000005', false);
set role authenticated;
select public._cek('undangan yang belum dijawab belum membaca tagihan', (select count(*)::text from public.dues), '0');
select public.answer_manager_invite('pb-uji', true);
select public._cek('pengurus aktif membaca semua tagihan', (select count(*)::text from public.dues), '2');
reset role;

select set_config('request.jwt.claim.sub', 'dddddddd-0000-0000-0000-000000000004', false);
set role authenticated;
select public._cek('pemilik PB lain hanya membaca PB-nya',
  (select string_agg(event_id, ',') from public.dues), 'e-lain');
reset role;

select set_config('request.jwt.claim.sub', '', false);
set role anon;
select public._cekb('tamu tidak bisa membaca tagihan', public._ditolak('select 1 from public.dues'));
select public._cekb('tamu tidak bisa memakai daftar id', public._ditolak('select public.my_managed_event_ids()'));
reset role;

-- ===== Tidak kembali ke cara lama =====
select public._cek('izin baca tidak dicek per baris',
  (select count(*)::text from pg_policies where schemaname = 'public'
     and tablename in ('dues', 'attendance', 'rsvps') and cmd in ('SELECT', 'ALL')
     and (qual like '%manages_event_member%' or qual like '%is_member_self%')), '0');

\pset tuples_only off
select no, case when ok then 'LOLOS' else 'GAGAL' end as hasil, label, detail from public._hasil order by no;
select count(*) filter (where ok) as lolos, count(*) filter (where not ok) as gagal from public._hasil;
