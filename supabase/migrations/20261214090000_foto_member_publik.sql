-- Foto profil ikut dikembalikan di daftar member publik PB (P8c, P8d).
-- Sebelumnya hanya nama, level, area, dan hari main, jadi member yang sudah
-- punya foto tetap tampil dengan inisial. Foto hanya ikut kalau pemiliknya
-- menyalakan "Tampilkan profilku ke sesama member" (profile_public), sama
-- seperti data lain. Jenis member dan kontak tetap tidak pernah dikembalikan.
-- Tipe hasil berubah, jadi fungsi lama dihapus dulu. Aman dijalankan ulang.

begin;

drop function if exists public.pb_public_members(text);

create function public.pb_public_members(p_pb text)
returns table (
  name text, level text, area text, weekdays smallint[], avatar_url text
)
language sql
stable
security definer
set search_path = ''
as $$
  select p.name, p.level, p.area, p.weekdays, p.avatar_url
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
