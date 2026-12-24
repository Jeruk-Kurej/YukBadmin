-- Cara bayar untuk iuran yang lunas tanpa foto bukti.
--
-- Pengurus bisa mencatat iuran dari foto buku catatan. Kalau di situ tertulis
-- "TF", iurannya lunas lewat transfer walau tidak ada foto buktinya. Tanpa
-- kolom ini app menganggapnya tunai.
--
-- Hanya menambah satu kolom: data yang ada tidak berubah. Aman dijalankan
-- ulang, dan tidak perlu deploy ulang Edge Function.

alter table public.dues
  add column if not exists transferred boolean not null default false;

comment on column public.dues.transferred is
  'Lunas lewat transfer tanpa foto bukti, dicatat oleh pengurus.';
