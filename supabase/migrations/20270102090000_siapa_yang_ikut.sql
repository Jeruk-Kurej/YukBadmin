-- Siapa yang ikut satu sesi, untuk wajah di Beranda, halaman PB-ku, dan lembar
-- "Siapa yang ikut" (P3, P8). Yang dikembalikan sama dengan pb_public_members:
-- hanya orang yang menjawab "ikut" dan menyalakan "Profilku terlihat member
-- lain" (profile_public), tanpa si pemanggil sendiri. Kontak dan jenis member
-- tidak pernah ikut. Hanya member dan pengurus PB itu yang mendapat isinya;
-- orang lain mendapat daftar kosong. Jumlahnya tetap dari event_going_count.
-- Aman dijalankan ulang.

begin;

create or replace function public.event_public_goers(p_event text)
returns table (
  name text, level text, area text, weekdays smallint[], avatar_url text
)
language sql
stable
security definer
set search_path = ''
as $$
  select p.name, p.level, p.area, p.weekdays, p.avatar_url
  from public.rsvps r
  join public.members m on m.id = r.member_id
  join public.profiles p on p.id = m.user_id
  where r.event_id = p_event
    and r.status = 'ikut'
    and m.archived_at is null
    and p.profile_public
    and p.id <> auth.uid()
    and (
      public.is_pb_member(public.event_pb(p_event))
      or public.is_pb_manager(public.event_pb(p_event))
    )
  order by p.name;
$$;

revoke all on function public.event_public_goers(text) from public, anon;
grant execute on function public.event_public_goers(text) to authenticated;

commit;
