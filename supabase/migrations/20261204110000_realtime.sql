-- YukBadmin: Supabase Realtime untuk tabel yang ditunggu orang lain
-- (4 Desember 2026). App mendengarkan perubahan lalu memuat ulang datanya,
-- jadi status gabung, kehadiran, iuran, lomba, dan langganan berubah tanpa
-- membuka ulang halaman.
--
-- Realtime mengikuti RLS: akun hanya menerima perubahan baris yang boleh
-- ia baca. Isi baris tidak dipakai app; app hanya tahu tabel mana yang
-- berubah lalu membaca ulang lewat API biasa.
--
-- Aman dijalankan ulang (tabel yang sudah terdaftar dilewati).

do $$
declare
  t text;
begin
  foreach t in array array[
    'join_requests', 'members', 'session_events', 'rsvps', 'attendance',
    'dues', 'competitions', 'shops', 'payments', 'articles'
  ] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end;
$$;
