-- Foto member ikut foto profil akunnya. Layar pengurus membaca
-- members.photo_url, sedangkan foto akun disimpan di profiles.avatar_url,
-- jadi member yang sudah memasang foto tetap tampil dengan inisial.
--
-- - Profil punya foto: members.photo_url selalu sama dengan foto itu, juga
--   saat app versi lama mengirim photo_url kosong.
-- - Foto profil dihapus: members.photo_url ikut kosong.
-- - Profil belum pernah punya foto, atau member tanpa akun: foto yang diisi
--   pengurus tidak diubah.
-- - Tautan ke akun lepas atau akunnya dihapus: foto dari akun itu tidak
--   tertinggal di catatan PB.
--
-- Siapa yang bisa membaca members tidak berubah: pengurus PB itu dan pemilik
-- akunnya. Daftar member publik tetap lewat pb_public_members, yang hanya
-- mengembalikan profil dengan profile_public. Aman dijalankan ulang.

begin;

create or replace function public.member_photo_from_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_avatar text;
begin
  if new.user_id is not null then
    select avatar_url into v_avatar from public.profiles where id = new.user_id;
    if v_avatar is not null then
      new.photo_url := v_avatar;
    end if;
  elsif tg_op = 'UPDATE' and old.user_id is not null then
    select avatar_url into v_avatar from public.profiles where id = old.user_id;
    if new.photo_url = v_avatar then
      new.photo_url := null;
    end if;
  end if;
  return new;
end;
$$;

revoke all on function public.member_photo_from_profile() from public;

-- Trigger dijalankan menurut abjad. Namanya harus sesudah members_guard, yang
-- mengembalikan user_id kalau pengurus mencoba menggantinya. Kalau lebih
-- dulu, foto akun orang lain bisa ikut tersalin.
drop trigger if exists members_photo_from_profile on public.members;
create trigger members_photo_from_profile
  before insert or update on public.members
  for each row execute function public.member_photo_from_profile();

create or replace function public.profile_photo_to_members()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.avatar_url is distinct from old.avatar_url then
    update public.members set photo_url = new.avatar_url
      where user_id = new.id and photo_url is distinct from new.avatar_url;
  end if;
  return null;
end;
$$;

revoke all on function public.profile_photo_to_members() from public;

drop trigger if exists profiles_photo_to_members on public.profiles;
create trigger profiles_photo_to_members
  after update of avatar_url on public.profiles
  for each row execute function public.profile_photo_to_members();

-- Akun dihapus: tautan member memang akan dilepas. Dilepas lebih awal di sini,
-- selagi profilnya masih ada, supaya trigger di atas mengenali foto akun itu
-- dan mengosongkannya.
create or replace function public.profile_deleted_unlink_photo()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.members set user_id = null
    where user_id = old.id and photo_url = old.avatar_url;
  return old;
end;
$$;

revoke all on function public.profile_deleted_unlink_photo() from public;

drop trigger if exists profiles_deleted_unlink_photo on public.profiles;
create trigger profiles_deleted_unlink_photo
  before delete on public.profiles
  for each row execute function public.profile_deleted_unlink_photo();

-- Foto yang sudah dipasang sebelum aturan ini.
update public.members m set photo_url = pr.avatar_url
  from public.profiles pr
  where m.user_id = pr.id
    and pr.avatar_url is not null
    and m.photo_url is distinct from pr.avatar_url;

commit;
