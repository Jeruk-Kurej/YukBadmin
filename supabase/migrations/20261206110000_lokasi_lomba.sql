-- Lokasi lomba dari peta, sama seperti lokasi GOR di Daftarkan PB dan
-- lokasi toko. Lomba lama tetap memakai nama tempat dan kota saja.
alter table public.competitions
  add column if not exists latitude double precision
    check (latitude is null or latitude between -90 and 90),
  add column if not exists longitude double precision
    check (longitude is null or longitude between -180 and 180),
  add column if not exists maps_url text
    check (maps_url is null or maps_url ~ '^https?://');
