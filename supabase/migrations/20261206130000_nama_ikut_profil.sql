-- Nama di PB ikut nama profil. Saat PB didaftarkan atau pengurus/member
-- bergabung, namanya disalin ke pbs.manager_name, pb_managers.name, dan
-- members.name. Setelah pengguna mengganti nama di Akun, salinan itu ikut
-- diperbarui, supaya tombol "Tanya ..." dan daftar member memakai nama baru.

begin;

create or replace function public.profile_name_to_pbs()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.name is distinct from old.name
     and char_length(new.name) between 2 and 80 then
    update public.pbs set manager_name = new.name
      where owner_id = new.id and manager_name is distinct from new.name;
    update public.pb_managers set name = new.name
      where user_id = new.id and name is distinct from new.name;
    update public.members set name = new.name
      where user_id = new.id and name is distinct from new.name;
  end if;
  return null;
end;
$$;

revoke all on function public.profile_name_to_pbs() from public;

drop trigger if exists profiles_name_to_pbs on public.profiles;
create trigger profiles_name_to_pbs
  after update of name on public.profiles
  for each row execute function public.profile_name_to_pbs();

-- Nama yang sudah diganti sebelum aturan ini.
update public.pbs p set manager_name = pr.name
  from public.profiles pr
  where p.owner_id = pr.id and p.manager_name is distinct from pr.name
    and char_length(pr.name) between 2 and 80;
update public.pb_managers m set name = pr.name
  from public.profiles pr
  where m.user_id = pr.id and m.name is distinct from pr.name
    and char_length(pr.name) between 2 and 80;
update public.members m set name = pr.name
  from public.profiles pr
  where m.user_id = pr.id and m.name is distinct from pr.name
    and char_length(pr.name) between 2 and 80;

commit;
