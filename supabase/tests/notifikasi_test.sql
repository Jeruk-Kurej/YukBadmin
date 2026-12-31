-- Uji notifikasi HP: pendaftaran HP, antrean, dan pemicu pengingat iuran.
-- Jalankan setelah tiruan, semua migrasi, dan seed.sql. Jangan dijalankan di
-- project Supabase sungguhan: tes ini menambah pengguna palsu ke auth.users.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_notif (no serial, label text, ok boolean);
grant insert, select on public._hasil_notif to authenticated, anon, service_role;
grant usage on sequence public._hasil_notif_no_seq to authenticated, anon, service_role;
create function public._okn(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_notif (label, ok) values (label, coalesce(ok, false)) $$;
create function public._ditolakn(q text) returns boolean language plpgsql as $$
begin
  execute q;
  return false;
exception when others then
  return true;
end $$;

-- P pengurus, M member, L orang lain.
insert into auth.users (id, email, raw_user_meta_data) values
  ('66666666-0000-0000-0000-00000000000a', 'pengurus6@contoh.id', '{"name":"Pengurus"}'),
  ('66666666-0000-0000-0000-00000000000b', 'member6@contoh.id', '{"name":"Member"}'),
  ('66666666-0000-0000-0000-00000000000c', 'lain6@contoh.id', '{"name":"Lain"}');

set role authenticated;
set request.jwt.claim.sub = '66666666-0000-0000-0000-00000000000a';
insert into public.pbs (id, name, venue, district, area, quota, min_level, max_level, member_types, fee_per_session, manager_name, manager_whatsapp)
  values ('pb-notif', 'PB Notif', 'GOR Uji', 'Gubeng', 'Surabaya Timur', 20, 'f', 'c', '{tetap}', 150000, 'Andi', '628122223333');
insert into public.members (id, pb_id, name, type, whatsapp) values
  ('mn-akun', 'pb-notif', 'Member', 'tetap', '628133334444'),
  ('mn-tanpa', 'pb-notif', 'Tanpa Akun', 'tetap', '628155556666');
-- 19 Desember 2026 pukul 19.00 WIB, hari Sabtu.
insert into public.session_events (id, pb_id, title, start_at, duration_minutes, venue) values
  ('en-1', 'pb-notif', 'Latihan rutin', '2026-12-19 12:00+00', 120, 'GOR Uji'),
  ('en-2', 'pb-notif', 'Latihan malam', '2026-12-19 18:00+00', 120, 'GOR Uji');
insert into public.dues (event_id, member_id, amount) values
  ('en-1', 'mn-akun', 150000), ('en-1', 'mn-tanpa', 150000), ('en-2', 'mn-akun', 50000);
reset role;
update public.members set user_id = '66666666-0000-0000-0000-00000000000b' where id = 'mn-akun';
-- Pengingat lewat app hanya untuk PB Plus.
update public.pbs set plan_until = now() + interval '30 days' where id = 'pb-notif';

-- ---------------- Pendaftaran HP ----------------
set role anon;
set request.jwt.claim.sub = '';
select public._okn('tanpa akun tidak bisa mendaftarkan HP',
  public._ditolakn($q$select public.register_push_device('fid-uji-hp-pertama-000', 'android')$q$));
reset role;
set role authenticated;
set request.jwt.claim.sub = '66666666-0000-0000-0000-00000000000c';
select public.register_push_device('fid-uji-hp-pertama-000', 'android');
set request.jwt.claim.sub = '66666666-0000-0000-0000-00000000000b';
select public.register_push_device('fid-uji-hp-pertama-000', 'android');
select public.register_push_device('fid-uji-hp-pertama-000', 'android');
select public.register_push_device('fid-uji-hp-kedua-00000', 'android');
select public._okn('app tidak bisa membaca daftar HP', public._ditolakn('select * from public.push_devices'));
select public._okn('app tidak bisa membaca antrean', public._ditolakn('select * from public.push_queue'));
select public._okn('app tidak bisa mengantre notifikasi sendiri', public._ditolakn(
  $q$insert into public.push_queue (user_id, topic, title, body) values ('66666666-0000-0000-0000-00000000000c', 'x', 'x', 'x')$q$));
select public._okn('app tidak bisa mengambil antrean', public._ditolakn('select public.claim_push(gen_random_uuid())'));
select public._okn('jenis HP lain ditolak', public._ditolakn(
  $q$select public.register_push_device('fid-uji-hp-ketiga-0000', 'windows')$q$));
reset role;
select public._okn('HP pindah ke akun yang terakhir masuk',
  (select array_agg(user_id::text) from public.push_devices where fid = 'fid-uji-hp-pertama-000')
  = array['66666666-0000-0000-0000-00000000000b']);

-- ---------------- Pengingat ----------------
set role authenticated;
set request.jwt.claim.sub = '66666666-0000-0000-0000-00000000000a';
update public.dues set amount = 150000 where event_id = 'en-1';
reset role;
select public._okn('perubahan iuran biasa tidak mengirim apa pun', (select count(*) from public.push_queue) = 0);

set role authenticated;
update public.dues set reminded_at = now() where event_id = 'en-1' and member_id = 'mn-akun';
update public.dues set reminded_at = now() where event_id = 'en-1' and member_id = 'mn-tanpa';
select public._okn('pengingat tersimpan', (select count(*) from public.dues where reminded_at is not null) = 2);
reset role;
select public._okn('satu notifikasi, hanya untuk member yang punya akun',
  (select array_agg(user_id::text) from public.push_queue) = array['66666666-0000-0000-0000-00000000000b']);
-- Kalimatnya bergantung telatnya dan diuji di pengingat_otomatis_test.sql.
select public._okn('isi menyebut PB, nominal, sesi, dan tanggalnya', (select body from public.push_queue)
  like '%PB Notif: Rp150.000 untuk Latihan rutin Sabtu, 19 Desember 2026%');
select public._okn('fungsi pengirim dipanggil dengan id antreannya saja',
  (select body from net._panggilan) = (select jsonb_build_object('id', id) from public.push_queue));

set role authenticated;
update public.dues set reminded_at = now() + interval '1 minute' where event_id = 'en-1' and member_id = 'mn-akun';
reset role;
select public._okn('diingatkan lagi terlalu cepat: tidak dikirim', (select count(*) from public.push_queue) = 1);
set role authenticated;
update public.dues set reminded_at = now() where event_id = 'en-2' and member_id = 'mn-akun';
reset role;
select public._okn('sesi lain tetap dikirim, tanggal ikut waktu Indonesia',
  (select body from public.push_queue where topic like 'iuran|en-2|%')
  like '%PB Notif: Rp50.000 untuk Latihan malam Minggu, 20 Desember 2026%');

create function public._ingatkan(ubah text) returns bigint language plpgsql as $$
begin
  delete from public.push_queue;
  update public.dues set reminded_at = null, paid = false, paid_at = null, cancelled_at = null, proof_status = null,
    refund_status = null, refund_cancelled_at = null where event_id = 'en-1' and member_id = 'mn-akun';
  execute 'update public.dues set ' || ubah || ' where event_id = ''en-1'' and member_id = ''mn-akun''';
  return (select count(*) from public.push_queue);
end $$;
select public._okn('pembanding: iuran terbuka dikirim', public._ingatkan('reminded_at = now()') = 1);
select public._okn('sudah lunas: tidak dikirim', public._ingatkan('reminded_at = now(), paid = true') = 0);
select public._okn('batal ikut: tidak dikirim', public._ingatkan('reminded_at = now(), cancelled_at = now()') = 0);
select public._okn('dana dikembalikan: tidak dikirim',
  public._ingatkan($q$reminded_at = now(), refund_status = 'perlu', refund_cancelled_at = now()$q$) = 0);
select public._okn('bukti sedang dicek: tidak dikirim', public._ingatkan($q$reminded_at = now(), proof_status = 'menunggu'$q$) = 0);
select public._okn('bukti ditolak: tetap dikirim', public._ingatkan($q$reminded_at = now(), proof_status = 'ditolak'$q$) = 1);
select public._okn('pengingat basi: tidak dikirim', public._ingatkan($q$reminded_at = now() - interval '2 days'$q$) = 0);

-- ---------------- Pengiriman ----------------
select public._ingatkan('reminded_at = now()');
select id as antre, title as judul from public.push_queue \gset
set role service_role;
select public.claim_push(:'antre') as isi \gset
select public._okn('pengirim mendapat isi dan semua HP penerima',
  (:'isi')::jsonb ->> 'title' = :'judul'
  and jsonb_array_length((:'isi')::jsonb -> 'fids') = 2);
select public._okn('antrean yang sama tidak bisa diambil dua kali', public.claim_push(:'antre') is null);
select public._okn('id asal-asalan tidak menghasilkan apa pun', public.claim_push(gen_random_uuid()) is null);
select public.finish_push(:'antre', 1, array['fid-uji-hp-kedua-00000'], null);
select public._okn('HP yang sudah tidak berlaku dibuang, yang lain tetap',
  (select array_agg(fid) from public.push_devices) = array['fid-uji-hp-pertama-000']);
select public._okn('hasil kirim tercatat', (select sent from public.push_queue where id = :'antre') = 1);
reset role;

-- Gagal terkirim: boleh dicoba lagi tanpa menunggu.
update public.push_queue set sent = 0, error = 'uji' where id = :'antre';
update public.dues set reminded_at = now() + interval '2 minutes' where event_id = 'en-1' and member_id = 'mn-akun';
select public._okn('yang gagal terkirim boleh dikirim lagi', (select count(*) from public.push_queue) = 2);

-- Pemanggil jaringan rusak: pengingatnya tetap tersimpan.
delete from public.push_queue;
alter function net.http_post(text, jsonb, jsonb, jsonb, int) rename to http_post_rusak;
update public.dues set reminded_at = '2030-01-01' where event_id = 'en-1' and member_id = 'mn-akun';
select public._okn('pengiriman rusak tidak menggagalkan pengingat',
  (select reminded_at from public.dues where event_id = 'en-1' and member_id = 'mn-akun') = '2030-01-01');
alter function net.http_post_rusak(text, jsonb, jsonb, jsonb, int) rename to http_post;

delete from auth.users where id = '66666666-0000-0000-0000-00000000000b';
select public._okn('akun dihapus: HP-nya ikut terhapus', (select count(*) from public.push_devices) = 0);

select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil_notif order by no;
select count(*) filter (where ok) as lolos, count(*) filter (where not ok) as gagal from public._hasil_notif;
