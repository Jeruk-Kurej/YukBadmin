-- Judul Tahukah Kamu? diubah jadi pertanyaan, supaya cocok dengan kartu tanya
-- di Beranda. Jalankan sekali di Supabase SQL Editor. Aman dijalankan ulang:
-- hanya judul lama yang persis sama yang diubah, isi artikel tidak disentuh.

begin;

update public.articles set title = 'Apa arti kode 3U, 4U, dan 5U di raket?'
  where title = 'Arti kode 3U, 4U, dan 5U di raket';
update public.articles set title = 'Senar kencang, apa pasti lebih baik?'
  where title = 'Senar kencang belum tentu lebih baik';
update public.articles set title = 'Ada berapa helai bulu di satu shuttlecock?'
  where title = 'Satu shuttlecock, sekitar 16 helai bulu';
update public.articles set title = 'Apa arti angka 76–79 di tabung shuttlecock?'
  where title = 'Arti angka 76–79 di tabung shuttlecock';
update public.articles set title = 'Seberapa cepat smash tercepat di dunia?'
  where title = 'Pukulan tercepat di dunia, 565 km/jam';
update public.articles set title = 'Kenapa sepatu lari tidak cocok untuk badminton?'
  where title = 'Kenapa sepatu lari tidak cocok untuk badminton';

commit;
