-- Permintaan gabung PB lewat app (29 November 2026).
--
-- Pemain mengirim permintaan dari Detail PB setelah sepakat lewat WhatsApp
-- (atau karena sudah lama main di PB itu). Pengurus menerima dengan memilih
-- member baru atau menautkan ke catatan member yang sudah ada, supaya tidak
-- ada nama dobel. Ini satu-satunya cara catatan member tertaut ke akun.
-- Aman dijalankan ulang.

begin;

create table if not exists public.join_requests (
  id text primary key default public.new_id('jr'),
  pb_id text not null references public.pbs (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade default auth.uid(),
  name text not null check (char_length(name) between 1 and 80),
  whatsapp text not null check (whatsapp ~ '^62[0-9]{8,13}$'),
  level text check (level is null or level in ('f', 'e', 'd', 'c', 'b', 'a', 's')),
  status text not null default 'menunggu'
    check (status in ('menunggu', 'diterima', 'ditolak', 'dibatalkan')),
  member_id text references public.members (id) on delete set null,
  created_at timestamptz not null default now(),
  decided_at timestamptz
);

create unique index if not exists join_requests_satu_menunggu
  on public.join_requests (pb_id, user_id) where status = 'menunggu';
create index if not exists join_requests_pb_idx on public.join_requests (pb_id, status);

-- Apakah PB punya pengurus aktif. Security definer: pemain biasa tidak boleh
-- membaca pb_managers, tetapi perlu tahu PB ini bisa menerima permintaan.
create or replace function public.pb_has_active_manager(p_pb text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.pb_managers where pb_id = p_pb and status = 'aktif'
  );
$$;
revoke all on function public.pb_has_active_manager(text) from public;
grant execute on function public.pb_has_active_manager(text) to anon, authenticated;

alter table public.join_requests enable row level security;
grant select, insert on public.join_requests to authenticated;

drop policy if exists yb_join_requests_select on public.join_requests;
create policy yb_join_requests_select on public.join_requests
  for select to authenticated
  using (user_id = auth.uid() or public.is_pb_manager(pb_id));

-- Hanya untuk diri sendiri, berstatus menunggu, ke PB yang punya pengurus
-- aktif, dan belum tertaut sebagai member PB itu.
drop policy if exists yb_join_requests_insert on public.join_requests;
create policy yb_join_requests_insert on public.join_requests
  for insert to authenticated
  with check (
    user_id = auth.uid()
    and status = 'menunggu'
    and member_id is null
    and decided_at is null
    and public.my_member_id(pb_id) is null
    and public.pb_has_active_manager(pb_id)
  );

-- Perubahan status hanya lewat fungsi di bawah.

create or replace function public.cancel_join_request(p_request text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.join_requests
     set status = 'dibatalkan', decided_at = now()
   where id = p_request and user_id = auth.uid() and status = 'menunggu';
  if not found then
    raise exception 'Permintaan tidak ditemukan atau sudah diputuskan.' using errcode = 'P0002';
  end if;
end;
$$;

create or replace function public.decline_join_request(p_request text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.join_requests;
begin
  select * into r from public.join_requests where id = p_request for update;
  if not found or r.status <> 'menunggu' then
    raise exception 'Permintaan tidak ditemukan atau sudah diputuskan.' using errcode = 'P0002';
  end if;
  if not public.is_pb_manager(r.pb_id) then
    raise exception 'Hanya pengurus PB ini yang bisa menolak.' using errcode = '42501';
  end if;
  update public.join_requests set status = 'ditolak', decided_at = now() where id = p_request;
end;
$$;

-- p_member diisi: tautkan ke catatan member yang sudah ada (harus milik PB
-- yang sama dan belum tertaut). Kosong: buat member baru berjenis p_type.
-- Mengembalikan id member.
create or replace function public.accept_join_request(
  p_request text,
  p_member text default null,
  p_type text default 'insidental'
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.join_requests;
  m public.members;
  member text;
begin
  select * into r from public.join_requests where id = p_request for update;
  if not found or r.status <> 'menunggu' then
    raise exception 'Permintaan tidak ditemukan atau sudah diputuskan.' using errcode = 'P0002';
  end if;
  if not public.is_pb_manager(r.pb_id) then
    raise exception 'Hanya pengurus PB ini yang bisa menerima.' using errcode = '42501';
  end if;
  if exists (
    select 1 from public.members
    where pb_id = r.pb_id and user_id = r.user_id and archived_at is null
  ) then
    raise exception 'Pemain ini sudah tertaut sebagai member.' using errcode = '23505';
  end if;

  if p_member is not null then
    select * into m from public.members where id = p_member for update;
    if not found or m.pb_id <> r.pb_id or m.archived_at is not null then
      raise exception 'Catatan member tidak ditemukan di PB ini.' using errcode = 'P0002';
    end if;
    if m.user_id is not null then
      raise exception 'Catatan member ini sudah tertaut ke akun lain.' using errcode = '23505';
    end if;
    update public.members
       set user_id = r.user_id,
           whatsapp = coalesce(whatsapp, r.whatsapp),
           level = coalesce(level, r.level)
     where id = p_member;
    member := p_member;
  else
    if p_type not in ('tetap', 'insidental') then
      raise exception 'Jenis member tidak dikenal.' using errcode = '22023';
    end if;
    insert into public.members (pb_id, user_id, name, type, level, whatsapp)
    values (r.pb_id, r.user_id, r.name, p_type, r.level, r.whatsapp)
    returning id into member;
  end if;

  update public.join_requests
     set status = 'diterima', member_id = member, decided_at = now()
   where id = p_request;
  return member;
end;
$$;

revoke all on function public.cancel_join_request(text) from public, anon;
revoke all on function public.decline_join_request(text) from public, anon;
revoke all on function public.accept_join_request(text, text, text) from public, anon;
grant execute on function public.cancel_join_request(text) to authenticated;
grant execute on function public.decline_join_request(text) to authenticated;
grant execute on function public.accept_join_request(text, text, text) to authenticated;

-- Penautan member ke akun hanya lewat accept_join_request. Sebelumnya
-- pengurus bisa mengisi user_id member yang belum tertaut dengan akun siapa
-- pun. Insert member yang langsung tertaut sudah ditolak RLS.
create or replace function public.members_guard_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user in ('authenticated', 'anon') then
    new.pb_id := old.pb_id;
    -- accept_join_request berjalan sebagai pemilik fungsi, jadi tidak
    -- terkena penjaga ini.
    new.user_id := old.user_id;
  end if;
  return new;
end;
$$;

commit;
