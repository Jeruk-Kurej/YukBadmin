-- Uji pengingat iuran otomatis: jadwal, kalimat per tahap, dan pesan diam.
-- Jalankan setelah tiruan dan semua migrasi. Jangan dijalankan di project
-- Supabase sungguhan: tes ini menambah pengguna palsu ke auth.users.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_oto (no serial, label text, ok boolean);
grant insert, select on public._hasil_oto to authenticated, anon, service_role;
grant usage on sequence public._hasil_oto_no_seq to authenticated, anon, service_role;
create function public._oko(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_oto (label, ok) values (label, coalesce(ok, false)) $$;
create function public._ditolako(q text) returns boolean language plpgsql as $$
begin
  execute q;
  return false;
exception when others then
  return true;
end $$;
delete from public.push_queue;

-- A pengurus, B member yang diuji, C pengurus PB lain.
insert into auth.users (id, email, raw_user_meta_data) values
  ('77777777-0000-0000-0000-00000000000a', 'pengurus7@contoh.id', '{"name":"Pengurus"}'),
  ('77777777-0000-0000-0000-00000000000b', 'member7@contoh.id', '{"name":"Budi Santoso"}'),
  ('77777777-0000-0000-0000-00000000000c', 'lain7@contoh.id', '{"name":"Lain"}');
set role authenticated;
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000a';
insert into public.pbs (id, name, venue, district, area, quota, min_level, max_level, member_types, fee_per_session, manager_name, manager_whatsapp)
  values ('pb-oto', 'PB Oto', 'GOR Uji', 'Gubeng', 'Surabaya Timur', 20, 'f', 'c', '{tetap}', 30000, 'Andi', '628122223333');
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000c';
insert into public.pbs (id, name, venue, district, area, quota, min_level, max_level, member_types, fee_per_session, manager_name, manager_whatsapp)
  values ('pb-dua', 'PB Dua', 'GOR Dua', 'Gubeng', 'Surabaya Timur', 20, 'f', 'c', '{tetap}', 30000, 'Cici', '628122223334');
reset role;
-- Pengingat lewat app hanya untuk PB Plus.
update public.pbs set plan_until = now() + interval '30 days' where id in ('pb-oto', 'pb-dua');
insert into public.members (id, pb_id, name, type, user_id) values
  ('mo-budi', 'pb-oto', 'Budi Santoso', 'tetap', '77777777-0000-0000-0000-00000000000b'),
  ('mo-tanpa', 'pb-oto', 'Tanpa Akun', 'tetap', null),
  ('md-budi', 'pb-dua', 'Budi', 'tetap', '77777777-0000-0000-0000-00000000000b');
insert into public.session_events (id, pb_id, title, start_at, duration_minutes, venue) values
  ('eo-1', 'pb-oto', 'Latihan rutin', now() - interval '26 hours', 120, 'GOR Uji'),
  ('eo-2', 'pb-oto', 'Latihan sore', now() - interval '50 hours', 120, 'GOR Uji'),
  ('ed-1', 'pb-dua', 'Latihan dua', now() - interval '98 hours', 120, 'GOR Dua'),
  ('ed-besok', 'pb-dua', 'Latihan besok', now() + interval '1 day', 120, 'GOR Dua');
insert into public.dues (event_id, member_id, amount) values
  ('eo-1', 'mo-budi', 30000), ('eo-1', 'mo-tanpa', 30000);

-- Mengembalikan iuran uji ke keadaan awal, tanpa antrean. Tagihannya dianggap
-- dibuat sebelum sesinya, jadi telatnya dihitung sejak sesi mulai. Triggernya
-- dilewati, karena billed_at tidak bisa diubah dengan cara biasa.
create function public._awal() returns void language plpgsql as $$
begin
  perform set_config('session_replication_role', 'replica', true);
  update public.dues set reminded_at = null, remind_next_at = null, remind_every_days = null,
    paid = false, paid_at = null, cancelled_at = null, proof_status = null, refund_status = null,
    refund_cancelled_at = null, amount = 30000, billed_at = null;
  perform set_config('session_replication_role', 'origin', true);
  delete from public.push_queue;
end $$;
create function public._jadwal(e text default 'eo-1', m text default 'mo-budi') returns timestamptz
language sql as $$ select remind_next_at from public.dues where event_id = e and member_id = m $$;
create function public._ingat(e text default 'eo-1', m text default 'mo-budi') returns timestamptz
language sql as $$ select reminded_at from public.dues where event_id = e and member_id = m $$;
create function public._antre(k text default 'iuran') returns integer
language sql as $$ select count(*)::integer from public.push_queue where kind = k $$;

-- ---------------- Hak akses ----------------
set role authenticated;
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000b';
update public.dues set remind_next_at = now() + interval '1 day', remind_every_days = 1;
select public._oko('member tidak bisa mengisi jadwal', public._jadwal() is null);
select public._oko('member tidak bisa membuat iuran berjadwal sendiri', public._ditolako(
  $q$insert into public.dues (event_id, member_id, amount, remind_next_at) values ('eo-2', 'mo-budi', 1, now())$q$));
select public._oko('member tidak bisa menjalankan pengingat', public._ditolako('select public.run_due_reminders()'));
select public._oko('member tidak bisa memanggil fungsi pembantu',
  public._ditolako('select public.due_unpaid_since(auth.uid())')
  and public._ditolako('select public.dispatch_push(gen_random_uuid())')
  and public._ditolako($q$select public.reminders_sent(auth.uid(), 'x')$q$)
  and public._ditolako($q$select public.due_needs_payment(d) from public.dues d$q$)
  and public._ditolako($q$select public.due_deadline(now(), now(), '{}')$q$)
  and public._ditolako('select public.next_reminder_at(now(), 1)'));
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000c';
update public.dues set remind_next_at = now() + interval '1 day' where event_id = 'eo-1';
reset role;
select public._oko('pengurus PB lain tidak bisa mengisi jadwal', public._jadwal() is null);
set role anon;
set request.jwt.claim.sub = '';
select public._oko('pengunjung tidak bisa menjalankan pengingat', public._ditolako('select public.run_due_reminders()'));
reset role;

set role authenticated;
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000a';
update public.dues set remind_next_at = '2030-01-01 12:00+00', remind_every_days = 3 where event_id = 'eo-1' and member_id = 'mo-budi';
select public._oko('pengurus bisa mengisi jadwal', public._jadwal() = '2030-01-01 12:00+00');
select public._oko('ulangan di luar 1 sampai 30 hari ditolak',
  public._ditolako($q$update public.dues set remind_every_days = 0 where event_id = 'eo-1'$q$)
  and public._ditolako($q$update public.dues set remind_every_days = 31 where event_id = 'eo-1' and member_id = 'mo-budi'$q$));
select public._oko('waktu tak terhingga ditolak',
  public._ditolako($q$update public.dues set remind_next_at = '-infinity' where event_id = 'eo-1' and member_id = 'mo-budi'$q$));
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000b';
update public.dues set remind_next_at = null;
select public._oko('member tidak bisa menghapus jadwal', public._jadwal() = '2030-01-01 12:00+00');
select public.member_submit_proof('eo-1', 'pb-oto/eo-1/77777777-0000-0000-0000-00000000000b/a.jpg');
reset role;
select public._oko('mengirim bukti tidak mengubah jadwal',
  (select proof_status = 'menunggu' and remind_next_at = '2030-01-01 12:00+00' and remind_every_days = 3
     from public.dues where event_id = 'eo-1' and member_id = 'mo-budi'));

-- ---------------- Jadwal kosong sendiri ----------------
create function public._kosong(ubah text) returns boolean language plpgsql as $$
begin
  perform public._awal();
  update public.dues set remind_next_at = now() + interval '1 day', remind_every_days = 1
   where event_id = 'eo-1' and member_id = 'mo-budi';
  execute 'update public.dues set ' || ubah || ' where event_id = ''eo-1'' and member_id = ''mo-budi''';
  return (select remind_next_at is null and remind_every_days is null
            from public.dues where event_id = 'eo-1' and member_id = 'mo-budi');
end $$;
select public._oko('pembanding: perubahan lain tidak menghapus jadwal', not public._kosong('amount = 40000'));
select public._oko('lunas: jadwal kosong', public._kosong('paid = true'));
select public._oko('batal: jadwal kosong', public._kosong('cancelled_at = now()'));
select public._oko('dikembalikan: jadwal kosong', public._kosong($q$refund_status = 'perlu', refund_cancelled_at = now()$q$));
select public._oko('dibebaskan: jadwal kosong', public._kosong('amount = 0'));
select public._oko('jadwal dihapus: ulangan ikut kosong', public._kosong('remind_next_at = null'));
select public._oko('bukti menunggu: jadwal tetap', not public._kosong($q$proof_status = 'menunggu'$q$));

-- ---------------- Menjalankan jadwal ----------------
select public._awal();
update public.dues set remind_next_at = now() + interval '1 minute' where event_id = 'eo-1' and member_id = 'mo-budi';
select public._oko('belum waktunya: tidak dikirim', public.run_due_reminders() = 0 and public._antre() = 0);

update public.dues set remind_next_at = now() - interval '1 minute' where event_id = 'eo-1' and member_id = 'mo-budi';
select public._oko('sekali: dikirim', public.run_due_reminders() = 1 and public._antre() = 1);
select public._oko('sekali: waktu tercatat dan jadwal kosong', public._ingat() is not null and public._jadwal() is null);
select public._oko('sekali: tidak terkirim lagi', public.run_due_reminders() = 0 and public._antre() = 1);

-- Server mati 10 hari lebih sedikit, ulangan tiap 3 hari.
select public._awal();
update public.dues set remind_next_at = now() - interval '10 days 5 minutes', remind_every_days = 3
  where event_id = 'eo-1' and member_id = 'mo-budi';
select public.run_due_reminders(), public.run_due_reminders() \g /dev/null
select public._oko('terlewat lama: dikirim satu kali', public._antre() = 1);
select public._oko('berikutnya di kelipatan 3 hari yang akan datang',
  public._jadwal() between now() + interval '1 day 23 hours 50 minutes' and now() + interval '2 days');
select public._oko('ulangan tetap 3 hari',
  (select remind_every_days = 3 from public.dues where event_id = 'eo-1' and member_id = 'mo-budi'));

select public._oko('jam tetap sama di waktu Indonesia, apa pun zona servernya',
  (select bool_and((public.next_reminder_at(t, d) at time zone 'Asia/Jakarta')::time = (t at time zone 'Asia/Jakarta')::time
       and public.next_reminder_at(t, d) > now()
       and public.next_reminder_at(t, d) <= now() + make_interval(days => d)
       and mod((public.next_reminder_at(t, d) at time zone 'Asia/Jakarta')::date - (t at time zone 'Asia/Jakarta')::date, d) = 0)
     from (values (now(), 1), (now() - interval '1 day', 1), (now() - interval '40 days 3 hours', 7),
                  (timestamptz '2026-01-01 23:30+07', 1), (timestamptz '2026-01-01 00:10+07', 3)) v(t, d)));

-- Lunas di tengah jadwal.
update public.dues set paid = true where event_id = 'eo-1' and member_id = 'mo-budi';
select public._oko('lunas di tengah jadwal: berhenti',
  public._jadwal() is null and public.run_due_reminders() = 0 and public._antre() = 1);

-- Bukti menunggu, lalu ditolak.
select public._awal();
update public.dues set remind_next_at = now() - interval '1 minute', proof_status = 'menunggu'
  where event_id = 'eo-1' and member_id = 'mo-budi';
select public._oko('bukti dicek: tidak dikirim', public.run_due_reminders() = 0 and public._antre() = 0 and public._ingat() is null);
select public._oko('bukti dicek: yang sekali ditunda sehari',
  public._jadwal() between now() + interval '23 hours 58 minutes' and now() + interval '1 day');
update public.dues set remind_next_at = now() - interval '1 minute', remind_every_days = 7
  where event_id = 'eo-1' and member_id = 'mo-budi';
select public._oko('bukti dicek: yang berulang digeser sesuai ulangannya',
  public.run_due_reminders() = 0 and public._jadwal() between now() + interval '6 days 23 hours' and now() + interval '7 days');
update public.dues set remind_next_at = now() - interval '1 minute', remind_every_days = null, proof_status = 'ditolak'
  where event_id = 'eo-1' and member_id = 'mo-budi';
select public._oko('bukti ditolak: pengingat jalan lagi', public.run_due_reminders() = 1 and public._antre() = 1);

-- Tanpa akun dan diarsipkan.
select public._awal();
update public.dues set remind_next_at = now() - interval '1 minute', remind_every_days = 1 where member_id = 'mo-tanpa';
select public._oko('member tanpa akun: tidak diingatkan, jadwal digeser',
  public.run_due_reminders() = 0 and public._ingat('eo-1', 'mo-tanpa') is null and public._jadwal('eo-1', 'mo-tanpa') > now());
select public._awal();
update public.members set archived_at = now() where id = 'mo-budi';
update public.dues set remind_next_at = now() - interval '1 minute' where event_id = 'eo-1' and member_id = 'mo-budi';
select public._oko('member diarsipkan: tidak diingatkan', public.run_due_reminders() = 0 and public._antre() = 0);
update public.members set archived_at = null where id = 'mo-budi';

-- Satu baris rusak.
select public._awal();
insert into public.dues (event_id, member_id, amount) values ('eo-2', 'mo-budi', 30000);
create function public._rusak() returns trigger language plpgsql as $$
begin raise exception 'uji baris rusak'; end $$;
create trigger rusak before update on public.dues for each row
  when (new.event_id = 'eo-2' and new.reminded_at is not null) execute function public._rusak();
update public.dues set remind_next_at = now() - interval '2 minutes', remind_every_days = 3 where event_id = 'eo-2';
update public.dues set remind_next_at = now() - interval '1 minute' where event_id = 'eo-1' and member_id = 'mo-budi';
set client_min_messages = error;
select public._oko('satu baris rusak: yang lain tetap dikirim', public.run_due_reminders() = 1 and public._ingat() is not null);
reset client_min_messages;
select public._oko('baris rusak tidak diulang tiap menit', public._jadwal('eo-2') > now() and public._ingat('eo-2') is null);
drop trigger rusak on public.dues;
drop function public._rusak();
delete from public.dues where event_id = 'eo-2';

-- ---------------- Batas kirim ----------------
select public._awal();
update public.dues set reminded_at = now() - interval '1 second' where event_id = 'eo-1' and member_id = 'mo-budi';
update public.dues set reminded_at = now() where event_id = 'eo-1' and member_id = 'mo-budi';
select public._oko('manual: tetap berjeda 20 jam', public._antre() = 1);
update public.dues set remind_next_at = now() - interval '1 minute' where event_id = 'eo-1' and member_id = 'mo-budi';
select public._oko('jadwal boleh menyusul pengingat manual', public.run_due_reminders() = 1 and public._antre() = 2);
update public.dues set reminded_at = now() + interval '1 second' where event_id = 'eo-1' and member_id = 'mo-budi';
select public._oko('sesudah jadwal jalan, manual kembali berjeda', public._antre() = 2);
update public.dues set remind_next_at = now() - interval '1 minute' where event_id = 'eo-1' and member_id = 'mo-budi';
select public.run_due_reminders() \g /dev/null
select public._oko('pengingat ketiga masih dikirim', public._antre() = 3);
update public.dues set remind_next_at = now() - interval '1 minute' where event_id = 'eo-1' and member_id = 'mo-budi';
select public._oko('pengingat keempat dalam 24 jam ditunda',
  public.run_due_reminders() = 0 and public._antre() = 3 and public._jadwal() > now() + interval '23 hours');
update public.push_queue set created_at = now() - interval '25 hours'
  where id = (select id from public.push_queue order by created_at limit 1);
update public.dues set remind_next_at = now() - interval '1 minute' where event_id = 'eo-1' and member_id = 'mo-budi';
select public._oko('lewat 24 jam: boleh lagi', public.run_due_reminders() = 1 and public._antre() = 4);
select public._awal();
insert into public.push_queue (user_id, topic, title, body, created_at)
  select '77777777-0000-0000-0000-00000000000b', 'iuran|eo-1|mo-budi', 'x', 'x', now() - interval '22 hours'
  from generate_series(1, 3);
update public.dues set reminded_at = now() where event_id = 'eo-1' and member_id = 'mo-budi';
select public._oko('batas 3 berlaku juga untuk manual', public._antre() = 3);

-- ---------------- Kalimat ----------------
-- Judul dan isi untuk iuran yang telat sekian hari, dengan jumlah pengingat
-- sebelumnya. Sesinya dibayar sebelum main, jadi telatnya sejak hari sesi.
-- Tanggal sesinya diganti {sesi}.
create function public._kalimat(telat interval, sebelumnya integer) returns text language plpgsql as $$
begin
  perform public._awal();
  update public.session_events set start_at = now() - telat where id = 'eo-1';
  insert into public.push_queue (user_id, topic, title, body, created_at, sent)
    select '77777777-0000-0000-0000-00000000000b', 'iuran|eo-1|mo-budi', 'x', 'x', now() - interval '3 days', 1
    from generate_series(1, sebelumnya);
  -- Yang gagal terkirim tidak ikut dihitung.
  insert into public.push_queue (user_id, topic, title, body, created_at, sent)
    values ('77777777-0000-0000-0000-00000000000b', 'iuran|eo-1|mo-budi', 'x', 'x', now() - interval '3 days', 0);
  update public.dues set reminded_at = now() where event_id = 'eo-1' and member_id = 'mo-budi';
  return (select title || ' | ' || regexp_replace(body, 'Latihan rutin [A-Z][a-z]+, \d+ [A-Z][a-z]+ \d{4}', '{sesi}')
            from public.push_queue where title <> 'x');
end $$;
select public._oko('kalimat: ' || label, public._kalimat(telat::interval, ke) = harap)
from (values
  ('belum main A', '-1 day', 0, 'Mau main? Iurannya dulu, ya 🏸 | Dari PB Oto: Rp30.000 untuk {sesi}. Batas bayarnya sebelum main.'),
  ('belum main B', '-1 minute', 1, 'Budi, iurannya sudah belum? 🙌 | Dari PB Oto: Rp30.000 untuk {sesi}. Bayar sekarang, mainnya jadi tenang.'),
  ('baru mulai A', '0', 2, 'Oh iya, iurannya belum! 👀 | Dari PB Oto: Rp30.000 untuk {sesi}. Sebentar saja, kok.'),
  ('baru mulai B', '0', 1, 'Budi, ada yang lupa dibayar 🏸 | Dari PB Oto: iuran Rp30.000 untuk {sesi}.'),
  ('telat 1 hari A', '1 day', 0, 'Oh iya, iurannya belum! 👀 | Dari PB Oto: Rp30.000 untuk {sesi}, telat 1 hari. Sebentar saja, kok.'),
  ('telat 2 hari B', '2 days', 1, 'Budi, ada yang lupa dibayar 🏸 | Dari PB Oto: iuran Rp30.000 untuk {sesi}, telat 2 hari.'),
  ('telat 3 hari A', '3 days', 0, 'Sesinya sudah, bayarnya belum 😅 | Dari PB Oto: Rp30.000 untuk {sesi}, telat 3 hari. Yuk, dibereskan.'),
  ('telat 6 hari B', '6 days', 3, 'Budi, sudah telat 6 hari, lho ⏰ | Dari PB Oto: Rp30.000 untuk {sesi} belum dibayar.'),
  ('telat 7 hari A', '7 days', 2, 'TELAT 7 HARI, Budi 😮 | Dari PB Oto: Rp30.000 untuk {sesi} belum dibayar. Yuk, bereskan hari ini.'),
  ('telat 13 hari B', '13 days', 1, 'Seminggu lewat, iurannya mana? 😟 | Dari PB Oto: Rp30.000 untuk {sesi}, telat 13 hari. Masih ditunggu pengurus.'),
  ('telat 14 hari A', '14 days', 0, 'IURAN BELUM DIBAYAR ❗ | Dari PB Oto: Rp30.000 untuk {sesi}, telat 14 hari. Mohon dibayar hari ini.'),
  ('telat 29 hari B', '29 days', 1, 'Telat 29 hari, Budi. Kami menunggu 😔 | Dari PB Oto: Rp30.000 untuk {sesi}. Kalau ada kendala, kabari pengurus, ya.'),
  ('telat 30 hari A', '30 days', 0, 'Budi, iuranmu sampai beku 🧊 | Dari PB Oto: Rp30.000 untuk {sesi}, telat 30 hari. Yuk, cairkan hari ini.'),
  ('telat 45 hari B', '45 days', 1, 'TELAT 45 HARI. Kabari pengurus, ya 🙏 | Dari PB Oto: Rp30.000 untuk {sesi} belum dibayar.')
) v(label, telat, ke, harap);

-- ---------------- Lewat 30 hari: paling sering seminggu sekali ----------------
-- Jarak ke pengingat berikutnya, dalam hari, untuk sesi yang selesai sekian lama.
create function public._jarak(selesai interval, tiap integer, bukti text default null) returns integer language plpgsql as $$
begin
  perform public._awal();
  update public.session_events set start_at = now() - selesai - interval '2 hours' where id = 'eo-1';
  update public.dues set remind_next_at = now() - interval '1 minute', remind_every_days = tiap, proof_status = bukti
   where event_id = 'eo-1' and member_id = 'mo-budi';
  perform public.run_due_reminders();
  return round(extract(epoch from public._jadwal() - now()) / 86400);
end $$;
select public._oko('29 hari, tiap hari: tetap tiap hari', public._jarak('29 days 23 hours', 1) = 1 and public._antre() = 1);
select public._oko('30 hari, tiap hari: jadi seminggu', public._jarak('30 days', 1) = 7 and public._antre() = 1);
select public._oko('30 hari, tiap 3 hari: jadi seminggu', public._jarak('30 days', 3) = 7 and public._antre() = 1);
select public._oko('60 hari, tiap minggu: tetap seminggu', public._jarak('60 days', 7) = 7 and public._antre() = 1);
select public._oko('60 hari: pilihan pengurus tidak diubah',
  (select remind_every_days from public.dues where event_id = 'eo-1' and member_id = 'mo-budi') = 7);
select public._oko('60 hari, sekali: terkirim, lalu jadwalnya kosong', public._jarak('60 days', null) is null and public._antre() = 1);
select public._oko('60 hari, bukti sedang dicek: hanya digeser sehari', public._jarak('60 days', 1, 'menunggu') = 1 and public._antre() = 0);

-- ---------------- HP dan isi pesan ----------------
select public._awal();
update public.session_events set start_at = now() - interval '26 hours' where id = 'eo-1';
delete from public.push_devices;
set role authenticated;
set request.jwt.claim.sub = '77777777-0000-0000-0000-00000000000b';
select public.register_push_device(p_fid => 'fid-oto-hp-lama-00000', p_platform => 'android');
select public.register_push_device('fid-oto-hp-baru-00000', 'android');
select public.register_push_device('fid-oto-hp-baru-00000', 'android', true);
select public.register_push_device('fid-oto-iphone-000000', 'ios', true);
reset role;
select public._oko('hanya HP Android dengan app baru yang ditandai mascot',
  (select array_agg(fid) from public.push_devices where mascot) = array['fid-oto-hp-baru-00000']);
select public._oko('hanya ada satu register_push_device',
  (select count(*) from pg_proc where proname = 'register_push_device') = 1);

insert into public.dues (event_id, member_id, amount) values
  ('eo-2', 'mo-budi', 30000), ('ed-1', 'md-budi', 30000), ('ed-besok', 'md-budi', 30000);
select public._awal();
create function public._ambil(k text) returns jsonb language sql as $$
  select public.claim_push(id) from public.push_queue where kind = k and claimed_at is null order by created_at desc limit 1
$$;
-- Tanggal sesinya, pukul 00.00 WIB.
create function public._sejak(e text) returns text language sql as $$
  select floor(extract(epoch from date_trunc('day', start_at, 'Asia/Jakarta')) * 1000)::bigint::text
    from public.session_events where id = e
$$;
update public.dues set reminded_at = now() where event_id = 'eo-1' and member_id = 'mo-budi';
select public._ambil('iuran') as isi \gset
select public._oko('pengingat: unpaid_since dari batas bayar terlama di semua PB',
  (:'isi')::jsonb ->> 'unpaid_since' = public._sejak('ed-1') and (:'isi')::jsonb ->> 'kind' = 'iuran');
select public._oko('pengingat: versi lama mengirim ke semua HP', jsonb_array_length((:'isi')::jsonb -> 'fids') = 3);
select public._oko('pengingat: versi baru tahu HP mana yang mascot',
  (select count(*) filter (where (d ->> 'mascot')::boolean) = 1 and count(*) = 3
     from jsonb_array_elements((:'isi')::jsonb -> 'devices') d));
select public._oko('unpaid_since ikut tersimpan',
  (select unpaid_since from public.push_queue) = public.due_unpaid_since('77777777-0000-0000-0000-00000000000b'));

-- ---------------- Pesan diam ----------------
update public.dues set paid = true where event_id = 'eo-1' and member_id = 'mo-budi';
select public._oko('lunas tapi bukan yang telat paling lama: ikon tidak berubah, tidak ada pesan', public._antre('iuran_ubah') = 0);
update public.dues set paid = true where event_id = 'ed-besok';
select public._oko('sesi yang belum main lunas: tidak ada pesan', public._antre('iuran_ubah') = 0);
update public.dues set proof_status = 'menunggu' where event_id = 'ed-1';
select public._oko('bukti yang telat paling lama dikirim: satu pesan diam', public._antre('iuran_ubah') = 1);
update public.dues set paid = true, proof_status = 'disetujui' where event_id = 'ed-1';
select public._oko('bukti disetujui: tidak ada pesan lagi', public._antre('iuran_ubah') = 1);
update public.dues set amount = 0 where event_id = 'eo-2';
select public._oko('beres berurutan: menumpang pesan yang belum diambil', public._antre('iuran_ubah') = 1);
select public._ambil('iuran_ubah') as isi \gset
select public._oko('pesan diam: tanpa teks, tanpa tagihan tersisa',
  (:'isi')::jsonb ->> 'title' = '' and (:'isi')::jsonb ->> 'body' = '' and (:'isi')::jsonb ->> 'unpaid_since' = ''
  and (:'isi')::jsonb ->> 'topic' = 'iuran|ed-1|md-budi');
select public._oko('pesan diam: versi lama tidak mengirim apa pun', (:'isi')::jsonb -> 'fids' = '[]'::jsonb);
select public._oko('pesan diam: hanya ke HP mascot',
  (:'isi')::jsonb -> 'devices' = '[{"fid": "fid-oto-hp-baru-00000", "mascot": true}]'::jsonb);
select public._oko('pesan diam tidak dihitung sebagai pengingat',
  public.reminders_sent('77777777-0000-0000-0000-00000000000b', 'iuran|ed-1|md-budi') = 0);

-- Beberapa iuran beres dalam satu simpan.
create function public._siap() returns void language plpgsql as $$
begin
  perform public._awal();
  update public.dues set reminded_at = now() where event_id = 'eo-1' and member_id = 'mo-budi';
end $$;
select public._siap();
update public.dues set paid = true where member_id in ('mo-budi', 'md-budi');
select public._oko('satu simpan untuk banyak iuran: satu pesan', public._antre('iuran_ubah') = 1);
select public._siap();
delete from public.dues where event_id = 'ed-1';
select public._oko('iuran yang telat paling lama dihapus: satu pesan', public._antre('iuran_ubah') = 1);
select public._oko('dan ikonnya pindah ke yang telat berikutnya', public._ambil('iuran_ubah') ->> 'unpaid_since' = public._sejak('eo-2'));

select public._awal();
update public.dues set paid = true where event_id = 'eo-2';
select public._oko('belum pernah diingatkan: tidak ada pesan', public._antre('iuran_ubah') = 0);
select public._siap();
update public.push_queue set created_at = now() - interval '61 days';
update public.dues set paid = true where event_id = 'eo-2';
select public._oko('pengingat lebih dari 60 hari lalu: tidak ada pesan', public._antre('iuran_ubah') = 0);
select public._siap();
update public.push_devices set mascot = false;
update public.dues set paid = true where event_id = 'eo-2';
select public._oko('tanpa HP mascot: tidak ada pesan', public._antre('iuran_ubah') = 0);
update public.push_devices set mascot = true where fid = 'fid-oto-hp-baru-00000';

-- Pengirim rusak: pembayaran tetap tersimpan.
select public._siap();
alter function net.http_post(text, jsonb, jsonb, jsonb, int) rename to http_post_rusak;
set client_min_messages = error;
update public.dues set paid = true where event_id = 'eo-2';
reset client_min_messages;
alter function net.http_post_rusak(text, jsonb, jsonb, jsonb, int) rename to http_post;
select public._oko('pengiriman rusak tidak menggagalkan pembayaran',
  (select paid from public.dues where event_id = 'eo-2') and public._antre('iuran_ubah') = 0);

-- PB dihapus: membernya ikut hilang, tetapi ikonnya tetap diperbarui.
select public._siap();
delete from public.pbs where id = 'pb-oto';
select public._oko('PB dihapus: satu pesan diam, tagihannya hilang',
  public._antre('iuran_ubah') = 1 and public._ambil('iuran_ubah') ->> 'unpaid_since' = '');

-- Dibersihkan supaya tes lain bisa dijalankan di database yang sama.
delete from auth.users where id::text like '77777777-%';
delete from public.pbs where id = 'pb-dua';
truncate net._panggilan;

select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil_oto order by no;
select count(*) filter (where ok) as lolos, count(*) filter (where not ok) as gagal from public._hasil_oto;
