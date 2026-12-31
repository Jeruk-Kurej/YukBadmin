-- Uji kabar untuk pengurus (minta gabung, bukti transfer, pembatalan), jawaban
-- permintaan gabung, dan member yang diikutkan pengurus.
-- Jalankan setelah tiruan dan semua migrasi. Jangan dijalankan di project
-- Supabase sungguhan: tes ini membuat dan menghapus pengguna palsu.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_kabar (no serial, label text, ok boolean);
create function public._okk(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_kabar (label, ok) values (label, coalesce(ok, false)) $$;
create function public._u(n integer) returns uuid language sql immutable as $$
  select ('ffffffff-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid
$$;
create function public._wa(n integer) returns text language sql immutable as $$
  select '62811300' || lpad(n::text, 4, '0')
$$;

-- Menjalankan satu perintah sebagai pengguna app. Hasilnya nilai pertama dari
-- select, kosong untuk perintah lain, atau pesan galatnya.
create function public._sebagai(n integer, perintah text) returns text
language plpgsql as $$
declare
  hasil text;
begin
  perform set_config('request.jwt.claim.sub', public._u(n)::text, true);
  set local role authenticated;
  begin
    if perintah ~ '^select ' then
      execute perintah into hasil;
    else
      execute perintah;
    end if;
  exception when others then
    hasil := 'galat: ' || sqlerrm;
  end;
  reset role;
  perform set_config('request.jwt.claim.sub', '', true);
  return hasil;
end $$;

-- "judul. isi [topik]" semua notifikasi HP satu akun, dari yang pertama.
create function public._kabar(n integer) returns text language sql as $$
  select coalesce(string_agg(title || '. ' || body || ' [' || topic || ']', ' / ' order by created_at, title), '-')
    from public.push_queue where user_id = public._u(n)
$$;

-- 1 pemilik, 2 pengurus, 3 dan 4 member, 5 dan 6 pemain yang minta gabung.
insert into auth.users (id, email, raw_user_meta_data)
select public._u(n), 'kabar' || n || '@contoh.id', jsonb_build_object('name', nama)
  from (values (1, 'Pak Hendra'), (2, 'Wawan'), (3, 'Rina'), (4, 'Dodi'), (5, 'Sari'), (6, 'Tono')) v(n, nama);
insert into public.push_devices (fid, user_id, platform)
select 'hp-uji-kabar-' || lpad(n::text, 8, '0'), public._u(n), 'android' from generate_series(1, 6) n;
insert into public.pbs (id, owner_id, name, venue, district, area, quota, min_level,
    max_level, member_types, fee_per_session, manager_name, manager_whatsapp, plan_until)
values ('pk-satu', public._u(1), 'PB East', 'GOR East', 'Gubeng', 'Surabaya', 60, 'f', 'c',
  '{tetap,insidental}', 50000, 'Pak Hendra', public._wa(1), now() + interval '90 days');
insert into public.members (id, pb_id, user_id, name, type, whatsapp) values
  ('mk-3', 'pk-satu', public._u(3), 'Rina', 'tetap', public._wa(3)),
  ('mk-4', 'pk-satu', public._u(4), 'Dodi', 'tetap', public._wa(4)),
  ('mk-7', 'pk-satu', null, 'Tanpa Akun', 'tetap', null);
insert into public.pb_managers (pb_id, user_id, role, status, name, whatsapp)
values ('pk-satu', public._u(2), 'pengurus', 'aktif', 'Wawan', public._wa(2));
insert into public.session_events (id, pb_id, title, start_at, duration_minutes, venue, quota) values
  ('ek-nanti', 'pk-satu', 'Latihan rutin', '2030-01-02 12:00+00', 120, 'GOR East', 3),
  ('ek-lusa', 'pk-satu', 'Sparing Akbar', '2030-01-05 12:00+00', 120, 'GOR East', null),
  ('ek-lalu', 'pk-satu', 'Latihan rutin', now() - interval '3 days', 120, 'GOR East', null);
delete from public.push_queue;

-- ---------------------------------------------------------------------------
-- Permintaan gabung
-- ---------------------------------------------------------------------------
select public._sebagai(5, format($$insert into public.join_requests (pb_id, name, whatsapp, level) values ('pk-satu', 'Sari', '%s', 'c')$$, public._wa(5)));
select public._okk('semua pengurus dikabari ada yang minta gabung',
  public._kabar(1) = 'Sari mau gabung PB East 🏸. Lihat dulu levelnya, lalu terima atau tolak. [gabung|pk-satu]'
  and public._kabar(2) = public._kabar(1));
select public._okk('member dan pengirimnya tidak dikabari', public._kabar(3) = '-' and public._kabar(5) = '-');
delete from public.push_queue;
select public._sebagai(6, format($$insert into public.join_requests (pb_id, name, whatsapp) values ('pk-satu', 'Tono', '%s')$$, public._wa(6)));
select public._okk('yang menunggu disebut jumlahnya',
  public._kabar(1) = '2 orang mau gabung PB East 🏸. Terbaru dari Tono. Terima atau tolak di app. [gabung|pk-satu]');

delete from public.push_queue;
select public._sebagai(2, format('select public.accept_join_request(%L)', (select id from public.join_requests where name = 'Sari')));
select public._okk('yang diterima langsung dikabari',
  public._kabar(5) = 'Kamu diterima di PB East 🎉. Jadwal dan iurannya sudah ada di PB-ku. [diterima|pk-satu]');
select public._sebagai(2, format('select public.decline_join_request(%L)', (select id from public.join_requests where name = 'Tono')));
select public._okk('yang ditolak dikabari dengan sopan',
  public._kabar(6) = 'Permintaan ke PB East belum diterima. Tanya dulu ke pengurusnya, lalu kirim lagi. [ditolak|pk-satu]');
delete from public.push_queue;
select public._sebagai(6, format($$insert into public.join_requests (pb_id, name, whatsapp) values ('pk-satu', 'Tono', '%s')$$, public._wa(6)));
delete from public.push_queue;
select public._sebagai(6, format('select public.cancel_join_request(%L)',
  (select id from public.join_requests where name = 'Tono' and status = 'menunggu')));
select public._okk('batal sendiri tidak dikabarkan', not exists (select 1 from public.push_queue));

-- ---------------------------------------------------------------------------
-- Diikutkan pengurus
-- ---------------------------------------------------------------------------
select public._sebagai(1, $$insert into public.rsvps (event_id, member_id, status) values ('ek-nanti', 'mk-3', 'ikut'), ('ek-nanti', 'mk-7', 'ikut')$$);
select public._okk('member yang punya akun diberi tahu sesinya hari apa',
  public._kabar(3) = 'Kamu diikutkan main di PB East 🏸. Latihan rutin Rabu, 2 Januari 2030, 19.00 di GOR East. Tidak bisa? Ubah di app. [ikut|pk-satu|ek-nanti]');
select public._okk('waktunya tercatat untuk halaman Notifikasi',
  (select bool_and(added_at is not null) from public.rsvps where event_id = 'ek-nanti'));
delete from public.push_queue;
select public._sebagai(1, $$insert into public.rsvps (event_id, member_id, status) values ('ek-nanti', 'mk-4', 'tunggu')$$);
select public._okk('yang masuk daftar tunggu juga',
  public._kabar(4) = 'Kamu masuk daftar tunggu PB East. Latihan rutin Rabu, 2 Januari 2030, 19.00 di GOR East. Tidak bisa? Ubah di app. [ikut|pk-satu|ek-nanti]');
delete from public.push_queue;
select public._sebagai(4, $$select public.member_set_rsvp('ek-lusa', 'ikut')$$);
select public._okk('menjawab sendiri tidak dianggap diikutkan',
  (select added_at is null from public.rsvps where event_id = 'ek-lusa' and member_id = 'mk-4')
  and public._kabar(4) = '-');
select public._sebagai(3, $$select public.member_set_rsvp('ek-nanti', 'tidak')$$);
select public._okk('membatalkan sendiri menghapus tandanya',
  (select added_at is null from public.rsvps where event_id = 'ek-nanti' and member_id = 'mk-3'));
delete from public.push_queue;
select public._sebagai(1, $$insert into public.rsvps (event_id, member_id, status) values ('ek-lalu', 'mk-3', 'ikut')$$);
select public._okk('sesi yang sudah lewat tidak dikabarkan', public._kabar(3) = '-');
select public._sebagai(1, $$insert into public.rsvps (event_id, member_id, status) values ('ek-lusa', 'mk-3', 'tidak')$$);
select public._okk('ditandai tidak ikut: tidak membunyikan HP-nya', public._kabar(3) = '-');
select public._okk('member tidak bisa menandai dirinya diikutkan',
  public._sebagai(4, $$update public.rsvps set added_at = now() where member_id = 'mk-4'$$) is null
  and not exists (select 1 from public.rsvps where event_id = 'ek-lusa' and member_id = 'mk-4' and added_at is not null));

-- ---------------------------------------------------------------------------
-- Bukti transfer
-- ---------------------------------------------------------------------------
delete from public.push_queue;
select public._sebagai(4, format($$select public.member_submit_proof('ek-lusa', 'pk-satu/ek-lusa/%s/satu.jpg')$$, public._u(4)));
select public._okk('pengurus dikabari ada bukti baru',
  public._kabar(1) = 'Dodi sudah transfer 💸. PB East: cek bukti iuran Sparing Akbar Sabtu, 5 Januari 2030. [bukti|pk-satu|ek-lusa]');
select public._okk('pengirimnya tidak', public._kabar(4) = '-');
delete from public.push_queue;
select public._sebagai(3, $$select public.member_set_rsvp('ek-lusa', 'ikut')$$);
select public._sebagai(3, format($$select public.member_submit_proof('ek-lusa', 'pk-satu/ek-lusa/%s/dua.jpg')$$, public._u(3)));
select public._okk('bukti berikutnya di sesi yang sama disebut jumlahnya',
  public._kabar(2) = '2 bukti transfer menunggu dicek 💸. PB East: cek bukti iuran Sparing Akbar Sabtu, 5 Januari 2030. [bukti|pk-satu|ek-lusa]');
delete from public.push_queue;
select public._sebagai(3, $$select public.member_set_rsvp('ek-nanti', 'ikut')$$);
select public._sebagai(3, format($$select public.member_submit_proof('ek-nanti', 'pk-satu/ek-nanti/%s/dua.jpg')$$, public._u(3)));
select public._okk('satu foto untuk dua sesi dikabarkan sekali', public._kabar(1) = '-');

-- ---------------------------------------------------------------------------
-- Pembatalan
-- ---------------------------------------------------------------------------
update public.dues set paid = true, paid_at = now(), proof_status = 'disetujui' where event_id = 'ek-lusa';
delete from public.push_queue;
select public._sebagai(3, $$select public.member_set_rsvp('ek-lusa', 'tidak')$$);
select public._okk('batal setelah bayar: pengurus tahu berapa yang dikembalikan',
  public._kabar(1) = 'Rina batal ikut. PB East: kembalikan Rp50.000 untuk Sparing Akbar Sabtu, 5 Januari 2030. [batal|pk-satu|ek-lusa|mk-3]');
delete from public.push_queue;
update public.dues set refund_status = 'tidakKembali' where event_id = 'ek-lusa' and member_id = 'mk-3';
select public._sebagai(3, $$select public.member_request_refund('ek-lusa', 'Sakit')$$);
select public._okk('minta uangnya kembali',
  public._kabar(2) = 'Rina minta uangnya kembali. PB East: Sparing Akbar Sabtu, 5 Januari 2030. Setujui atau tolak di app. [batal|pk-satu|ek-lusa|mk-3]');
delete from public.push_queue;
select public._sebagai(1, $$update public.dues set refund_status = 'perlu' where event_id = 'ek-lusa' and member_id = 'mk-3'$$);
select public._okk('diputuskan pengurus: tidak dikabarkan lagi', not exists (select 1 from public.push_queue));

select case when ok then 'LOLOS ' else 'GAGAL ' end || label from public._hasil_kabar order by no;
drop table public._hasil_kabar;
drop function public._okk(text, boolean), public._sebagai(integer, text), public._kabar(integer), public._wa(integer);
delete from auth.users where id::text like 'ffffffff-%';
drop function public._u(integer);
