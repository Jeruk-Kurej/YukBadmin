-- Daftar member PB yang memilih menampilkan profilnya (P8c, P8d).
-- Hanya nama, level, area, dan hari main dari profil pemain yang menyalakan
-- "Tampilkan profilku ke sesama member" (profiles.profile_public). Jenis
-- member dan kontak tidak pernah dikembalikan. Bisa dibaca siapa saja yang
-- membuka Detail PB. Aman dijalankan ulang.

begin;

create or replace function public.pb_public_members(p_pb text)
returns table (name text, level text, area text, weekdays smallint[])
language sql
stable
security definer
set search_path = ''
as $$
  select p.name, p.level, p.area, p.weekdays
  from public.members m
  join public.profiles p on p.id = m.user_id
  where m.pb_id = p_pb
    and m.archived_at is null
    and p.profile_public
  order by p.name;
$$;

revoke all on function public.pb_public_members(text) from public;
grant execute on function public.pb_public_members(text) to anon, authenticated;

commit;
