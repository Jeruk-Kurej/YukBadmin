-- YukBadmin: mengambil data PB jadi lebih ringan (26 Desember 2026).
--
-- 1. Izin membaca iuran, kehadiran, dan jawaban ikut dulu dicek dengan
--    memanggil fungsi untuk tiap baris. PB dengan riwayat setahun punya
--    ribuan baris, jadi memuatnya butuh satu sampai dua detik. Sekarang
--    daftar member dan sesi milik akunnya dicari sekali, lalu dicocokkan.
--    Siapa yang boleh membaca dan menulis tidak berubah.
-- 2. Jumlah yang ikut dan urutan di daftar tunggu ikut dikirim bersama
--    sesinya. Dulu app menanyakannya satu per satu untuk tiap sesi.
-- 3. Tiap sesi punya penanda versi, supaya app hanya mengunduh sesi yang
--    berubah, bukan seluruh riwayat PB.
-- 4. Indeks untuk mencari kehadiran dan jawaban satu member.
--
-- App versi lama tetap jalan. Aman dijalankan ulang.
begin;

-- ---------------------------------------------------------------------------
-- 1. Izin membaca
-- ---------------------------------------------------------------------------

-- Catatan member yang tertaut ke akun ini.
create or replace function public.my_member_ids()
returns setof text
language sql
stable
security definer
set search_path = ''
as $$
  select id from public.members where user_id = auth.uid();
$$;

-- Semua sesi di PB yang diurus akun ini.
create or replace function public.my_managed_event_ids()
returns setof text
language sql
stable
security definer
set search_path = ''
as $$
  select e.id
    from public.pb_managers g
    join public.session_events e on e.pb_id = g.pb_id
   where g.user_id = auth.uid() and g.status = 'aktif';
$$;

revoke all on function public.my_member_ids(), public.my_managed_event_ids()
  from public, anon;
grant execute on function public.my_member_ids(), public.my_managed_event_ids()
  to authenticated;

-- Aturan tulisnya sama seperti sebelumnya. Dipisah per perintah, karena
-- aturan "for all" ikut dicek saat membaca.
do $$
declare
  t text;
  boleh constant text := 'public.manages_event_member(event_id, member_id)';
begin
  foreach t in array array['dues', 'attendance', 'rsvps'] loop
    execute format('drop policy if exists yb_%s_select on public.%I', t, t);
    execute format('drop policy if exists yb_%s_write on public.%I', t, t);
    execute format('drop policy if exists yb_%s_insert on public.%I', t, t);
    execute format('drop policy if exists yb_%s_update on public.%I', t, t);
    execute format('drop policy if exists yb_%s_delete on public.%I', t, t);

    execute format(
      'create policy yb_%s_select on public.%I for select to authenticated using ('
      'member_id in (select public.my_member_ids()) '
      'or event_id in (select public.my_managed_event_ids()))', t, t);
    execute format(
      'create policy yb_%s_insert on public.%I for insert to authenticated with check (%s)',
      t, t, boleh);
    execute format(
      'create policy yb_%s_update on public.%I for update to authenticated using (%s) with check (%s)',
      t, t, boleh, boleh);
    execute format(
      'create policy yb_%s_delete on public.%I for delete to authenticated using (%s)',
      t, t, boleh);
  end loop;
end;
$$;

-- ---------------------------------------------------------------------------
-- 2 dan 3. Kolom hitungan di session_events
-- ---------------------------------------------------------------------------
-- Dipakai app seperti kolom biasa: select=*,going_count,... Karena menempel
-- di barisnya, hanya sesi yang boleh dibaca akun itu yang dihitung.

-- Jumlah yang ikut, tanpa nama.
create or replace function public.going_count(public.session_events)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::integer
    from public.rsvps r
   where r.event_id = $1.id and r.status = 'ikut';
$$;

-- Urutan akun ini di daftar tunggu, mulai dari 1. Null kalau tidak menunggu.
create or replace function public.my_wait_position(public.session_events)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select public.event_wait_position($1.id);
$$;

-- Penanda versi: berganti tiap kali sesinya, kehadirannya, jawabannya, atau
-- iurannya berubah. xmin adalah nomor transaksi yang terakhir menulis
-- barisnya, dicatat Postgres sendiri.
create or replace function public.revision(public.session_events)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select md5(concat_ws('/',
    (select e.xmin::text from public.session_events e where e.id = $1.id),
    (select coalesce(string_agg(a.member_id || ':' || a.xmin::text, ',' order by a.member_id), '')
       from public.attendance a where a.event_id = $1.id),
    (select coalesce(string_agg(r.member_id || ':' || r.xmin::text, ',' order by r.member_id), '')
       from public.rsvps r where r.event_id = $1.id),
    (select coalesce(string_agg(d.member_id || ':' || d.xmin::text, ',' order by d.member_id), '')
       from public.dues d where d.event_id = $1.id)
  ));
$$;

revoke all on function
  public.going_count(public.session_events),
  public.my_wait_position(public.session_events),
  public.revision(public.session_events)
from public, anon;
grant execute on function
  public.going_count(public.session_events),
  public.my_wait_position(public.session_events),
  public.revision(public.session_events)
to authenticated;

-- ---------------------------------------------------------------------------
-- 4. Indeks
-- ---------------------------------------------------------------------------
-- Kunci utamanya diawali event_id, jadi mencari menurut member dulu membaca
-- seluruh tabel, misalnya saat member dihapus.
create index if not exists attendance_member_idx on public.attendance (member_id);
create index if not exists rsvps_member_idx on public.rsvps (member_id);

commit;

-- Supaya API langsung mengenali fungsi yang baru.
notify pgrst, 'reload schema';
