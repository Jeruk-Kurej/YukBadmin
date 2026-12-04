-- YukBadmin: beberapa foto per produk dan foto profil (4 Desember 2026).
-- Jalankan setelah 20261202110000_langganan_toko.sql.
--
-- - products.photo_urls: sampai 5 alamat foto, yang pertama foto utama.
--   photo_url tetap diisi foto pertama untuk app versi lama.
-- - profiles.avatar_url: foto profil akun (alamat web).
-- - Bucket publik profil-media: setiap akun hanya menulis di foldernya
--   sendiri (profil-media/<id akun>/...). Bucket pb-media dan toko-media
--   sudah ada sejak skema awal.
--
-- Aman dijalankan ulang.

begin;

alter table public.products
  add column if not exists photo_urls text[] not null default '{}';

-- Produk lama dengan satu foto.
update public.products
   set photo_urls = array[photo_url]
 where photo_url is not null and cardinality(photo_urls) = 0;

alter table public.products drop constraint if exists products_photo_urls_max;
alter table public.products
  add constraint products_photo_urls_max check (cardinality(photo_urls) <= 5);

alter table public.profiles
  add column if not exists avatar_url text
    check (avatar_url is null or avatar_url ~ '^https://');

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('profil-media', 'profil-media', true, 5242880,
        array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

drop policy if exists yb_profil_media_write on storage.objects;
create policy yb_profil_media_write on storage.objects
  for all to authenticated
  using (
    bucket_id = 'profil-media'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'profil-media'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

commit;
