-- Titik toko di peta, supaya pemain melihat jaraknya dan toko terdekat tampil
-- lebih dulu. Sebelumnya titiknya hanya ada di dalam link Google Maps, dan
-- link pendek (maps.app.goo.gl) tidak memuatnya. Aman dijalankan ulang.
begin;

alter table public.shops
  add column if not exists latitude double precision
    check (latitude is null or latitude between -90 and 90),
  add column if not exists longitude double precision
    check (longitude is null or longitude between -180 and 180);

-- Toko lama: titiknya dibaca dari link panjang, dengan urutan yang sama
-- seperti coordsFromMapsUrl di app. Yang linknya pendek dibiarkan kosong
-- sampai pemiliknya memilih lokasinya lagi.
update public.shops s
   set latitude = p.at[1]::double precision,
       longitude = p.at[2]::double precision
  from (
    select id, coalesce(
      regexp_match(maps_url, '!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)'),
      regexp_match(maps_url, '@(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)'),
      regexp_match(maps_url, '[?&](?:q|query|ll|destination|center)=(-?\d+(?:\.\d+)?)(?:,|%2C)(-?\d+(?:\.\d+)?)', 'i')
    ) as at
    from public.shops
    where latitude is null and maps_url is not null
  ) p
 where s.id = p.id
   and abs(p.at[1]::numeric) <= 90
   and abs(p.at[2]::numeric) <= 180;

commit;
