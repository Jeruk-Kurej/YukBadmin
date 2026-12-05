-- Toko bisa menawarkan jasa (pasang senar, ganti grip, dan sejenisnya)
-- selain produk. Jasa disimpan di tabel products dengan kategori 'jasa'
-- tanpa spesifikasi, dan tidak ikut saran perlengkapan.
alter table public.products drop constraint products_category_check;
alter table public.products add constraint products_category_check
  check (category in ('raket', 'sepatu', 'senar', 'grip', 'jasa'));
