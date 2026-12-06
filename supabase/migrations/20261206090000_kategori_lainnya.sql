-- Kategori baru untuk barang toko:
-- - shuttlecock;
-- - pakaian (baju, celana, kaus kaki, dan tas);
-- - lainnya (barang jarang seperti grommet atau pelindung lutut; jenisnya
--   ditulis di nama produk).
-- Ketiganya tanpa spesifikasi dan tidak ikut saran perlengkapan.
alter table public.products drop constraint products_category_check;
alter table public.products add constraint products_category_check
  check (category in (
    'raket', 'sepatu', 'senar', 'grip',
    'shuttlecock', 'pakaian', 'lainnya', 'jasa'
  ));

-- Kata "kok" di artikel diganti "shuttlecock". Kode topik 'kok' tetap,
-- hanya teks yang dibaca pemain yang berubah.
update public.articles
set
  title = regexp_replace(
    regexp_replace(
      regexp_replace(title, '\mkoknya\M', 'shuttlecock-nya', 'g'),
      '\mkok\M', 'shuttlecock', 'g'),
    '\mKok\M', 'Shuttlecock', 'g'),
  summary = regexp_replace(
    regexp_replace(
      regexp_replace(summary, '\mkoknya\M', 'shuttlecock-nya', 'g'),
      '\mkok\M', 'shuttlecock', 'g'),
    '\mKok\M', 'Shuttlecock', 'g'),
  body = regexp_replace(
    regexp_replace(
      regexp_replace(body, '\mkoknya\M', 'shuttlecock-nya', 'g'),
      '\mkok\M', 'shuttlecock', 'g'),
    '\mKok\M', 'Shuttlecock', 'g')
where title ~ '\m[Kk]ok(nya)?\M'
   or summary ~ '\m[Kk]ok(nya)?\M'
   or body ~ '\m[Kk]ok(nya)?\M';
