-- Pengingat iuran dari pengurus. Tombol "Ingatkan" mencatat waktunya di
-- dues.reminded_at. App member membacanya lewat dues yang memang sudah
-- bisa dibaca member sendiri, lalu memunculkannya di lonceng dan
-- notifikasi HP. Hanya pengurus yang bisa mengubahnya (policy dues_write).
-- Aman dijalankan ulang.

begin;

alter table public.dues
  add column if not exists reminded_at timestamptz;

commit;
