-- Undangan pengurus lewat app.
--
-- Pemilik PB memilih member yang sudah punya akun. Undangannya tampil di
-- halaman Notifikasi orang itu dengan tombol Terima dan Tolak, dan masuk ke
-- HP-nya sebagai notifikasi. Sebelum ini undangan hanya dicatat dengan nomor
-- WhatsApp dan tidak ada cara menerimanya.
--
-- - Hanya pemilik yang mengundang dan mengeluarkan pengurus.
-- - Undangan yang ditolak tetap tercatat supaya pemilik PB tahu, sampai dia
--   menghapusnya atau mengundang orang lain. Orangnya tetap member biasa.
-- - Member yang keluar dari PB kehilangan undangannya.
-- - Akun yang dihapus membawa undangannya (pb_managers.user_id on delete
--   cascade).
--
-- Jalankan setelah 20261225090000_hapus_akun.sql. Aman dijalankan ulang.

begin;

-- Kapan undangannya dijawab. Masih "diundang" tetapi sudah dijawab berarti
-- ditolak: status baru akan membuat app versi lama gagal membaca datanya.
alter table public.pb_managers add column if not exists answered_at timestamptz;

-- Undangan hanya dibuat lewat invite_manager, supaya selalu untuk member yang
-- punya akun, dan hanya dijawab lewat answer_manager_invite.
drop policy if exists yb_pb_managers_insert on public.pb_managers;
drop policy if exists yb_pb_managers_update on public.pb_managers;

-- Siapa yang sedang diundang dan siapa yang menolak bukan urusan member lain.
drop policy if exists yb_pb_managers_select on public.pb_managers;
create policy yb_pb_managers_select on public.pb_managers
  for select to authenticated
  using (
    user_id = (select auth.uid())
    or public.is_pb_manager(pb_id)
    or (status = 'aktif' and public.is_pb_member(pb_id))
  );

-- App tidak mendengarkan tabel pengurus, tetapi mendengarkan member. Baris
-- member orang ini ditulis ulang tanpa diubah, jadi app-nya dan app pemilik PB
-- yang sedang terbuka langsung memuat ulang. App versi lama ikut kebagian.
create or replace function public.pb_managers_changed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.members set type = type
   where pb_id = coalesce(new.pb_id, old.pb_id)
     and user_id = coalesce(new.user_id, old.user_id);
  return null;
end;
$$;

drop trigger if exists pb_managers_changed on public.pb_managers;
create trigger pb_managers_changed
  after insert or update or delete on public.pb_managers
  for each row execute function public.pb_managers_changed();

-- Undangan tidak boleh diterima oleh orang yang sudah dikeluarkan dari PB.
-- Member yang masih punya catatan uang tidak dihapus, hanya diarsipkan.
create or replace function public.members_drop_invite()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and new.archived_at is null and new.user_id = old.user_id then
    return null;
  end if;
  delete from public.pb_managers
   where pb_id = old.pb_id and user_id = old.user_id and status = 'diundang';
  return null;
end;
$$;

drop trigger if exists members_drop_invite on public.members;
create trigger members_drop_invite
  after delete or update of archived_at, user_id on public.members
  for each row when (old.user_id is not null)
  execute function public.members_drop_invite();

-- Notifikasi HP untuk satu akun. Memakai jenis "iuran" karena itulah jenis yang
-- ditampilkan fungsi pengirim sebagai notifikasi; topiknya sendiri, jadi tidak
-- menggantikan pengingat iuran.
create or replace function public.push_manager_news(
  p_user uuid, p_topic text, p_title text, p_body text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
begin
  if not exists (select 1 from public.push_devices where user_id = p_user) then
    return;
  end if;
  insert into public.push_queue (user_id, kind, topic, title, body)
  values (p_user, 'iuran', p_topic, p_title, p_body)
  returning id into v_id;
  perform public.dispatch_push(v_id);
exception when others then
  -- Kabarnya tetap tampil di app.
  raise warning 'Notifikasi pengurus gagal disiapkan: %', sqlerrm;
end;
$$;

revoke all on function
  public.pb_managers_changed(),
  public.members_drop_invite(),
  public.push_manager_news(uuid, text, text, text)
from public, anon, authenticated;

-- Mengundang satu member jadi pengurus. Mengembalikan id undangannya, juga
-- kalau orang ini memang sedang diundang.
create or replace function public.invite_manager(p_pb text, p_member text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  m public.members;
  g public.pb_managers;
  p public.pbs;
  v_id uuid;
begin
  if not public.is_pb_owner(p_pb) then
    raise exception 'Hanya pemilik PB yang bisa mengundang pengurus.' using errcode = '42501';
  end if;
  select * into m from public.members
   where id = p_member and pb_id = p_pb and archived_at is null;
  if not found then
    raise exception 'Member ini sudah tidak ada di PB-mu.' using errcode = 'P0002';
  end if;
  if m.user_id is null then
    raise exception 'Member ini belum punya akun YukBadmin.' using errcode = 'P0001';
  end if;
  select * into g from public.pb_managers where pb_id = p_pb and user_id = m.user_id;
  if g.status = 'aktif' then
    raise exception '% sudah jadi pengurus.', g.name using errcode = 'P0001';
  end if;
  if g.id is not null and g.answered_at is null then
    return g.id;
  end if;

  -- Yang menolak tidak memakan tempat. Undangan lama untuk nomor yang sama
  -- tidak pernah bisa diterima.
  delete from public.pb_managers
   where pb_id = p_pb and status = 'diundang'
     and (answered_at is not null or (user_id is null and whatsapp = m.whatsapp));
  insert into public.pb_managers (pb_id, user_id, role, status, name, whatsapp)
  values (
    p_pb, m.user_id, 'pengurus', 'diundang',
    case when char_length(m.name) between 2 and 80 then m.name else 'Pengurus baru' end,
    m.whatsapp
  )
  -- Tombolnya tertekan dari dua HP sekaligus.
  on conflict (pb_id, user_id) do update set name = excluded.name
  returning id into v_id;

  -- Undangan yang dibatalkan lalu dikirim lagi tidak membunyikan HP-nya
  -- berkali-kali. Di app tetap tampil.
  if not exists (
    select 1 from public.push_queue q
     where q.user_id = m.user_id and q.topic = 'undangan|' || p_pb
       and q.created_at > now() - interval '20 hours'
       and coalesce(q.sent, 1) > 0
  ) then
    select * into p from public.pbs where id = p_pb;
    perform public.push_manager_news(
      m.user_id, 'undangan|' || p_pb,
      'Kamu diajak jadi pengurus 🏸',
      format('%s mengajakmu ikut mengurus %s. Buka app untuk menjawab.',
        -- Nama pemilik baru belum ditampilkan sebelum dia mengisi nomornya.
        case when p.manager_whatsapp = '' then 'Pemilik' else p.manager_name end, p.name)
    );
  end if;
  return v_id;
end;
$$;

-- Menjawab undangan pengurus untuk akun yang sedang masuk.
create or replace function public.answer_manager_invite(p_pb text, p_accept boolean)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  g public.pb_managers;
  p public.pbs;
begin
  select * into g from public.pb_managers
   where pb_id = p_pb and user_id = auth.uid() and role = 'pengurus'
     for update;
  if g.answered_at is not null and p_accept = (g.status = 'aktif') then
    -- Tertekan dua kali, atau jawaban pertamanya tidak sampai ke HP.
    return;
  end if;
  if g.status is distinct from 'diundang' or g.answered_at is not null then
    raise exception 'Undangan ini sudah tidak berlaku.' using errcode = 'P0002';
  end if;

  update public.pb_managers
     set status = case when p_accept then 'aktif' else status end, answered_at = now()
   where id = g.id;

  select * into p from public.pbs where id = p_pb;
  perform public.push_manager_news(
    p.owner_id, format('jawaban|%s|%s', p_pb, g.user_id),
    case when p_accept
      then format('%s sekarang pengurus 🎉', g.name)
      else format('%s belum bisa jadi pengurus', g.name)
    end,
    case when p_accept
      then format('Sekarang kalian mengurus %s bersama.', p.name)
      else format('Kamu bisa mengajak member lain di %s.', p.name)
    end
  );
end;
$$;

revoke all on function
  public.invite_manager(text, text),
  public.answer_manager_invite(text, boolean)
from public, anon;
grant execute on function
  public.invite_manager(text, text),
  public.answer_manager_invite(text, boolean)
to authenticated;

-- Calon pemilik sebuah PB selain p_owner, dari yang paling berhak. Sama dengan
-- di 20261225090000_hapus_akun.sql, tetapi yang sedang diundang dikenali dari
-- akunnya. Undangan lama yang belum tertaut ke akun masih dari nomornya.
create or replace function public.pb_successors(p_pb text, p_owner uuid)
returns table (
  user_id uuid, name text, photo_url text, role text, since timestamptz, place bigint
)
language sql
stable
security definer
set search_path = ''
as $$
  with candidates as (
    select m.user_id, m.name, 'pengurus' as role, m.created_at as since, 1 as rank
      from public.pb_managers m
     where m.pb_id = p_pb and m.status = 'aktif' and m.user_id is not null
    union all
    select m.user_id, m.name,
           case when i.id is null then m.type else 'pengurus' end,
           m.created_at,
           case when i.id is not null then 2 when m.type = 'tetap' then 3 else 4 end
      from public.members m
      left join public.pb_managers i
        on i.pb_id = m.pb_id and i.status = 'diundang' and i.answered_at is null
       and (i.user_id = m.user_id or (i.user_id is null and i.whatsapp = m.whatsapp))
     where m.pb_id = p_pb and m.user_id is not null and m.archived_at is null
  ), best as (
    select distinct on (c.user_id) c.*
      from candidates c
     where c.user_id <> p_owner
     order by c.user_id, c.rank, c.since
  )
  select b.user_id, b.name, p.avatar_url, b.role, b.since,
         row_number() over (order by b.rank, b.since, b.user_id)
    from best b
    left join public.profiles p on p.id = b.user_id
   order by 6;
$$;

commit;
