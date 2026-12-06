-- Daftar tunggu sesi. Pengurus boleh mengisi kuota pemain per sesi. Kalau
-- kuota penuh, member yang menjawab ikut masuk daftar tunggu (status
-- 'tunggu', tanpa tagihan). Begitu ada yang batal ikut, atau kuota ditambah,
-- antrean terdepan otomatis menjadi ikut dan ditagih seperti biasa.
-- Sama dengan SessionEvent.confirm, cancel, dan fillFromWaitlist di app.

begin;

-- Kuota pemain per sesi. Null berarti tanpa batas.
alter table public.session_events
  add column if not exists quota integer;
alter table public.session_events
  drop constraint if exists session_events_quota_check;
alter table public.session_events
  add constraint session_events_quota_check
  check (quota is null or quota between 1 and 200);

-- Waktu masuk daftar tunggu (urutan antrean) dan waktu otomatis masuk dari
-- daftar tunggu (untuk pemberitahuan di app member).
alter table public.rsvps
  add column if not exists queued_at timestamptz,
  add column if not exists promoted_at timestamptz;

-- Batasan status lama tidak bernama; cari lewat isinya lalu hapus.
do $$
declare
  c record;
begin
  for c in
    select conname from pg_constraint
    where conrelid = 'public.rsvps'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) like '%tidak%'
  loop
    execute format('alter table public.rsvps drop constraint %I', c.conname);
  end loop;
end;
$$;

alter table public.rsvps
  add constraint rsvps_status_check
  check (status in ('ikut', 'tidak', 'tunggu'));

-- Mengisi queued_at dan promoted_at, juga saat pengurus menulis langsung.
create or replace function public.rsvps_before_write()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.status = 'tunggu' then
    if tg_op = 'INSERT' or old.status is distinct from 'tunggu' then
      new.queued_at := now();
    else
      new.queued_at := coalesce(new.queued_at, old.queued_at, now());
    end if;
    new.promoted_at := null;
  else
    new.queued_at := null;
    if new.status = 'ikut' and tg_op = 'UPDATE' and old.status = 'tunggu' then
      new.promoted_at := now();
    elsif new.status <> 'ikut' then
      new.promoted_at := null;
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists rsvps_before_write on public.rsvps;
create trigger rsvps_before_write
  before insert or update on public.rsvps
  for each row execute function public.rsvps_before_write();

-- Tagihan untuk member yang menjadi ikut. Sama dengan SessionEvent._admit:
-- bayar sebelum main langsung ditagih; kalau sebelumnya batal, urusan
-- pengembaliannya dibatalkan.
create or replace function public.rsvp_admit_dues(p_event text, p_member text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  ev public.session_events;
  pb public.pbs;
  d public.dues;
  before_play boolean;
begin
  select * into ev from public.session_events where id = p_event;
  select * into pb from public.pbs where id = ev.pb_id;
  before_play := coalesce(pb.dues_system ->> 'timing', 'sebelum') = 'sebelum';

  select * into d from public.dues
    where event_id = p_event and member_id = p_member for update;
  if not found then
    if before_play then
      insert into public.dues (event_id, member_id, amount)
      values (p_event, p_member, pb.fee_per_session);
    end if;
  elsif d.refund_status = 'selesai' then
    -- Uang sudah kembali: tagihan dibuat ulang dari awal.
    delete from public.dues where event_id = p_event and member_id = p_member;
    if before_play then
      insert into public.dues (event_id, member_id, amount)
      values (p_event, p_member, pb.fee_per_session);
    end if;
  else
    update public.dues set
      cancelled_at = null,
      refund_status = null, refund_cancelled_at = null, refund_reason = null,
      refund_requested = false, refund_rejected = false, refund_done_at = null
    where event_id = p_event and member_id = p_member;
  end if;
end;
$$;

-- Memasukkan antrean terdepan selama kuota masih ada. Baris sesi dikunci
-- supaya dua pembatalan bersamaan tidak memasukkan orang yang sama dua kali.
create or replace function public.fill_waitlist(p_event text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  ev public.session_events;
  going integer;
  nxt text;
begin
  select * into ev from public.session_events where id = p_event for update;
  if not found or ev.start_at <= now() then
    return;
  end if;
  loop
    select count(*)::integer into going from public.rsvps
      where event_id = p_event and status = 'ikut';
    exit when ev.quota is not null and going >= ev.quota;
    select member_id into nxt from public.rsvps
      where event_id = p_event and status = 'tunggu'
      order by queued_at nulls last, member_id
      limit 1;
    exit when nxt is null;
    update public.rsvps set status = 'ikut', updated_at = now()
      where event_id = p_event and member_id = nxt;
    perform public.rsvp_admit_dues(p_event, nxt);
    nxt := null;
  end loop;
end;
$$;

-- Ada yang berhenti ikut (batal, jawaban dihapus, atau member dihapus):
-- isi tempatnya dari daftar tunggu.
create or replace function public.rsvps_after_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if old.status = 'ikut' and (tg_op = 'DELETE' or new.status <> 'ikut') then
    perform public.fill_waitlist(old.event_id);
  end if;
  return null;
end;
$$;

drop trigger if exists rsvps_fill_waitlist on public.rsvps;
create trigger rsvps_fill_waitlist
  after update of status or delete on public.rsvps
  for each row execute function public.rsvps_after_change();

-- Kuota diubah pengurus: kalau bertambah, antrean masuk. Yang sudah ikut
-- tidak dikeluarkan walaupun kuota dikurangi.
create or replace function public.session_events_after_quota()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.fill_waitlist(new.id);
  return null;
end;
$$;

drop trigger if exists session_events_fill_waitlist on public.session_events;
create trigger session_events_fill_waitlist
  after update of quota on public.session_events
  for each row
  when (new.quota is distinct from old.quota)
  execute function public.session_events_after_quota();

-- Konfirmasi ikut atau tidak ikut untuk sesi mendatang, sekarang dengan
-- kuota dan daftar tunggu.
create or replace function public.member_set_rsvp(p_event text, p_status text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  ev public.session_events;
  pb public.pbs;
  me text;
  cur text;
  going integer;
  d public.dues;
  cancel_hours integer;
begin
  if auth.uid() is null then
    raise exception 'Masuk dulu untuk menjawab.' using errcode = '28000';
  end if;
  if p_status not in ('ikut', 'tidak') then
    raise exception 'Jawaban tidak dikenal.' using errcode = '22023';
  end if;
  -- Dikunci supaya hitungan kuota tidak bentrok dengan jawaban lain.
  select * into ev from public.session_events where id = p_event for update;
  if not found then
    raise exception 'Sesi tidak ditemukan.' using errcode = 'P0002';
  end if;
  me := public.my_member_id(ev.pb_id);
  if me is null then
    raise exception 'Kamu bukan member PB ini.' using errcode = '42501';
  end if;
  if ev.start_at <= now() then
    raise exception 'Sesi sudah dimulai.' using errcode = '22023';
  end if;
  select * into pb from public.pbs where id = ev.pb_id;
  cancel_hours := coalesce((pb.dues_system ->> 'cancelHours')::integer, 24);
  select status into cur from public.rsvps
    where event_id = p_event and member_id = me;

  if p_status = 'ikut' then
    if cur = 'ikut' then
      return;
    end if;
    select count(*)::integer into going from public.rsvps
      where event_id = p_event and status = 'ikut';
    if ev.quota is not null and going >= ev.quota then
      -- Kuota penuh: masuk daftar tunggu tanpa tagihan.
      insert into public.rsvps (event_id, member_id, status, updated_at)
      values (p_event, me, 'tunggu', now())
      on conflict (event_id, member_id)
        do update set status = 'tunggu', updated_at = now();
      return;
    end if;
    insert into public.rsvps (event_id, member_id, status, updated_at)
    values (p_event, me, 'ikut', now())
    on conflict (event_id, member_id)
      do update set status = 'ikut', updated_at = now();
    perform public.rsvp_admit_dues(p_event, me);
    return;
  end if;

  -- Tidak ikut. Trigger rsvps_fill_waitlist mengisi tempat yang kosong.
  insert into public.rsvps (event_id, member_id, status, updated_at)
  values (p_event, me, 'tidak', now())
  on conflict (event_id, member_id)
    do update set status = 'tidak', updated_at = now();
  if cur = 'tunggu' then
    -- Hanya keluar dari antrean; belum pernah ditagih.
    return;
  end if;

  select * into d from public.dues
    where event_id = p_event and member_id = me for update;
  if found and d.refund_status is null then
    if d.paid then
      update public.dues set
        refund_status = case
          when ev.start_at - now() >= make_interval(hours => cancel_hours)
            then 'perlu'
          else 'tidakKembali' end,
        refund_cancelled_at = now()
      where event_id = p_event and member_id = me;
    elsif d.proof_status = 'menunggu' then
      update public.dues set cancelled_at = now()
      where event_id = p_event and member_id = me;
    elsif d.cancelled_at is null then
      delete from public.dues where event_id = p_event and member_id = me;
    end if;
  end if;
end;
$$;

-- Urutan member ini di daftar tunggu sesi (mulai dari 1), tanpa nama orang
-- lain. Null kalau tidak sedang menunggu.
create or replace function public.event_wait_position(p_event text)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  with q as (
    select member_id,
      row_number() over (order by queued_at nulls last, member_id) as pos
    from public.rsvps
    where event_id = p_event and status = 'tunggu'
  )
  select q.pos::integer from q
  where q.member_id = public.my_member_id(public.event_pb(p_event));
$$;

-- Fungsi pembantu hanya dipanggil dari trigger dan fungsi lain.
revoke execute on function
  public.rsvps_before_write(),
  public.rsvp_admit_dues(text, text),
  public.fill_waitlist(text),
  public.rsvps_after_change(),
  public.session_events_after_quota()
from public, anon, authenticated;

revoke execute on function public.event_wait_position(text) from public, anon;
grant execute on function
  public.member_set_rsvp(text, text),
  public.event_wait_position(text)
to authenticated;

commit;
