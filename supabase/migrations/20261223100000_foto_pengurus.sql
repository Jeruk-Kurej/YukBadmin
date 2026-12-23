-- Foto pengurus ikut foto profil pemilik PB. Halaman PB dan lembar "Tanya
-- pengurus" hanya mengenal pbs.manager_name, jadi pengurus yang sudah memasang
-- foto tetap tampil dengan inisial.
--
-- - pbs.manager_photo_url selalu sama dengan profiles.avatar_url milik
--   pbs.owner_id. Nilai yang dikirim app tidak pernah dipakai.
-- - Foto profil diganti atau dihapus: semua PB miliknya ikut.
-- - PB tanpa pemilik (akunnya dihapus): fotonya kosong.
--
-- pbs bisa dibaca siapa saja, jadi foto pemilik PB tampil ke semua pengunjung,
-- sama seperti nama dan nomor WhatsApp-nya. Aman dijalankan ulang.

begin;

alter table public.pbs add column if not exists manager_photo_url text;

comment on column public.pbs.manager_photo_url is
  'Salinan foto profil pemilik PB, diisi trigger. Nilai dari app diabaikan.';

create or replace function public.pb_manager_photo_from_owner()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- Tanpa pemilik atau tanpa foto, hasilnya null.
  new.manager_photo_url :=
    (select avatar_url from public.profiles where id = new.owner_id);
  return new;
end;
$$;

revoke all on function public.pb_manager_photo_from_owner() from public;

-- Trigger dijalankan menurut abjad. Namanya harus sesudah pbs_guard dan
-- pbs_guard_insert, yang memastikan owner_id tidak bisa diisi akun orang lain.
drop trigger if exists pbs_manager_photo on public.pbs;
create trigger pbs_manager_photo
  before insert or update on public.pbs
  for each row execute function public.pb_manager_photo_from_owner();

-- Trigger pbs di atas hanya membaca profiles, jadi keduanya tidak saling
-- memanggil terus-menerus.
create or replace function public.profile_photo_to_pbs()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.avatar_url is distinct from old.avatar_url then
    update public.pbs set manager_photo_url = new.avatar_url
      where owner_id = new.id
        and manager_photo_url is distinct from new.avatar_url;
  end if;
  return null;
end;
$$;

revoke all on function public.profile_photo_to_pbs() from public;

drop trigger if exists profiles_photo_to_pbs on public.profiles;
create trigger profiles_photo_to_pbs
  after update of avatar_url on public.profiles
  for each row execute function public.profile_photo_to_pbs();

-- PB yang sudah ada sebelum aturan ini.
update public.pbs p
  set manager_photo_url =
    (select avatar_url from public.profiles where id = p.owner_id)
  where p.manager_photo_url is distinct from
    (select avatar_url from public.profiles where id = p.owner_id);

commit;
