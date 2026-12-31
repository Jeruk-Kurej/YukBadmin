-- Uji pengingat iuran lewat app: notifikasi, jadwal, dan ikon hanya untuk PB
-- Plus. PB Gratis tetap bisa mencatat bahwa membernya sudah dihubungi.
-- Jalankan setelah tiruan dan semua migrasi. Jangan dijalankan di project
-- Supabase sungguhan: tes ini menambah pengguna palsu ke auth.users.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_ipp (no serial, label text, ok boolean);
create function public._okp(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_ipp (label, ok) values (label, coalesce(ok, false)) $$;
grant insert, select on public._hasil_ipp to authenticated;
grant usage on sequence public._hasil_ipp_no_seq to authenticated;
create function public._ditolakp(q text) returns boolean language plpgsql as $$
begin
  execute q;
  return false;
exception when others then
  return true;
end $$;
delete from public.push_queue;

-- A pengurus kedua PB, B member yang diuji.
insert into auth.users (id, email, raw_user_meta_data) values
  ('99999999-1111-0000-0000-00000000000a', 'pengurus91@contoh.id', '{"name":"Pengurus"}'),
  ('99999999-1111-0000-0000-00000000000b', 'member91@contoh.id', '{"name":"Budi Santoso"}');
set role authenticated;
set request.jwt.claim.sub = '99999999-1111-0000-0000-00000000000a';
insert into public.pbs (id, name, venue, district, area, quota, min_level, max_level, member_types, fee_per_session, manager_name, manager_whatsapp)
  values
  ('pp-gratis', 'PB Gratisan', 'GOR Uji', 'Gubeng', 'Surabaya Timur', 20, 'f', 'c', '{tetap}', 30000, 'Andi', '628122223333'),
  ('pp-plus', 'PB Berlangganan', 'GOR Uji', 'Gubeng', 'Surabaya Timur', 20, 'f', 'c', '{tetap}', 30000, 'Andi', '628122223333');
reset role;
update public.pbs set plan_until = now() + interval '30 days' where id = 'pp-plus';
insert into public.members (id, pb_id, name, type, user_id) values
  ('mp-gratis', 'pp-gratis', 'Budi Santoso', 'tetap', '99999999-1111-0000-0000-00000000000b'),
  ('mp-plus', 'pp-plus', 'Budi Santoso', 'tetap', '99999999-1111-0000-0000-00000000000b');
-- Sesi di PB Gratis lebih lama, jadi telatnya juga lebih lama.
insert into public.session_events (id, pb_id, title, start_at, duration_minutes, venue) values
  ('ep-gratis', 'pp-gratis', 'Latihan gratisan', now() - interval '10 days', 120, 'GOR Uji'),
  ('ep-plus', 'pp-plus', 'Latihan plus', now() - interval '3 days', 120, 'GOR Uji');
insert into public.dues (event_id, member_id, amount) values
  ('ep-gratis', 'mp-gratis', 30000), ('ep-plus', 'mp-plus', 30000);
select set_config('session_replication_role', 'replica', false) \g /dev/null
update public.dues set billed_at = null;
select set_config('session_replication_role', 'origin', false) \g /dev/null

create function public._iuran(e text) returns public.dues
language sql as $$ select d from public.dues d where event_id = e $$;
create function public._antrep(k text default 'iuran') returns integer
language sql as $$ select count(*)::integer from public.push_queue where kind = k $$;
create function public._tgl(e text) returns timestamptz
language sql as $$
  select date_trunc('day', start_at, 'Asia/Jakarta') from public.session_events where id = e $$;
create function public._sejakp() returns timestamptz
language sql as $$ select public.due_unpaid_since('99999999-1111-0000-0000-00000000000b') $$;
grant execute on function public._iuran(text) to authenticated;

-- ---------------- Kirim sekarang ----------------
set role authenticated;
set request.jwt.claim.sub = '99999999-1111-0000-0000-00000000000a';
update public.dues set reminded_at = now() where event_id = 'ep-gratis';
select public._okp('PB Gratis: pengurus tetap bisa mencatat sudah dihubungi',
  (public._iuran('ep-gratis')).reminded_at = now()
  or (public._iuran('ep-gratis')).reminded_at is not null);
reset role;
select public._okp('PB Gratis: tidak ada notifikasi ke HP member', public._antrep() = 0);
set role authenticated;
update public.dues set reminded_at = now() where event_id = 'ep-plus';
reset role;
select public._okp('PB Plus: notifikasinya dikirim',
  public._antrep() = 1
  and (select body like 'Dari PB Berlangganan: %' from public.push_queue where kind = 'iuran'));

-- Tagihan yang dibuat dengan reminded_at langsung terisi.
delete from public.push_queue;
insert into public.session_events (id, pb_id, title, start_at, duration_minutes, venue) values
  ('ep-gratis-2', 'pp-gratis', 'Latihan lain', now() - interval '2 days', 120, 'GOR Uji');
insert into public.dues (event_id, member_id, amount, reminded_at)
  values ('ep-gratis-2', 'mp-gratis', 30000, now());
select public._okp('PB Gratis: tagihan baru yang sudah ditandai juga tidak dikirim', public._antrep() = 0);
delete from public.dues where event_id = 'ep-gratis-2';
delete from public.push_queue;

-- ---------------- Jadwal ----------------
update public.dues set reminded_at = null;
update public.dues set remind_next_at = now() - interval '1 minute' where event_id = 'ep-gratis';
select public._okp('jadwal PB Gratis: tidak ada yang dikirim', public.run_due_reminders() = 0);
select public._okp('jadwal PB Gratis: tidak ditulis sudah diingatkan',
  (public._iuran('ep-gratis')).reminded_at is null and public._antrep() = 0);
select public._okp('jadwal PB Gratis: yang sekali ditunda sehari, jamnya tetap',
  (public._iuran('ep-gratis')).remind_next_at
    between now() + interval '23 hours 58 minutes' and now() + interval '1 day');
update public.dues set remind_next_at = now() - interval '1 minute', remind_every_days = 3
  where event_id = 'ep-gratis';
select public.run_due_reminders() \g /dev/null
select public._okp('jadwal PB Gratis: yang berulang digeser sesuai ulangannya',
  (public._iuran('ep-gratis')).remind_next_at
    between now() + interval '2 days 23 hours' and now() + interval '3 days'
  and (public._iuran('ep-gratis')).remind_every_days = 3);
update public.dues set remind_next_at = now() - interval '1 minute' where event_id = 'ep-plus';
select public._okp('jadwal PB Plus: jalan seperti biasa',
  public.run_due_reminders() = 1 and public._antrep() = 1);

-- Paketnya diperpanjang: jadwal lama jalan lagi pada jamnya.
delete from public.push_queue;
update public.pbs set plan_until = now() + interval '30 days' where id = 'pp-gratis';
select public._okp('sesudah naik ke PB Plus: tidak langsung menyusul', public.run_due_reminders() = 0);
update public.dues set remind_next_at = now() - interval '1 minute' where event_id = 'ep-gratis';
select public.run_due_reminders() \g /dev/null
select public._okp('sesudah naik ke PB Plus: jadwalnya jalan lagi',
  (select count(*) = 1 and bool_and(body like 'Dari PB Gratisan: %') from public.push_queue));

-- ---------------- Ikon app ----------------
select public._okp('ikon: dua PB Plus, dipakai telat yang paling lama', public._sejakp() = public._tgl('ep-gratis'));
update public.pbs set plan_until = null where id = 'pp-gratis';
select public._okp('ikon: iuran PB Gratis tidak dihitung', public._sejakp() = public._tgl('ep-plus'));
update public.pbs set plan_until = now() - interval '1 minute' where id = 'pp-plus';
select public._okp('ikon: PB Plus yang sudah berakhir tidak dihitung', public._sejakp() is null);

-- ---------------- PB Plus berakhir ----------------
-- Ikon di HP berubah sendiri tiap hari, jadi harus diberi tahu untuk berhenti.
delete from public.push_queue;
select public.run_due_reminders() \g /dev/null
select public._okp('berakhir, tanpa HP bermaskot: tidak ada pesan', public._antrep('iuran_ubah') = 0);
set role authenticated;
set request.jwt.claim.sub = '99999999-1111-0000-0000-00000000000b';
select public.register_push_device('fid-ipp-hp-android-00', 'android', true) \g /dev/null
reset role;
select public.run_due_reminders() \g /dev/null
select public._okp('berakhir: satu pesan diam ke member yang iurannya telat',
  public._antrep('iuran_ubah') = 1 and public._antrep() = 0);
select public._okp('berakhir: isinya tanpa tanggal telat',
  (select public.claim_push(id) ->> 'unpaid_since' = ''
     from public.push_queue where kind = 'iuran_ubah'));
select public.run_due_reminders() \g /dev/null
select public._okp('berakhir: tidak diulang tiap menit', public._antrep('iuran_ubah') = 1);
delete from public.push_queue;
update public.pbs set plan_until = now() - interval '2 days' where id = 'pp-plus';
select public.run_due_reminders() \g /dev/null
select public._okp('sudah lama berakhir: tidak ada pesan lagi', public._antrep('iuran_ubah') = 0);
update public.pbs set plan_until = now() - interval '1 minute' where id = 'pp-plus';
update public.dues set proof_status = 'menunggu' where event_id = 'ep-plus';
delete from public.push_queue;
select public.run_due_reminders() \g /dev/null
select public._okp('berakhir, tidak ada yang telat: tidak ada pesan', public._antrep('iuran_ubah') = 0);

-- ---------------- Tetap untuk semua PB ----------------
delete from public.push_queue;
update public.dues set proof_path = 'pp-gratis/ep-gratis/x/a.jpg', proof_status = 'menunggu'
  where event_id = 'ep-gratis';
delete from public.push_queue;
set role authenticated;
set request.jwt.claim.sub = '99999999-1111-0000-0000-00000000000a';
update public.dues set received = 20000, received_at = now(),
  part_proofs = part_proofs || proof_path, proof_path = null, proof_status = null
  where event_id = 'ep-gratis';
reset role;
select public._okp('PB Gratis: kabar transfer kurang tetap sampai',
  (select count(*) = 1 and bool_and(title like 'Kurang Rp10.000 lagi, Budi%')
     from public.push_queue where kind <> 'iuran_ubah'));

-- ---------------- Hak akses ----------------
set role authenticated;
set request.jwt.claim.sub = '99999999-1111-0000-0000-00000000000b';
select public._okp('member tidak bisa memanggil fungsi pembantu',
  public._ditolakp('select public.push_plus_ended()')
  and public._ditolakp('select public.run_due_reminders()'));
reset role;

select case when ok then 'LOLOS ' else 'GAGAL ' end || label from public._hasil_ipp order by no;
