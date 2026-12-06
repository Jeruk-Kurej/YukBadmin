-- Tips Legenda: tips bisa memuat nama legenda, prestasinya, foto wajahnya,
-- dan asal foto. Foto disimpan di bucket publik artikel-media; hanya admin
-- yang boleh mengunggah, mengganti, atau menghapusnya.

begin;

alter table public.articles
  add column if not exists person_name text,
  add column if not exists person_role text,
  add column if not exists photo_url text,
  add column if not exists photo_credit text;

alter table public.articles
  drop constraint if exists articles_person_lengths;
alter table public.articles
  add constraint articles_person_lengths check (
    char_length(coalesce(person_name, '')) <= 80
    and char_length(coalesce(person_role, '')) <= 80
    and char_length(coalesce(photo_credit, '')) <= 80
  );

-- Foto legenda wajib menyebut nama legenda dan asal fotonya.
alter table public.articles
  drop constraint if exists articles_photo_needs_credit;
alter table public.articles
  add constraint articles_photo_needs_credit check (
    photo_url is null
    or (person_name is not null and photo_credit is not null)
  );

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('artikel-media', 'artikel-media', true, 5242880,
        array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

drop policy if exists yb_artikel_media_admin on storage.objects;
create policy yb_artikel_media_admin on storage.objects
  for all to authenticated
  using (bucket_id = 'artikel-media' and (select public.is_admin()))
  with check (bucket_id = 'artikel-media' and (select public.is_admin()));

-- Nama dan prestasi untuk tips contoh yang sudah ada.
update public.articles set person_name = 'Susy Susanti',
  person_role = 'Emas Olimpiade Barcelona 1992'
  where id = 'artikel-01' and person_name is null;
update public.articles set person_name = 'Hendra Setiawan',
  person_role = 'Emas Olimpiade Beijing 2008'
  where id in ('artikel-02', 'artikel-05') and person_name is null;
update public.articles set person_name = 'Greysia Polii',
  person_role = 'Emas Olimpiade Tokyo 2020'
  where id = 'artikel-03' and person_name is null;
update public.articles set person_name = 'Viktor Axelsen',
  person_role = 'Emas Olimpiade Tokyo 2020 dan Paris 2024'
  where id in ('artikel-04', 'artikel-06', 'artikel-07')
    and person_name is null;

commit;
