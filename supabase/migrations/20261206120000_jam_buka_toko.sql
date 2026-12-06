-- Jam buka toko per hari, supaya pemain tahu toko sedang buka atau tutup.
-- Isinya tujuh isian Senin sampai Minggu: {"open":"10:00","close":"16:00"},
-- atau null kalau hari itu tutup. Kolom hours tetap diisi app dengan
-- ringkasannya (misalnya "Sen–Jum 10.00–16.00, Min tutup") untuk tampilan
-- lama. Toko lama yang belum mengisi jam per hari tetap memakai hours saja.
alter table public.shops
  add column if not exists opening_hours jsonb
    check (
      opening_hours is null
      or (jsonb_typeof(opening_hours) = 'array'
          and jsonb_array_length(opening_hours) = 7)
    );
