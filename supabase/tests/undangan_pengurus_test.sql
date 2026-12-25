-- Uji undangan pengurus lewat app.
-- Jalankan setelah tiruan, semua migrasi, dan seed.sql. Jangan dijalankan di
-- project Supabase sungguhan: tes ini membuat dan menghapus pengguna palsu.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_undang (no serial, label text, ok boolean);
create function public._oku(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_undang (label, ok) values (label, coalesce(ok, false)) $$;

-- Akun dan nomor WhatsApp nomor sekian.
create function public._u(n integer) returns uuid language sql immutable as $$
  select ('eeeeeeee-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid
$$;
create function public._wa(n integer) returns text language sql immutable as $$
  select '62811200' || lpad(n::text, 4, '0')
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

-- Mengundang dan menjawab, seperti yang dipanggil app.
create function public._undang(n integer, pb text, member text) returns text
language sql as $$
  select public._sebagai(n, format('select public.invite_manager(%L, %L)', pb, member))
$$;
create function public._jawab(n integer, pb text, terima boolean) returns text
language sql as $$
  select public._sebagai(n, format('select public.answer_manager_invite(%L, %L)', pb, terima))
$$;

-- Pengurus sebuah PB selain pemiliknya: "nama status", urut nama. Undangan
-- yang ditolak ditulis "menolak".
create function public._pengurus(pb text) returns text language sql as $$
  select coalesce(string_agg(
      name || ' ' || case when status = 'diundang' and answered_at is not null then 'menolak' else status end,
      ', ' order by name), '-')
    from public.pb_managers where pb_id = pb and role = 'pengurus'
$$;
-- Notifikasi HP untuk satu akun: "topik: judul", dari yang pertama.
create function public._kabar(n integer) returns text language sql as $$
  select coalesce(string_agg(topic || ': ' || title, ', ' order by created_at), '-')
    from public.push_queue where user_id = public._u(n)
$$;

-- ---------------------------------------------------------------------------
-- Data
-- ---------------------------------------------------------------------------
-- 1 pemilik PB Plus, 2 pengurus aktifnya, 3 dan 4 member berakun (4 tanpa
-- nomor), 5 orang luar, 6 member PB lain, 7 pemilik PB Gratis.
insert into auth.users (id, email, raw_user_meta_data)
select public._u(n), 'undang' || n || '@contoh.id', jsonb_build_object('name', nama)
  from (values (1, 'Pak Hendra'), (2, 'Wawan Pengurus'), (3, 'Sari Dewi'),
    (4, 'Dimas Pratama'), (5, 'Orang Luar'), (6, 'Member Lain'), (7, 'Bu Rina')) v(n, nama);
insert into public.push_devices (fid, user_id, platform)
select 'hp-uji-undangan-' || lpad(n::text, 8, '0'), public._u(n), 'android' from generate_series(1, 7) n;

insert into public.pbs (id, owner_id, name, venue, district, area, quota, min_level,
    max_level, member_types, fee_per_session, manager_name, manager_whatsapp, plan_until)
select id, public._u(pemilik), nama, 'GOR Uji', 'Gubeng', 'Surabaya Timur', 60, 'f', 'c',
    '{tetap,insidental}', 30000, nama_pemilik, public._wa(pemilik), paket
  from (values
    ('pu-plus', 1, 'PB Plus Uji', 'Pak Hendra', now() + interval '90 days'),
    ('pu-gratis', 7, 'PB Gratis Uji', 'Bu Rina', null)
  ) v(id, pemilik, nama, nama_pemilik, paket);
insert into public.members (id, pb_id, user_id, name, type, whatsapp)
select id, pb, case when akun is not null then public._u(akun) end, nama, jenis, wa
  from (values
    ('mu-3', 'pu-plus', 3, 'Sari Dewi', 'tetap', public._wa(3)),
    ('mu-4', 'pu-plus', 4, 'Dimas Pratama', 'insidental', null),
    ('mu-x', 'pu-plus', null, 'Tanpa Akun', 'tetap', '628999999999'),
    ('mu-6', 'pu-gratis', 6, 'Member Lain', 'tetap', public._wa(6))
  ) v(id, pb, akun, nama, jenis, wa);
insert into public.pb_managers (pb_id, user_id, role, status, name, whatsapp)
values ('pu-plus', public._u(2), 'pengurus', 'aktif', 'Wawan Pengurus', public._wa(2));

-- ---------------------------------------------------------------------------
-- Mengundang
-- ---------------------------------------------------------------------------

-- Nomor baris di tabel berubah tiap barisnya disentuh. App keduanya mendengar
-- perubahan di members, jadi itulah yang harus tersentuh.
create table public._sentuh (kapan text, letak text);
create function public._catat(kapan text) returns void language sql as $$
  insert into public._sentuh select kapan, ctid::text from public.members where id = 'mu-3'
$$;
create function public._tersentuh(a text, b text) returns boolean language sql as $$
  select (select letak from public._sentuh where kapan = a)
      <> (select letak from public._sentuh where kapan = b)
$$;

select public._catat('awal');
create table public._id_undangan as
  select public._undang(1, 'pu-plus', 'mu-3') as pertama;
select public._oku('pemilik mengundang member yang punya akun',
  (select pertama from public._id_undangan)
    = (select id::text from public.pb_managers where pb_id = 'pu-plus' and user_id = public._u(3)));
select public._oku('undangannya menunggu jawaban, lengkap dengan nama dan nomornya',
  (select array[role, status, name, whatsapp] from public.pb_managers
    where pb_id = 'pu-plus' and user_id = public._u(3))
  = array['pengurus', 'diundang', 'Sari Dewi', public._wa(3)]);
select public._catat('diundang');
select public._oku('app yang diundang diberi tahu lewat Realtime', public._tersentuh('awal', 'diundang'));
select public._oku('yang diundang bisa membaca undangannya sendiri',
  public._sebagai(3, $$select string_agg(m.pb_id || ' ' || p.name || ' ' || p.manager_name, ',')
    from public.pb_managers m join public.pbs p on p.id = m.pb_id
   where m.user_id = auth.uid() and m.status = 'diundang'$$) = 'pu-plus PB Plus Uji Pak Hendra');
select public._oku('orang luar tidak melihat undangan itu',
  public._sebagai(5, $$select count(*) from public.pb_managers where pb_id = 'pu-plus'$$) = '0');
select public._oku('member lain hanya melihat pengurus yang sudah aktif',
  public._sebagai(4, $$select string_agg(name, ', ' order by name) from public.pb_managers where pb_id = 'pu-plus'$$)
    = 'Pak Hendra, Wawan Pengurus');
select public._oku('pemilik dan pengurus melihat undangannya',
  public._sebagai(1, $$select count(*) from public.pb_managers where pb_id = 'pu-plus'$$) = '3'
  and public._sebagai(2, $$select count(*) from public.pb_managers where pb_id = 'pu-plus'$$) = '3');
select public._oku('yang diundang belum bisa mengurus PB',
  public._sebagai(3, $$select public.is_pb_manager('pu-plus')$$) = 'false');

select public._oku('notifikasinya masuk ke HP yang diundang',
  public._kabar(3) = 'undangan|pu-plus: Kamu diajak jadi pengurus 🏸'
  and exists (select 1 from net._panggilan p join public.push_queue q on p.body ->> 'id' = q.id::text
               where q.user_id = public._u(3)));
select public._oku('isi notifikasinya menyebut siapa yang mengajak',
  (select body from public.push_queue where user_id = public._u(3))
    = 'Pak Hendra mengajakmu ikut mengurus PB Plus Uji. Buka app untuk menjawab.');
select public._oku('pemilik dan pengurus lain tidak ikut dikabari',
  public._kabar(1) = '-' and public._kabar(2) = '-');

select public._oku('mengundang dua kali tidak membuat undangan dobel',
  public._undang(1, 'pu-plus', 'mu-3') = (select pertama from public._id_undangan)
  and public._pengurus('pu-plus') = 'Sari Dewi diundang, Wawan Pengurus aktif'
  and (select count(*) from public.push_queue where user_id = public._u(3)) = 1);

-- ---------------------------------------------------------------------------
-- Yang tidak boleh
-- ---------------------------------------------------------------------------

select public._oku('pengurus yang bukan pemilik tidak bisa mengundang',
  public._undang(2, 'pu-plus', 'mu-4') = 'galat: Hanya pemilik PB yang bisa mengundang pengurus.');
select public._oku('member dan orang luar juga tidak bisa',
  public._undang(4, 'pu-plus', 'mu-4') like 'galat: Hanya pemilik%'
  and public._undang(5, 'pu-plus', 'mu-4') like 'galat: Hanya pemilik%');
select public._oku('member tanpa akun tidak bisa diundang',
  public._undang(1, 'pu-plus', 'mu-x') = 'galat: Member ini belum punya akun YukBadmin.');
select public._oku('member PB lain dan member yang tidak ada ditolak',
  public._undang(1, 'pu-plus', 'mu-6') = 'galat: Member ini sudah tidak ada di PB-mu.'
  and public._undang(1, 'pu-plus', 'mu-tidak-ada') = 'galat: Member ini sudah tidak ada di PB-mu.');
select public._oku('yang sudah jadi pengurus tidak diundang lagi',
  public._undang(1, 'pu-plus', (select id from public.members where pb_id = 'pu-plus' and user_id = public._u(2)))
    = 'galat: Wawan Pengurus sudah jadi pengurus.'
  and public._undang(1, 'pu-plus', (select id from public.members where pb_id = 'pu-plus' and user_id = public._u(1)))
    = 'galat: Pak Hendra sudah jadi pengurus.');
select public._oku('PB Gratis diarahkan ke PB Plus',
  public._undang(7, 'pu-gratis', 'mu-6') like 'galat: PB Gratis hanya punya 1 pengurus.%');
select public._oku('undangan tidak bisa ditulis langsung ke tabelnya',
  public._sebagai(1, $$insert into public.pb_managers (pb_id, name) values ('pu-plus', 'Titipan')$$)
    like 'galat: %row-level security%'
  and public._sebagai(2, $$insert into public.pb_managers (pb_id, name) values ('pu-plus', 'Titipan')$$)
    like 'galat: %row-level security%');
select public._oku('status undangan tidak bisa dinaikkan sendiri',
  public._sebagai(3, $$update public.pb_managers set status = 'aktif' where user_id = auth.uid()$$) is null
  and public._pengurus('pu-plus') = 'Sari Dewi diundang, Wawan Pengurus aktif');
select public._oku('semua yang ditolak tidak mengubah apa pun',
  public._pengurus('pu-plus') = 'Sari Dewi diundang, Wawan Pengurus aktif'
  and public._pengurus('pu-gratis') = '-');

-- ---------------------------------------------------------------------------
-- Membatalkan
-- ---------------------------------------------------------------------------

select public._sebagai(2, $$delete from public.pb_managers where user_id <> auth.uid()$$);
select public._oku('pengurus lain tidak bisa membatalkan undangan',
  public._pengurus('pu-plus') = 'Sari Dewi diundang, Wawan Pengurus aktif');
select public._sebagai(1, format('delete from public.pb_managers where id = %L',
  (select pertama from public._id_undangan)));
select public._catat('dibatalkan');
select public._oku('pemilik membatalkan undangan, dan app yang diundang diberi tahu',
  public._pengurus('pu-plus') = 'Wawan Pengurus aktif' and public._tersentuh('diundang', 'dibatalkan'));
select public._oku('undangan yang dibatalkan tidak bisa diterima',
  public._jawab(3, 'pu-plus', true) = 'galat: Undangan ini sudah tidak berlaku.'
  and public._pengurus('pu-plus') = 'Wawan Pengurus aktif');
select public._undang(1, 'pu-plus', 'mu-3');
select public._oku('diundang lagi di hari yang sama: masuk, tanpa notifikasi HP kedua',
  public._pengurus('pu-plus') = 'Sari Dewi diundang, Wawan Pengurus aktif'
  and (select count(*) from public.push_queue where user_id = public._u(3)) = 1);
update public.push_queue set created_at = now() - interval '2 days' where user_id = public._u(3);
select public._sebagai(1, $$delete from public.pb_managers where user_id = '$$ || public._u(3) || $$'$$);
select public._undang(1, 'pu-plus', 'mu-3');
select public._oku('besoknya diundang lagi: notifikasi HP masuk lagi',
  (select count(*) from public.push_queue where user_id = public._u(3)) = 2);

-- ---------------------------------------------------------------------------
-- Menjawab
-- ---------------------------------------------------------------------------

select public._oku('orang lain tidak bisa menerima undangan milik Sari',
  public._jawab(4, 'pu-plus', true) = 'galat: Undangan ini sudah tidak berlaku.'
  and public._jawab(5, 'pu-plus', true) = 'galat: Undangan ini sudah tidak berlaku.'
  and public._pengurus('pu-plus') = 'Sari Dewi diundang, Wawan Pengurus aktif');
select public._catat('sebelum terima');
select public._oku('menerima undangan', coalesce(public._jawab(3, 'pu-plus', true), '') = '');
select public._catat('diterima');
select public._oku('Sari jadi pengurus dan bisa mengurus PB',
  public._pengurus('pu-plus') = 'Sari Dewi aktif, Wawan Pengurus aktif'
  and public._sebagai(3, $$select public.is_pb_manager('pu-plus')$$) = 'true'
  and public._sebagai(3, $$select public.is_pb_owner('pu-plus')$$) = 'false');
select public._oku('app pemilik diberi tahu lewat Realtime', public._tersentuh('sebelum terima', 'diterima'));
select public._oku('waktu menjawabnya tercatat',
  (select answered_at > now() - interval '1 minute' from public.pb_managers
    where pb_id = 'pu-plus' and user_id = public._u(3)));
select public._oku('tetap satu catatan member',
  (select array_agg(id || ' ' || type) from public.members where pb_id = 'pu-plus' and user_id = public._u(3))
    = array['mu-3 tetap']);
select public._oku('pemilik dikabari undangannya diterima',
  public._kabar(1) = format('jawaban|pu-plus|%s: Sari Dewi sekarang pengurus 🎉', public._u(3))
  and (select body from public.push_queue where user_id = public._u(1))
    = 'Sekarang kalian mengurus PB Plus Uji bersama.');
select public._oku('menekan Terima dua kali tidak apa-apa',
  coalesce(public._jawab(3, 'pu-plus', true), '') = ''
  and (select count(*) from public.push_queue where user_id = public._u(1)) = 1);
select public._oku('undangan yang sudah diterima tidak bisa ditolak belakangan',
  public._jawab(3, 'pu-plus', false) = 'galat: Undangan ini sudah tidak berlaku.'
  and public._pengurus('pu-plus') = 'Sari Dewi aktif, Wawan Pengurus aktif');

select public._undang(1, 'pu-plus', 'mu-4');
select public._oku('calon pemilik: yang diundang didahulukan dari member lain walau tanpa nomor',
  (select string_agg(name || ' ' || role, ', ' order by place) from public.pb_successors('pu-plus', public._u(1))
    where user_id = public._u(4)) = 'Dimas Pratama pengurus');
select public._oku('menolak undangan', coalesce(public._jawab(4, 'pu-plus', false), '') = '');
select public._oku('pemilik melihat undangannya ditolak, Dimas tetap member biasa',
  public._pengurus('pu-plus') = 'Dimas Pratama menolak, Sari Dewi aktif, Wawan Pengurus aktif'
  and public._sebagai(4, $$select public.is_pb_manager('pu-plus')$$) = 'false'
  and exists (select 1 from public.members where id = 'mu-4' and archived_at is null));
select public._oku('pemilik dikabari undangannya ditolak',
  (select title || ' ' || body from public.push_queue where user_id = public._u(1) and topic like '%' || public._u(4))
    = 'Dimas Pratama belum bisa jadi pengurus Kamu bisa mengajak member lain di PB Plus Uji.');
select public._oku('yang sudah ditolak tidak bisa diterima belakangan',
  public._jawab(4, 'pu-plus', true) = 'galat: Undangan ini sudah tidak berlaku.');
select public._oku('calon pemilik: yang menolak kembali ke urutan member biasa',
  (select role from public.pb_successors('pu-plus', public._u(1)) where user_id = public._u(4)) = 'insidental');

select public._oku('menekan Tolak dua kali tidak apa-apa',
  coalesce(public._jawab(4, 'pu-plus', false), '') = ''
  and (select count(*) from public.push_queue where user_id = public._u(1)) = 2);
update public.pb_managers set created_at = now() - interval '3 days' where user_id = public._u(4);
select public._undang(1, 'pu-plus', 'mu-4');
select public._oku('yang menolak bisa diajak lagi, dengan waktu yang baru',
  public._pengurus('pu-plus') = 'Dimas Pratama diundang, Sari Dewi aktif, Wawan Pengurus aktif'
  and (select created_at > now() - interval '1 minute' from public.pb_managers where user_id = public._u(4)));
select public._jawab(4, 'pu-plus', false);

select public._sebagai(3, $$delete from public.pb_managers where pb_id = 'pu-plus' and user_id = auth.uid()$$);
select public._oku('pengurus bisa berhenti sendiri dan tetap jadi member',
  public._pengurus('pu-plus') = 'Dimas Pratama menolak, Wawan Pengurus aktif'
  and exists (select 1 from public.members where id = 'mu-3' and archived_at is null and user_id = public._u(3)));

-- ---------------------------------------------------------------------------
-- Member yang keluar, akun yang dihapus
-- ---------------------------------------------------------------------------

insert into public.session_events (id, pb_id, title, start_at, duration_minutes, venue)
values ('eu-1', 'pu-plus', 'Latihan', now() - interval '9 days', 120, 'GOR Uji');
insert into public.dues (event_id, member_id, amount, paid, paid_at) values ('eu-1', 'mu-4', 30000, true, now());
select public._undang(1, 'pu-plus', 'mu-3');
select public._undang(1, 'pu-plus', 'mu-4');
select public._sebagai(1, $$delete from public.members where id in ('mu-3', 'mu-4')$$);
select public._oku('member yang dikeluarkan tidak bisa lagi menerima undangannya',
  (select archived_at is not null from public.members where id = 'mu-4')
  and not exists (select 1 from public.members where id = 'mu-3')
  and public._pengurus('pu-plus') = 'Wawan Pengurus aktif'
  and public._jawab(3, 'pu-plus', true) = 'galat: Undangan ini sudah tidak berlaku.');
select public._sebagai(1, format('delete from public.members where pb_id = %L and user_id = %L', 'pu-plus', public._u(2)));
select public._oku('pengurus yang sudah aktif tetap pengurus', public._pengurus('pu-plus') = 'Wawan Pengurus aktif');

insert into public.members (id, pb_id, user_id, name, type, whatsapp)
values ('mu-3b', 'pu-plus', public._u(3), 'Sari Dewi', 'tetap', public._wa(3)),
       ('mu-6b', 'pu-plus', public._u(6), 'Member Lain', 'tetap', public._wa(6));
insert into public.pb_managers (pb_id, name, whatsapp) values ('pu-plus', 'Bu Sari', public._wa(3));
select public._oku('undangan lama lewat nomor diganti, bukan dobel',
  public._undang(1, 'pu-plus', 'mu-3b') not like 'galat%'
  and public._pengurus('pu-plus') = 'Sari Dewi diundang, Wawan Pengurus aktif');
-- PB Plus muat 5 pengurus. Yang menolak tidak memakan tempat.
insert into auth.users (id, email, raw_user_meta_data)
select public._u(n), 'undang' || n || '@contoh.id', jsonb_build_object('name', 'Rekan ' || n) from generate_series(11, 13) n;
insert into public.members (id, pb_id, user_id, name, type)
select 'mu-' || n, 'pu-plus', public._u(n), 'Rekan ' || n, 'tetap' from generate_series(11, 13) n;
select public._undang(1, 'pu-plus', 'mu-' || n) from generate_series(11, 12) n;
select public._oku('PB Plus yang sudah penuh menolak undangan berikutnya',
  public._undang(1, 'pu-plus', 'mu-13') = 'galat: PB Plus bisa punya sampai 5 pengurus.');
select public._jawab(11, 'pu-plus', false);
select public._oku('tempat yang menolak bisa dipakai orang lain',
  public._undang(1, 'pu-plus', 'mu-13') not like 'galat%'
  and public._pengurus('pu-plus') = 'Rekan 12 diundang, Rekan 13 diundang, Sari Dewi diundang, Wawan Pengurus aktif');
select public._sebagai(1, $$delete from public.pb_managers where name like 'Rekan%'$$);

select public._undang(1, 'pu-plus', 'mu-6b');
select public._sebagai(6, 'select public.delete_my_account()');
select public._oku('akun yang dihapus ikut membawa undangannya',
  not exists (select 1 from auth.users where id = public._u(6))
  and public._pengurus('pu-plus') = 'Sari Dewi diundang, Wawan Pengurus aktif');
delete from public.pb_managers where user_id = public._u(2);
select public._sebagai(1, 'select public.delete_my_account()');
select public._oku('pemilik menghapus akunnya: PB diteruskan ke yang sedang diundang',
  (select owner_id from public.pbs where id = 'pu-plus') = public._u(3)
  and (select array_agg(name || ' ' || role || ' ' || status) from public.pb_managers where pb_id = 'pu-plus')
    = array['Sari Dewi pemilik aktif']);

-- ---------------------------------------------------------------------------
-- HP tanpa notifikasi, dan tamu
-- ---------------------------------------------------------------------------

update public.pbs set plan_until = now() + interval '30 days' where id = 'pu-gratis';
insert into public.members (id, pb_id, user_id, name, type) values ('mu-5', 'pu-gratis', public._u(5), 'Orang Luar', 'tetap');
delete from public.push_devices;
delete from public.push_queue;
select public._oku('tanpa alamat HP undangannya tetap masuk',
  public._undang(7, 'pu-gratis', 'mu-5') not like 'galat%' and public._pengurus('pu-gratis') = 'Orang Luar diundang'
  and not exists (select 1 from public.push_queue));
select public._oku('tamu tidak bisa memanggilnya',
  not has_function_privilege('anon', 'public.invite_manager(text, text)', 'execute')
  and not has_function_privilege('anon', 'public.answer_manager_invite(text, boolean)', 'execute'));

-- Pemilik baru yang belum mengisi nomornya belum disebut namanya.
insert into public.push_devices (fid, user_id, platform)
values ('hp-uji-undangan-baru', public._u(4), 'android');
insert into public.members (id, pb_id, user_id, name, type) values ('mu-4b', 'pu-plus', public._u(4), 'Dimas Pratama', 'tetap');
select public._undang(3, 'pu-plus', 'mu-4b');
select public._oku('nama pemilik baru belum disebut sebelum dia mengisi nomornya',
  (select body from public.push_queue where user_id = public._u(4))
    = 'Pemilik mengajakmu ikut mengurus PB Plus Uji. Buka app untuk menjawab.');

select public._jawab(4, 'pu-plus', false);
create table public._pengurus_sebelum as select * from public.pb_managers;
\ir ../migrations/20261225100000_undangan_pengurus.sql
select public._oku('migrasi aman dijalankan ulang',
  not exists (select * from public._pengurus_sebelum except select * from public.pb_managers)
  and public._undang(3, 'pu-plus', 'mu-4b') not like 'galat%');

select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil_undang order by no;
select count(*) filter (where ok) as lolos, count(*) filter (where not ok) as gagal from public._hasil_undang;
