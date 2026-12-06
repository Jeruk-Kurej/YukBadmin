-- Pengurus aktif (pemilik maupun pengurus undangan) otomatis tercatat
-- sebagai member PB-nya, supaya PB itu muncul di PB-ku dan pengurus bisa
-- ikut sesi seperti member lain.
--
-- - Jenis member: tetap kalau PB menerima member tetap, kalau tidak insidental.
-- - Sudah jadi member: tidak diubah.
-- - Member yang kemudian dihapus pengurus dari daftar member tidak
--   ditambahkan lagi, kecuali status pengurusnya berubah lagi.

begin;

create or replace function public.pb_manager_join_as_member()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status = 'aktif' and new.user_id is not null
     and (tg_op = 'INSERT'
          or old.status is distinct from new.status
          or old.user_id is distinct from new.user_id) then
    insert into public.members (pb_id, user_id, name, type, whatsapp)
    select new.pb_id, new.user_id, new.name,
           case when 'tetap' = any (p.member_types) then 'tetap' else 'insidental' end,
           new.whatsapp
    from public.pbs p
    where p.id = new.pb_id
    on conflict (pb_id, user_id) do nothing;
  end if;
  return null;
end;
$$;

revoke all on function public.pb_manager_join_as_member() from public;

drop trigger if exists pb_managers_join_member on public.pb_managers;
create trigger pb_managers_join_member
  after insert or update of status, user_id on public.pb_managers
  for each row execute function public.pb_manager_join_as_member();

-- Pengurus aktif yang sudah ada sebelum aturan ini.
insert into public.members (pb_id, user_id, name, type, whatsapp)
select m.pb_id, m.user_id, m.name,
       case when 'tetap' = any (p.member_types) then 'tetap' else 'insidental' end,
       m.whatsapp
from public.pb_managers m
join public.pbs p on p.id = m.pb_id
where m.status = 'aktif' and m.user_id is not null
on conflict (pb_id, user_id) do nothing;

commit;
