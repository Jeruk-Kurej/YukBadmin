-- Kategori lomba bisa membawa rentang usia dan level, misalnya
-- "Ganda putra (17–35 tahun · level D–C)". Teksnya jadi lebih panjang, jadi
-- batasnya naik dari 300 ke 1000 huruf. Aman dijalankan ulang.

begin;

alter table public.competitions
  drop constraint if exists competitions_categories_check;
alter table public.competitions
  add constraint competitions_categories_check
  check (char_length(categories) between 1 and 1000);

commit;
