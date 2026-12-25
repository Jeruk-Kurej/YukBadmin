-- Uji hapus akun dan PB yang berpindah pemilik.
-- Jalankan setelah tiruan, semua migrasi, dan seed.sql. Jangan dijalankan di
-- project Supabase sungguhan: tes ini membuat dan menghapus pengguna palsu.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_hapus (no serial, label text, ok boolean);
create function public._okh(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_hapus (label, ok) values (label, coalesce(ok, false)) $$;

-- Akun dan nomor WhatsApp nomor sekian.
create function public._u(n integer) returns uuid language sql immutable as $$
  select ('dddddddd-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid
$$;
create function public._wa(n integer) returns text language sql immutable as $$
  select '62811100' || lpad(n::text, 4, '0')
$$;

-- Menjalankan satu select sebagai pengguna app. Hasilnya nilai pertamanya,
-- atau pesan galatnya.
create function public._sebagai(n integer, perintah text) returns text
language plpgsql as $$
declare
  hasil text;
begin
  perform set_config('request.jwt.claim.sub', public._u(n)::text, true);
  set local role authenticated;
  begin
    execute perintah into hasil;
  exception when others then
    hasil := 'galat: ' || sqlerrm;
  end;
  reset role;
  perform set_config('request.jwt.claim.sub', '', true);
  return hasil;
end $$;

-- Isi semua tabel, untuk membandingkan sebelum dan sesudah.
create function public._potret() returns table (tabel text, kunci text, baris jsonb)
language plpgsql as $$
declare
  t text;
begin
  foreach t in array array[
    'pbs', 'pb_private', 'pb_managers', 'members', 'session_events', 'dues',
    'rsvps', 'attendance', 'shops', 'products', 'competitions', 'payments',
    'profiles', 'admins', 'saved_pbs', 'contacted_pbs', 'join_requests',
    'push_devices', 'articles'
  ] loop
    return query execute format($q$
      select %L::text,
             coalesce(j ->> 'id', (j ->> 'event_id') || '/' || (j ->> 'member_id'),
                      (j ->> 'user_id') || '/' || (j ->> 'pb_id'), j ->> 'pb_id',
                      j ->> 'order_id', j ->> 'fid', j ->> 'user_id'),
             j - 'updated_at'
        from (select to_jsonb(x) as j from public.%I x) s
    $q$, t, t);
  end loop;
end $$;

-- Tabel dan kolom di skema public yang masih memuat sebuah kata.
create function public._jejak(kata text) returns text language plpgsql as $$
declare
  c record;
  ada boolean;
  hasil text[] := '{}';
begin
  for c in
    select k.table_name, k.column_name
      from information_schema.columns k
      join information_schema.tables t using (table_schema, table_name)
     where k.table_schema = 'public' and t.table_type = 'BASE TABLE'
       and k.table_name !~ '^_' and k.table_name <> 'deleted_files'
  loop
    execute format('select exists (select 1 from public.%I where %I::text ilike %L)',
      c.table_name, c.column_name, '%' || kata || '%') into ada;
    if ada then
      hasil := hasil || (c.table_name || '.' || c.column_name);
    end if;
  end loop;
  return array_to_string(hasil, ', ');
end $$;

-- Uang yang jadi milik PB, hitungannya sama dengan SessionEvent.collected.
create function public._kas(pb text) returns bigint language sql as $$
  select coalesce(sum(case when d.paid then d.amount else d.received end), 0)
    from public.dues d join public.session_events e on e.id = d.event_id
   where e.pb_id = pb and (d.refund_status is null or d.refund_status = 'tidakKembali')
$$;

-- ---------------------------------------------------------------------------
-- Data
-- ---------------------------------------------------------------------------
-- 1 Paula: akun yang dihapus. Pemilik empat PB, member di dua PB lain.
-- 2 pengurus lain, 3 yang baru diundang jadi pengurus, 4 member tetap lama,
-- 5 member tetap baru, 6 member insidental paling lama, 7 pemilik PB lain,
-- 8 admin yang memasang lomba, 9 admin lain, 10 orang luar.
insert into auth.users (id, email, raw_user_meta_data)
select public._u(n), 'uji' || n || '@contoh.id', jsonb_build_object('name', nama)
  from (values (1, 'Paula Hapus'), (2, 'Wawan Pengurus'), (3, 'Undang Setia'),
    (4, 'Tetap Lama'), (5, 'Tetap Baru'), (6, 'Insidental Lama'), (7, 'Pemilik Lain'),
    (8, 'Admin Satu'), (9, 'Admin Dua'), (10, 'Orang Luar')) v(n, nama);
update public.profiles set avatar_url = 'https://contoh.id/profil-media/' || id || '/muka.jpg'
 where id in (public._u(1), public._u(2), public._u(4), public._u(5));
insert into public.admins (user_id) values (public._u(8)), (public._u(9));

insert into public.pbs (id, owner_id, name, venue, district, area, quota, min_level,
    max_level, member_types, fee_per_session, manager_name, manager_whatsapp, plan_until, dues_system)
select id, public._u(pemilik), nama, 'GOR Uji', 'Gubeng', 'Surabaya Timur', 60, 'f', 'c',
    '{tetap,insidental}', 30000, nama_pemilik, public._wa(pemilik), paket, aturan::jsonb
  from (values
    ('ph-wakil', 1, 'PB Wakil', 'Paula Hapus', now() + interval '90 days', '{"timing":"setelahTetap"}'),
    ('ph-undangan', 1, 'PB Undangan', 'Paula Hapus', now() + interval '90 days', '{}'),
    ('ph-member', 1, 'PB Member', 'Paula Hapus', null, '{}'),
    ('ph-sendiri', 1, 'PB Sendiri', 'Paula Hapus', null, '{}'),
    ('ph-lain', 7, 'PB Lain', 'Pemilik Lain', null, '{"timing":"sebelum","cancelHours":24}'),
    ('ph-mantan', 7, 'PB Mantan', 'Pemilik Lain', null, '{}'),
    ('ph-serah', 7, 'PB Serah', 'Pemilik Lain', now() + interval '30 days', '{}')
  ) v(id, pemilik, nama, nama_pemilik, paket, aturan);
insert into public.pb_private (pb_id, payment_info)
select id, 'BCA 1234567890 a.n. ' || manager_name from public.pbs where id like 'ph-%'
on conflict (pb_id) do update set payment_info = excluded.payment_info;

insert into public.members (id, pb_id, user_id, name, type, whatsapp, created_at)
select id, pb, case when akun is not null then public._u(akun) end, nama, jenis,
       case when akun is not null then public._wa(akun) end, sejak::timestamptz
  from (values
    ('mh-w4', 'ph-wakil', 4, 'Tetap Lama', 'tetap', '2025-02-01'),
    ('mh-w5', 'ph-wakil', 5, 'Tetap Baru', 'tetap', '2025-03-01'),
    ('mh-w6', 'ph-wakil', 6, 'Insidental Lama', 'insidental', '2025-01-01'),
    ('mh-wx', 'ph-wakil', null, 'Tanpa Akun', 'tetap', '2024-01-01'),
    ('mh-u3', 'ph-undangan', 3, 'Undang Setia', 'insidental', '2026-05-01'),
    ('mh-u4', 'ph-undangan', 4, 'Tetap Lama', 'tetap', '2025-02-01'),
    ('mh-m4', 'ph-member', 4, 'Tetap Lama', 'tetap', '2025-02-01'),
    ('mh-m5', 'ph-member', 5, 'Tetap Baru', 'tetap', '2025-03-01'),
    ('mh-m6', 'ph-member', 6, 'Insidental Lama', 'insidental', '2025-01-01'),
    ('mh-sx', 'ph-sendiri', null, 'Tanpa Akun', 'tetap', '2024-01-01'),
    ('mh-l1', 'ph-lain', 1, 'Paula Hapus', 'tetap', '2025-02-01'),
    ('mh-l4', 'ph-lain', 4, 'Tetap Lama', 'tetap', '2025-02-01'),
    ('mh-l5', 'ph-lain', 5, 'Tetap Baru', 'tetap', '2025-02-01'),
    ('mh-n1', 'ph-mantan', 1, 'Paula Hapus', 'tetap', '2025-02-01'),
    ('mh-s5', 'ph-serah', 5, 'Tetap Baru', 'insidental', '2025-02-01'),
    ('mh-s4', 'ph-serah', 4, 'Tetap Lama', 'tetap', '2025-02-01')
  ) v(id, pb, akun, nama, jenis, sejak);
-- PB Gratis yang penuh dan masa tenggangnya sudah habis.
insert into public.members (pb_id, name, type)
select 'ph-member', 'Anggota ' || n, 'tetap' from generate_series(1, 40) n;
update public.pbs set limit_since = now() - interval '200 days' where id = 'ph-member';
insert into public.pb_managers (pb_id, user_id, role, status, name, whatsapp) values
  ('ph-wakil', public._u(2), 'pengurus', 'aktif', 'Wawan Pengurus', public._wa(2)),
  ('ph-wakil', null, 'pengurus', 'diundang', 'Orang Belum Gabung', '628999999999'),
  ('ph-undangan', null, 'pengurus', 'diundang', 'Undang Setia', public._wa(3));

insert into public.session_events (id, pb_id, title, start_at, duration_minutes, venue, quota)
select 'eh-' || n, 'ph-lain', 'Latihan ' || n, now() - make_interval(days => 60 - n), 120, 'GOR Uji', null
  from generate_series(1, 8) n
union all
select 'eh-nanti', 'ph-lain', 'Latihan nanti', now() + interval '3 days', 120, 'GOR Uji', 1
union all
select 'eh-wakil', 'ph-wakil', 'Latihan wakil', now() - interval '9 days', 120, 'GOR Uji', null
union all
select 'eh-sendiri', 'ph-sendiri', 'Latihan sendiri', now() - interval '9 days', 120, 'GOR Uji', null
union all
select 'eh-mantan', 'ph-mantan', 'Latihan mantan', now() - interval '90 days', 120, 'GOR Uji', null;
update public.session_events set attendance_saved = true,
    usage = '{"mh-l1": {"matches": 2, "shuttles": 3}, "mh-l4": {"matches": 4, "shuttles": 5}}',
    matches = '[{"court": 1, "players": ["mh-l1", "mh-l4"], "shuttles": 2}]'
 where id = 'eh-1';
insert into public.attendance (event_id, member_id) values ('eh-1', 'mh-l1'), ('eh-1', 'mh-l4');

-- Iuran Paula di PB Lain, satu untuk setiap keadaan.
insert into public.dues (event_id, member_id, amount, paid, received, received_at, part_proofs,
    proof_path, proof_status, refund_status, refund_cancelled_at, refund_reason, refund_requested)
select e, 'mh-l1', 30000, lunas, masuk, case when masuk > 0 then now() - interval '2 days' end, sebagian,
       bukti, case when bukti is not null then 'disetujui' end, kembali,
       case when kembali is not null then now() - interval '20 days' end, alasan, coalesce(kembali = 'diajukan', false)
  from (values
    ('eh-1', true, 0, '{}'::text[], 'ph-lain/eh-1/' || public._u(1) || '/a.jpg', null, null),
    ('eh-2', false, 0, '{}', 'ph-lain/eh-2/' || public._u(7) || '/unggahan-pengurus.jpg', null, null),
    ('eh-3', false, 20000, array['ph-lain/eh-3/' || public._u(1) || '/b.jpg'], null, null, null),
    ('eh-4', true, 0, '{}', null, 'perlu', null),
    ('eh-5', true, 0, '{}', null, 'diajukan', 'Paula sakit'),
    ('eh-6', true, 0, '{}', null, 'selesai', null),
    ('eh-7', true, 0, '{}', null, 'tidakKembali', null),
    ('eh-8', true, 0, '{}', 'ph-lain/eh-8/' || public._u(7) || '/bersama.jpg', null, null)
  ) v(e, lunas, masuk, sebagian, bukti, kembali, alasan);
insert into public.dues (event_id, member_id, amount, paid, proof_path, proof_status) values
  ('eh-1', 'mh-l4', 30000, true, 'ph-lain/eh-1/' || public._u(4) || '/punya-lama.jpg', 'disetujui'),
  ('eh-2', 'mh-l4', 30000, false, null, null),
  ('eh-8', 'mh-l4', 30000, true, 'ph-lain/eh-8/' || public._u(7) || '/bersama.jpg', 'disetujui'),
  ('eh-wakil', 'mh-w4', 30000, true, 'ph-wakil/eh-wakil/' || public._u(1) || '/diunggahkan.jpg', 'disetujui'),
  ('eh-wakil', 'mh-w5', 30000, false, null, null),
  ('eh-sendiri', 'mh-sx', 30000, true, null, null),
  ('eh-mantan', 'mh-n1', 30000, true, null, null);
insert into public.dues (event_id, member_id, amount, paid)
select 'eh-wakil', id, 30000, true from public.members where pb_id = 'ph-wakil' and user_id = public._u(1);
-- Sesi mendatang berkuota satu: Paula ikut, Tetap Lama menunggu.
insert into public.rsvps (event_id, member_id, status) values ('eh-nanti', 'mh-l1', 'ikut');
insert into public.rsvps (event_id, member_id, status) values ('eh-nanti', 'mh-l4', 'tunggu');

-- Paula pernah jadi member PB Mantan, lalu dihapus pengurusnya. Nomor yang
-- sama di PB lain milik orang lain tidak boleh ikut tersentuh.
insert into public.join_requests (pb_id, user_id, name, whatsapp, status, member_id) values
  ('ph-mantan', public._u(1), 'Paula Hapus', public._wa(1), 'diterima', 'mh-n1'),
  ('ph-serah', public._u(1), 'Paula Hapus', public._wa(4), 'ditolak', null);
delete from public.members where id = 'mh-n1';
insert into public.members (id, pb_id, name, type, whatsapp, archived_at)
  values ('mh-arsip4', 'ph-serah', 'Tetap Lama', 'tetap', public._wa(4), now());

insert into public.shops (id, owner_id, name, whatsapp, address, district, hours, status, max_products) values
  ('toko-satu', public._u(1), 'Toko Paula', public._wa(1), 'Jalan Uji 1', 'Gubeng', '08.00-20.00', 'aktif', 5),
  ('toko-lain', public._u(7), 'Toko Lain', public._wa(7), 'Jalan Uji 2', 'Gubeng', '08.00-20.00', 'aktif', 5);
insert into public.products (id, shop_id, name, category, price) values
  ('produk-satu', 'toko-satu', 'Raket Paula', 'raket', 500000),
  ('produk-lain', 'toko-lain', 'Raket Lain', 'raket', 500000);
insert into public.competitions (id, title, organizer, city, venue, start_date, end_date,
    registration_deadline, categories, contact_whatsapp, status, created_by, poster_url) values
  ('lomba-satu', 'Lomba Paula', 'Paula Hapus', 'Surabaya', 'GOR Uji', current_date + 30, current_date + 31,
    current_date + 20, 'Ganda putra', public._wa(1), 'tayang', public._u(1),
    'https://contoh.id/storage/v1/object/public/lomba-media/' || public._u(1) || '/poster.jpg'),
  ('lomba-admin', 'Lomba Admin', 'YukBadmin', 'Surabaya', 'GOR Uji', current_date + 30, current_date + 31,
    current_date + 20, 'Ganda putra', '628123123123', 'tayang', public._u(8),
    'https://contoh.id/storage/v1/object/public/lomba-media/' || public._u(8) || '/poster.jpg');
insert into public.payments (order_id, kind, ref_id, amount, status, payer_id) values
  ('ORDER-UJI-1', 'pb_plus_bulan', 'ph-wakil', 49000, 'lunas', public._u(1)),
  ('ORDER-UJI-2', 'langganan_toko', 'toko-satu', 99000, 'menunggu', public._u(1));
insert into public.saved_pbs (user_id, pb_id) values (public._u(1), 'ph-lain'), (public._u(4), 'ph-lain');
insert into public.contacted_pbs (user_id, pb_id) values (public._u(1), 'ph-lain');
insert into public.push_devices (fid, user_id, platform)
select 'hp-uji-hapus-akun-000' || n, public._u(n), 'android' from generate_series(1, 7) n;
delete from public.push_queue;

create table public._harus_hilang (name text);
insert into public._harus_hilang values
  ('bukti-transfer:ph-lain/eh-1/' || public._u(1) || '/a.jpg'),
  ('bukti-transfer:ph-lain/eh-3/' || public._u(1) || '/b.jpg'),
  ('bukti-transfer:ph-lain/eh-2/' || public._u(7) || '/unggahan-pengurus.jpg'),
  ('bukti-transfer:ph-lain/eh-5/' || public._u(1) || '/tidak-terpakai.jpg'),
  ('bukti-transfer:ph-sendiri/eh-sendiri/' || public._u(1) || '/c.jpg'),
  ('pb-media:ph-sendiri/logo.jpg'),
  ('toko-media:toko-satu/raket.jpg'),
  ('profil-media:' || public._u(1) || '/muka.jpg'),
  ('lomba-media:' || public._u(1) || '/poster.jpg');
create table public._harus_ada (name text);
insert into public._harus_ada values
  ('bukti-transfer:ph-lain/eh-1/' || public._u(4) || '/punya-lama.jpg'),
  ('bukti-transfer:ph-lain/eh-8/' || public._u(7) || '/bersama.jpg'),
  ('bukti-transfer:ph-wakil/eh-wakil/' || public._u(1) || '/diunggahkan.jpg'),
  ('pb-media:ph-wakil/logo.jpg'),
  ('pb-media:ph-sendiri-juga/logo.jpg'),
  ('toko-media:toko-lain/raket.jpg'),
  ('profil-media:' || public._u(4) || '/muka.jpg'),
  ('lomba-media:' || public._u(8) || '/poster.jpg');
insert into storage.objects (bucket_id, name)
select split_part(name, ':', 1), split_part(name, ':', 2)
  from (select name from public._harus_hilang union all select name from public._harus_ada) x;

-- ---------------------------------------------------------------------------
-- Siapa pemilik berikutnya
-- ---------------------------------------------------------------------------
create function public._calon(pb text, pemilik integer) returns text language sql as $$
  select string_agg(name || ' (' || role || ')', ', ' order by place)
    from public.pb_successors(pb, public._u(pemilik))
$$;
select public._okh('urutan: pengurus, tetap lama, tetap baru, insidental',
  public._calon('ph-wakil', 1) = 'Wawan Pengurus (pengurus), Tetap Lama (tetap), Tetap Baru (tetap), Insidental Lama (insidental)');
select public._okh('pengurus yang diundang dikenali dari nomornya dan didahulukan',
  public._calon('ph-undangan', 1) = 'Undang Setia (pengurus), Tetap Lama (tetap)');
select public._okh('tanpa pengurus lain: member tetap paling lama',
  public._calon('ph-member', 1) like 'Tetap Lama (tetap), Tetap Baru (tetap), Insidental%');
select public._okh('member tanpa akun bukan calon', public._calon('ph-sendiri', 1) is null);

select public._okh('pemilik melihat calonnya di app',
  public._sebagai(1, $$select string_agg(x ->> 'name', ',') from jsonb_array_elements(public.pb_successor_list('ph-wakil')) x$$)
    = 'Wawan Pengurus,Tetap Lama,Tetap Baru,Insidental Lama');
select public._okh('orang lain tidak melihat calon PB yang bukan miliknya',
  public._sebagai(2, $$select public.pb_successor_list('ph-wakil')$$) = '[]'
  and public._sebagai(10, $$select public.pb_successor_list('ph-wakil')$$) = '[]');
select public._okh('rencananya hanya berisi PB milik sendiri',
  public._sebagai(1, $$select string_agg(x ->> 'id' || ':' || jsonb_array_length(x -> 'successors'), ',')
    from jsonb_array_elements(public.account_deletion_plan() -> 'pbs') x$$) = 'ph-member:3,ph-sendiri:0,ph-undangan:2,ph-wakil:4'
  and public._sebagai(4, $$select public.account_deletion_plan()$$) = '{"pbs": [], "last_admin": false}');
select public._okh('fungsi dalam tidak bisa dipanggil app: ' || f,
  public._sebagai(1, 'select ' || f) like 'galat: permission denied%')
from unnest(array[
  $$public.release_account(public._u(4))$$, $$public.close_pb('ph-lain', public._u(1))$$,
  $$public.pb_hand_over('ph-lain', public._u(7), public._u(1), false)$$,
  $$public.forget_member('mh-l4', public._u(1))$$, $$public.is_last_admin(public._u(8))$$,
  $$public.mark_folder_deleted('pb-media', 'ph-wakil', public._u(1))$$,
  $$public.push_new_owner(public._u(4), 'ph-lain', 'x', false)$$,
  $$count(*) from public.deleted_files$$, $$count(*) from public.pb_successors('ph-lain', public._u(7))$$
]) f;
select public._okh('tamu tidak bisa memanggil apa pun',
  not has_function_privilege('anon', 'public.delete_my_account(jsonb, text[])', 'execute')
  and not has_function_privilege('anon', 'public.transfer_pb(text, uuid)', 'execute')
  and not has_function_privilege('anon', 'public.account_deletion_plan()', 'execute')
  and not has_function_privilege('anon', 'public.pb_successor_list(text)', 'execute')
  and not has_function_privilege('anon', 'public.deleted_files_left()', 'execute')
  and not has_function_privilege('anon', 'public.is_deleted_file(text, text)', 'execute'));

-- ---------------------------------------------------------------------------
-- Menyerahkan PB tanpa menghapus akun
-- ---------------------------------------------------------------------------
select public._okh('yang bukan pemilik tidak bisa menyerahkan PB',
  public._sebagai(4, $$select public.transfer_pb('ph-serah', public._u(4))$$) like 'galat: Hanya pemilik%');
select public._okh('tidak bisa diserahkan ke orang di luar PB',
  public._sebagai(7, $$select public.transfer_pb('ph-serah', public._u(10))$$) like 'galat: Orang ini sudah tidak ada%');
create table public._sebelum as select * from public._potret();
select public._okh('pemilik menyerahkan ke member insidental pilihannya',
  public._sebagai(7, $$select public.transfer_pb('ph-serah', public._u(5))$$) = '');
create function public._beda() returns table (tabel text, kunci text, jenis text) language sql as $$
  select coalesce(a.tabel, b.tabel), coalesce(a.kunci, b.kunci),
         case when b.tabel is null then 'hilang' when a.tabel is null then 'baru' else 'berubah' end
    from public._sebelum a
    full join public._potret() b on a.tabel = b.tabel and a.kunci = b.kunci
   where a.baris is distinct from b.baris
$$;
select public._okh('diserahkan: hanya pemiliknya yang berubah',
  (select string_agg(tabel || ' ' || jenis, ', ' order by tabel) from public._beda())
    = 'pb_managers berubah, pb_private berubah, pbs berubah');
select public._okh('diserahkan: pemilik baru sah dan satu-satunya pengurus',
  (select owner_id from public.pbs where id = 'ph-serah') = public._u(5)
  and (select array_agg(user_id::text || role || status) from public.pb_managers where pb_id = 'ph-serah')
    = array[public._u(5)::text || 'pemilikaktif']);
select public._okh('diserahkan: PB Plus tetap berjalan',
  (select plan_until > now() from public.pbs where id = 'ph-serah'));
select public._okh('diserahkan: nama, nomor, dan foto pemilik baru belum tampil',
  (select manager_name = 'Pengurus baru' and manager_whatsapp = '' and manager_photo_url is null
     from public.pbs where id = 'ph-serah'));
select public._okh('diserahkan: rekening pemilik lama tidak tertinggal',
  (select payment_info is null from public.pb_private where pb_id = 'ph-serah'));
select public._okh('diserahkan: pemilik lama jadi member biasa',
  public._sebagai(7, $$select public.is_pb_manager('ph-serah')$$) = 'false'
  and exists (select 1 from public.members where pb_id = 'ph-serah' and user_id = public._u(7) and archived_at is null));
select public._okh('diserahkan: pemilik baru dikabari lewat HP',
  (select count(*) = 1 and min(user_id::text) = public._u(5)::text and min(title) = 'Kamu sekarang pemilik PB Serah 🏸'
      and min(body) = 'Pemilik sebelumnya menyerahkan PB ini ke kamu. Buka app untuk mengisi nomor WhatsApp dan cara bayar.'
     from public.push_queue where topic = 'pemilik|ph-serah')
  and (select count(*) from net._panggilan) > 0);
select public._okh('tidak bisa menyerahkan PB yang sudah bukan miliknya',
  public._sebagai(7, $$select public.transfer_pb('ph-serah', public._u(4))$$) like 'galat: Hanya pemilik%');

update public.profiles set name = 'Tetap Berganti Nama', avatar_url = 'https://contoh.id/baru.jpg' where id = public._u(5);
select public._okh('ganti nama atau foto profil tidak membuka namanya di PB',
  (select manager_name = 'Pengurus baru' and manager_photo_url is null from public.pbs where id = 'ph-serah'));
select public._sebagai(5, $$with u as (update public.pbs set manager_whatsapp = public._wa(5), manager_name = 'Pengurus baru'
  where id = 'ph-serah' returning 1) select count(*) from u$$);
select public._okh('begitu nomornya diisi: nama dan fotonya ikut tampil',
  (select manager_name = 'Tetap Berganti Nama' and manager_whatsapp = public._wa(5)
      and manager_photo_url = 'https://contoh.id/baru.jpg' from public.pbs where id = 'ph-serah'));
select public._okh('nomor yang asal tetap ditolak',
  public._sebagai(5, $$with u as (update public.pbs set manager_whatsapp = '0812' where id = 'ph-serah' returning 1)
    select count(*) from u$$) like 'galat:%pbs_manager_whatsapp_check%');
update public.profiles set name = 'Tetap Baru' where id = public._u(5);
select public._okh('sesudah itu nama profil ikut lagi seperti biasa',
  (select manager_name = 'Tetap Baru' from public.pbs where id = 'ph-serah'));

-- ---------------------------------------------------------------------------
-- Hapus akun: yang ditolak tidak mengubah apa pun
-- ---------------------------------------------------------------------------
drop table public._sebelum;
create table public._sebelum as select * from public._potret();
select public._okh('PB yang akan ikut terhapus harus disetujui dulu',
  public._sebagai(1, $$select public.delete_my_account()$$) like 'galat: PB Sendiri sekarang tidak punya calon pemilik%'
  and public._sebagai(1, $$select public.delete_my_account('{}', null)$$) like 'galat: PB Sendiri sekarang tidak punya calon pemilik%'
  and public._sebagai(1, $$select public.delete_my_account('{}', '{ph-wakil}')$$) like 'galat: PB Sendiri%');
select public._okh('calon yang sudah keluar ditolak',
  public._sebagai(1, $$select public.delete_my_account(jsonb_build_object('ph-wakil', public._u(10)), '{ph-sendiri}')$$)
    like 'galat: Calon pemilik PB Wakil sudah tidak ada%');
select public._okh('ditolak: tidak ada yang berubah',
  not exists (select 1 from public._beda()) and exists (select 1 from auth.users where id = public._u(1))
  and not exists (select 1 from public.deleted_files));

-- ---------------------------------------------------------------------------
-- Hapus akun
-- ---------------------------------------------------------------------------
delete from public.push_queue;
create table public._kas_awal as select id, public._kas(id) as kas from public.pbs;
create table public._milik_paula as select id from public.members where user_id = public._u(1) or id = 'mh-n1';
select public._okh('akun terhapus',
  public._sebagai(1, $$select public.delete_my_account(jsonb_build_object('ph-wakil', public._u(5)), '{ph-sendiri}')$$) = '');
select public._okh('akunnya memang sudah tidak ada', not exists (select 1 from auth.users where id = public._u(1)));

select public._okh('PB Wakil diteruskan ke orang yang dipilih, bukan urutan pertama',
  (select owner_id from public.pbs where id = 'ph-wakil') = public._u(5));
select public._okh('PB Wakil: pengurus lain tetap pengurus',
  (select string_agg(name || ' ' || role || ' ' || status, ', ' order by name) from public.pb_managers where pb_id = 'ph-wakil')
    = 'Orang Belum Gabung pengurus diundang, Tetap Baru pemilik aktif, Wawan Pengurus pengurus aktif');
select public._okh('PB Undangan diteruskan ke pengurus yang diundang, undangannya selesai',
  (select owner_id from public.pbs where id = 'ph-undangan') = public._u(3)
  and (select array_agg(user_id::text || role || status) from public.pb_managers where pb_id = 'ph-undangan')
    = array[public._u(3)::text || 'pemilikaktif']);
select public._okh('PB Gratis yang penuh tetap bisa diteruskan',
  (select owner_id from public.pbs where id = 'ph-member') = public._u(4)
  and (select array_agg(user_id::text || role || status) from public.pb_managers where pb_id = 'ph-member')
    = array[public._u(4)::text || 'pemilikaktif']);
select public._okh('PB tanpa orang lain yang punya akun ikut terhapus',
  not exists (select 1 from public.pbs where id = 'ph-sendiri')
  and not exists (select 1 from public.members where pb_id = 'ph-sendiri')
  and not exists (select 1 from public.session_events where pb_id = 'ph-sendiri'));
select public._okh('tidak ada PB yang kehilangan pemilik',
  not exists (select 1 from public.pbs where id like 'ph-%' and owner_id is null));
select public._okh('pemilik baru bisa langsung mengurus PB-nya',
  public._sebagai(5, $$select count(*) from public.members where pb_id = 'ph-wakil'$$)::integer >= 4
  and public._sebagai(5, $$with u as (update public.pbs set about = 'Diurus pemilik baru' where id = 'ph-wakil' returning 1)
    select count(*) from u$$) = '1');
select public._okh('setiap pemilik baru dikabari sekali',
  (select string_agg(topic || ' ' || right(user_id::text, 1), ', ' order by topic) from public.push_queue where topic like 'pemilik|%')
    = 'pemilik|ph-member 4, pemilik|ph-undangan 3, pemilik|ph-wakil 5'
  and not exists (select 1 from public.push_queue where topic like 'pemilik|%'
    and body not like 'Pemilik sebelumnya menghapus akunnya, jadi PB ini diteruskan ke kamu.%'));

-- Uang
select public._okh('kas PB lain tidak berkurang: ' || a.id,
  public._kas(a.id) = a.kas + case when a.id = 'ph-lain' then 60000 else 0 end)
from public._kas_awal a where a.id like 'ph-%' and a.id <> 'ph-sendiri' order by a.id;
select public._okh('iuran Paula: yang masuk tetap, yang belum dibayar hilang',
  (select string_agg(format('%s %s %s %s', event_id, amount, paid, coalesce(refund_status, '-')), ', ' order by event_id)
     from public.dues where member_id = 'mh-l1')
  = 'eh-1 30000 t -, eh-3 20000 t -, eh-4 30000 t tidakKembali, eh-5 30000 t tidakKembali, eh-6 30000 t selesai, eh-7 30000 t tidakKembali, eh-8 30000 t -');
select public._okh('tidak ada tunggakan atau pengembalian tanpa nama',
  not exists (select 1 from public.dues d join public.members m on m.id = d.member_id
    where m.name = 'Akun dihapus' and (not d.paid or d.refund_status in ('perlu', 'diajukan'))));
select public._okh('jumlah member PB Lain turun satu, yang lain tetap',
  (select member_count from public.pbs where id = 'ph-lain') = (select count(*) from public.members where pb_id = 'ph-lain' and archived_at is null)
  and (select (baris ->> 'member_count')::integer - 1 from public._sebelum where tabel = 'pbs' and kunci = 'ph-lain')
    = (select member_count from public.pbs where id = 'ph-lain'));

-- Orang lain
select public._okh('yang menunggu langsung dapat tempatnya, lengkap dengan iurannya',
  (select status from public.rsvps where event_id = 'eh-nanti' and member_id = 'mh-l4') = 'ikut'
  and (select amount from public.dues where event_id = 'eh-nanti' and member_id = 'mh-l4') = 30000);
select public._okh('catatan pemakaian member lain tetap',
  (select usage = '{"mh-l4": {"matches": 4, "shuttles": 5}}' and matches = '[{"court": 1, "players": ["mh-l1", "mh-l4"], "shuttles": 2}]'
     from public.session_events where id = 'eh-1'));
select public._okh('selain milik Paula, yang berubah hanya yang seharusnya',
  (select string_agg(tabel || ' ' || jenis || ' ' || kunci, ', ' order by tabel, kunci, jenis)
     from public._beda()
    where not (tabel in ('members', 'dues', 'rsvps', 'attendance')
               and (kunci in (select id from public._milik_paula)
                    or split_part(kunci, '/', 2) in (select id from public._milik_paula)))
      and kunci not like '%' || public._u(1)::text || '%'
      and tabel <> 'pb_managers'
      and not (tabel in ('pbs', 'pb_private') and kunci in ('ph-wakil', 'ph-undangan', 'ph-member', 'ph-sendiri'))
      and not (tabel in ('shops', 'products', 'competitions') and kunci in ('toko-satu', 'produk-satu', 'lomba-satu'))
      and not (tabel = 'payments' and kunci like 'ORDER-UJI-%')
      and not (tabel = 'join_requests' and jenis = 'hilang')
      and not (tabel = 'push_devices' and kunci = 'hp-uji-hapus-akun-0001')
  ) = 'dues baru eh-nanti/mh-l4, dues hilang eh-sendiri/mh-sx, members hilang mh-sx, pbs berubah ph-lain, '
      || 'rsvps berubah eh-nanti/mh-l4, session_events berubah eh-1, session_events hilang eh-sendiri');
select public._okh('nomor yang sama di PB lain tidak ikut tersentuh',
  (select name = 'Tetap Lama' and whatsapp = public._wa(4) from public.members where id = 'mh-arsip4'));
select public._okh('toko, lomba, dan catatan bayar',
  not exists (select 1 from public.shops where id = 'toko-satu') and not exists (select 1 from public.products where id = 'produk-satu')
  and not exists (select 1 from public.competitions where id = 'lomba-satu')
  and exists (select 1 from public.products where id = 'produk-lain') and exists (select 1 from public.competitions where id = 'lomba-admin')
  and (select count(*) = 2 and count(payer_id) = 0 from public.payments where order_id like 'ORDER-UJI-%'));
select public._okh('pembayaran yang baru lunas setelah tokonya hilang tidak menggagalkan apa pun',
  public.mark_payment_paid('ORDER-UJI-2', 'settlement'));

-- Jejak
-- Kecuali folder bukti yang dia unggahkan untuk member lain sebagai pengurus:
-- di situ hanya ada id lamanya, dan buktinya milik member itu.
select public._okh('tidak ada jejak yang tertinggal: ' || kata || coalesce(nullif(' di ' || public._jejak(kata), ' di '), ''),
  public._jejak(kata) = case when kata = public._u(1)::text then 'dues.proof_path' else '' end)
from unnest(array['Paula', public._wa(1), public._u(1)::text, 'uji1@contoh.id']) kata;

-- ---------------------------------------------------------------------------
-- Berkas
-- ---------------------------------------------------------------------------
select public._okh('berkas yang harus dibuang tepat',
  (select string_agg(bucket_id || ':' || name, ', ' order by bucket_id || ':' || name) from public.deleted_files)
  = (select string_agg(name, ', ' order by name) from public._harus_hilang));
select public._okh('sesi yang tersisa bisa membuang berkasnya sendiri',
  public._sebagai(1, $$select count(*) from public.deleted_files_left()$$) = '9'
  and public._sebagai(1, $$select count(*) from storage.objects o join public.deleted_files_left() f on f.bucket_id = o.bucket_id and f.name = o.name$$) = '9');
select public._okh('orang lain tidak mendapat izin apa pun dari situ',
  public._sebagai(10, $$select count(*) from public.deleted_files_left()$$) = '0'
  and public._sebagai(10, $$with d as (delete from storage.objects where name like '%' || public._u(1)::text || '%' returning 1) select count(*) from d$$) = '0');
select public._sebagai(1, $$with d as (delete from storage.objects o using public.deleted_files_left() f
  where f.bucket_id = o.bucket_id and f.name = o.name and o.bucket_id <> 'toko-media' returning 1) select count(*) from d$$);
select public._okh('yang dibuang hanya berkasnya, milik orang lain tetap',
  (select count(*) from public._harus_ada a join storage.objects o on o.bucket_id || ':' || o.name = a.name) = 8
  and (select string_agg(o.name, ',') from public._harus_hilang a join storage.objects o on o.bucket_id || ':' || o.name = a.name)
    = 'toko-satu/raket.jpg');
select public._okh('sisanya terlihat admin untuk dibersihkan',
  public._sebagai(8, $$select string_agg(name, ',') from public.deleted_files_left()$$) = 'toko-satu/raket.jpg');
select public._sebagai(8, $$with d as (delete from storage.objects where bucket_id = 'toko-media' and name = 'toko-satu/raket.jpg' returning 1) select count(*) from d$$);
select public._okh('sesudah bersih, daftarnya kosong',
  public._sebagai(8, $$select count(*) from public.deleted_files_left()$$) = '0');
select public._okh('catatan berkasnya juga ikut bersih', not exists (select 1 from public.deleted_files));

select public._okh('dihapus dua kali tidak apa-apa', public._sebagai(1, $$select public.delete_my_account()$$) = '');
select public._okh('sesi lama tidak bisa membuat data baru',
  public._sebagai(1, $$with i as (insert into public.join_requests (pb_id, name, whatsapp) values ('ph-lain', 'Hantu', '628111111111') returning 1)
    select count(*) from i$$) like 'galat:%');

-- ---------------------------------------------------------------------------
-- Lewat dashboard, beruntun, dan admin
-- ---------------------------------------------------------------------------
delete from auth.users where id in (public._u(4), public._u(5));
select public._okh('dua akun sekaligus lewat dashboard: PB-nya turun ke yang masih ada',
  (select owner_id from public.pbs where id = 'ph-wakil') = public._u(2)
  and (select owner_id from public.pbs where id = 'ph-member') = public._u(6)
  and (select owner_id from public.pbs where id = 'ph-serah') = public._u(7));
select public._okh('jejak mereka juga tidak tertinggal: ' || kata || coalesce(nullif(' di ' || public._jejak(kata), ' di '), ''),
  public._jejak(kata) = '')
from unnest(array[public._u(4)::text, public._u(5)::text, public._wa(5)]) kata;
select public._okh('uang mereka tetap di kas', public._kas('ph-wakil') = (select kas from public._kas_awal where id = 'ph-wakil'));

delete from auth.users where id = public._u(9);
select public._okh('admin terakhir tidak bisa menghapus akunnya dari app',
  public._sebagai(8, $$select public.delete_my_account()$$) like 'galat: Kamu satu-satunya admin%'
  and public._sebagai(8, $$select public.account_deletion_plan() ->> 'last_admin'$$) = 'true');
insert into public.admins (user_id) values (public._u(10));
select public._okh('kalau ada admin lain, bisa',
  public._sebagai(8, $$select public.delete_my_account()$$) = '');
select public._okh('lomba dan poster yang dipasang admin itu tetap',
  (select created_by is null and status = 'tayang' from public.competitions where id = 'lomba-admin')
  and not exists (select 1 from public.deleted_files where bucket_id = 'lomba-media'));

-- Project yang masih punya kunci lama dari berkas Storage ke pemiliknya.
alter table storage.objects add constraint objects_owner_fkey foreign key (owner) references auth.users (id);
insert into storage.objects (bucket_id, name, owner) values ('bukti-transfer', 'ph-wakil/eh-wakil/' || public._u(2) || '/x.jpg', public._u(2));
select public._okh('kunci lama di Storage tidak menghalangi',
  public._sebagai(2, $$select public.delete_my_account()$$) = '');
select public._okh('akun dengan berkas di Storage ikut terhapus', not exists (select 1 from auth.users where id = public._u(2)));
alter table storage.objects drop constraint objects_owner_fkey;
select public._okh('sampai akhir tidak ada PB tanpa pemilik',
  (select owner_id from public.pbs where id = 'ph-wakil') = public._u(6)
  and not exists (select 1 from public.pbs where id like 'ph-%' and owner_id is null));

-- ---------------------------------------------------------------------------
-- Dijalankan ulang
-- ---------------------------------------------------------------------------
drop table public._sebelum;
create table public._sebelum as select * from public._potret();
\ir ../migrations/20261225090000_hapus_akun.sql
select public._okh('migrasi aman dijalankan ulang', not exists (select 1 from public._beda()));

select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil_hapus order by no;
select count(*) filter (where ok) as lolos, count(*) filter (where not ok) as gagal from public._hasil_hapus;
