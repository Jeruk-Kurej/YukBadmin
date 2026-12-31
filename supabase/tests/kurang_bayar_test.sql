-- Uji iuran yang baru dibayar sebagian: kabar ke member, pengingat sisanya,
-- dan uang yang sudah masuk tidak hilang. Jalankan setelah tiruan dan semua
-- migrasi. Jangan dijalankan di project Supabase sungguhan: tes ini menambah
-- pengguna palsu ke auth.users.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_kur (no serial, label text, ok boolean);
create function public._okk(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_kur (label, ok) values (label, coalesce(ok, false)) $$;
grant insert, select on public._hasil_kur to authenticated;
grant usage on sequence public._hasil_kur_no_seq to authenticated;
delete from public.push_queue;

-- A pengurus, B member yang diuji.
insert into auth.users (id, email, raw_user_meta_data) values
  ('88888888-0000-0000-0000-00000000000a', 'pengurus8@contoh.id', '{"name":"Pengurus"}'),
  ('88888888-0000-0000-0000-00000000000b', 'member8@contoh.id', '{"name":"Budi Santoso"}');
set role authenticated;
set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000a';
insert into public.pbs (id, name, venue, district, area, quota, min_level, max_level, member_types, fee_per_session, manager_name, manager_whatsapp)
  values ('pb-kur', 'PB Kurang', 'GOR Uji', 'Gubeng', 'Surabaya Timur', 20, 'f', 'c', '{tetap}', 30000, 'Andi', '628122223333');
reset role;
-- Pengingat lewat app hanya untuk PB Plus.
update public.pbs set plan_until = now() + interval '30 days' where id = 'pb-kur';
insert into public.members (id, pb_id, name, type, user_id) values
  ('mk-budi', 'pb-kur', 'Budi Santoso', 'tetap', '88888888-0000-0000-0000-00000000000b');
insert into public.session_events (id, pb_id, title, start_at, duration_minutes, venue) values
  ('ek-1', 'pb-kur', 'Latihan rutin', now() - interval '26 hours', 120, 'GOR Uji'),
  ('ek-2', 'pb-kur', 'Latihan sore', now() - interval '50 hours', 120, 'GOR Uji'),
  ('ek-3', 'pb-kur', 'Latihan besok', now() + interval '3 days', 120, 'GOR Uji');
insert into public.dues (event_id, member_id, amount) values
  ('ek-1', 'mk-budi', 30000), ('ek-2', 'mk-budi', 30000);

create function public._due(e text) returns public.dues
language sql as $$ select d from public.dues d where event_id = e and member_id = 'mk-budi' $$;
create function public._kirim(e text, f text) returns void
language sql as $$
  select public.member_submit_proof(e, 'pb-kur/' || e || '/88888888-0000-0000-0000-00000000000b/' || f) $$;
-- Yang dikirim app pengurus saat menekan "Uangnya kurang".
create function public._kurang(e text, uang integer) returns void
language sql as $$
  update public.dues set received = received + uang, received_at = now(),
    part_proofs = part_proofs || proof_path,
    proof_path = null, proof_status = null, proof_reason = null, proof_sent_at = null
  where event_id = e and member_id = 'mk-budi' $$;
grant execute on function public._due(text), public._kirim(text, text), public._kurang(text, integer) to authenticated;

-- ---------------- Satu transfer untuk dua sesi ----------------
set role authenticated;
set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000b';
select public._kirim('ek-1', 'a.jpg'), public._kirim('ek-2', 'a.jpg') \g /dev/null
update public.dues set received = 30000;
select public._okk('member tidak bisa mengisi uang masuk sendiri', (public._due('ek-1')).received = 0);
set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000a';
select public._kurang('ek-1', 20000) \g /dev/null
reset role;
select public._okk('sesi pertama dicatat: belum ada kabar', (select count(*) = 0 from public.push_queue));
set role authenticated;
select public._kurang('ek-2', 20000) \g /dev/null
reset role;
select public._okk('sesi terakhir dicatat: satu kabar dengan jumlah gabungan',
  (select count(*) = 1 from public.push_queue)
  and (select title = 'Kurang Rp20.000 lagi, Budi 🙌'
     and body = 'Dari PB Kurang: yang masuk baru Rp40.000 dari Rp60.000. Transfer sisanya, lalu kirim satu bukti lagi.'
     from public.push_queue));
select public._okk('bukti pertama tetap tersimpan',
  (public._due('ek-1')).part_proofs = array['pb-kur/ek-1/88888888-0000-0000-0000-00000000000b/a.jpg']);

-- ---------------- Pengingat menagih sisanya ----------------
delete from public.push_queue;
update public.dues set reminded_at = now() where event_id = 'ek-1';
select public._okk('pengingat menyebut sisanya saja',
  (select body like '%sisa Rp10.000 untuk Latihan rutin%' from public.push_queue));

-- ---------------- Bukti tambahan ----------------
delete from public.push_queue;
set role authenticated;
set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000b';
select public._kirim('ek-1', 'b.jpg'), public._kirim('ek-2', 'b.jpg') \g /dev/null
reset role;
select public._okk('bukti tambahan tidak menghapus yang pertama',
  (public._due('ek-1')).received = 20000 and cardinality((public._due('ek-1')).part_proofs) = 1
  and (public._due('ek-1')).proof_status = 'menunggu');
update public.dues set reminded_at = now() + interval '1 second' where event_id = 'ek-1';
select public._okk('sedang dicek: tidak diingatkan', (select count(*) = 0 from public.push_queue));
update public.dues set proof_status = 'ditolak', proof_reason = 'Buram' where event_id = 'ek-1';
select public._okk('bukti tambahan ditolak: uang yang masuk tetap ada',
  (public._due('ek-1')).received = 20000);
update public.dues set paid = true, paid_at = now(), proof_status = 'disetujui';
select public._okk('disetujui: lunas tanpa kabar kurang', (select count(*) = 0 from public.push_queue where topic like 'kurang|%'));

-- ---------------- Batal ikut setelah membayar sebagian ----------------
set role authenticated;
set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000b';
select public.member_set_rsvp('ek-3', 'ikut') \g /dev/null
select public._kirim('ek-3', 'c.jpg') \g /dev/null
set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000a';
select public._kurang('ek-3', 10000) \g /dev/null
set request.jwt.claim.sub = '88888888-0000-0000-0000-00000000000b';
select public.member_set_rsvp('ek-3', 'tidak') \g /dev/null
reset role;
select public._okk('batal: uang yang masuk perlu dikembalikan',
  (public._due('ek-3')).refund_status = 'perlu' and (public._due('ek-3')).received = 10000);
set role authenticated;
select public.member_set_rsvp('ek-3', 'ikut') \g /dev/null
reset role;
select public._okk('ikut lagi: sisanya ditagih lagi',
  (public._due('ek-3')).refund_status is null and public.due_needs_payment(public._due('ek-3')));

-- Sudah batal saat buktinya dicek: urusannya pengembalian, bukan kurang bayar.
delete from public.push_queue;
update public.dues set received = received + 5000, refund_status = 'perlu', refund_cancelled_at = now()
 where event_id = 'ek-3';
select public._okk('sudah batal: tidak ada kabar kurang', (select count(*) = 0 from public.push_queue));

-- ---------------- Hapus member ----------------
update public.dues set refund_status = null, refund_cancelled_at = null where event_id = 'ek-3';
delete from public.dues where event_id <> 'ek-3';
delete from public.members where id = 'mk-budi';
select public._okk('member dihapus: catatan uangnya tetap ada',
  (public._due('ek-3')).received = 15000
  and exists (select 1 from public.members where id = 'mk-budi' and archived_at is not null));

-- ---------------- Pengiriman rusak ----------------
update public.members set archived_at = null, user_id = '88888888-0000-0000-0000-00000000000b' where id = 'mk-budi';
alter function net.http_post(text, jsonb, jsonb, jsonb, int) rename to http_post_rusak;
set client_min_messages = error;
update public.dues set received = 16000 where event_id = 'ek-3';
reset client_min_messages;
alter function net.http_post_rusak(text, jsonb, jsonb, jsonb, int) rename to http_post;
select public._okk('pengiriman rusak tidak menggagalkan catatan uang', (public._due('ek-3')).received = 16000);

-- Dibersihkan supaya tes lain bisa dijalankan di database yang sama.
delete from public.pbs where id = 'pb-kur';
delete from auth.users where id::text like '88888888-%';
truncate net._panggilan;

select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil_kur order by no;
select count(*) filter (where ok) as lolos, count(*) filter (where not ok) as gagal from public._hasil_kur;
