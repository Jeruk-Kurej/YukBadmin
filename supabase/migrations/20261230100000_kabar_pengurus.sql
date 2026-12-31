-- Notifikasi HP untuk pengurus, dan kabar balik untuk pemain (30 Desember 2026).
--
-- Pengurus dikabari saat ada yang minta gabung, mengirim bukti transfer, atau
-- batal setelah bayar. Pemain dikabari saat permintaan gabungnya dijawab dan
-- saat pengurus mengikutkannya ke sesi. Kalimatnya sama dengan yang dibuat app
-- (`managerAlertText` dan `playerNotices`), dan yang mengerjakannya sendiri
-- tidak dikabari.
-- Aman dijalankan ulang.

begin;

-- "latihan rutin Rabu, 30 Desember 2026". Judul bawaan ditulis kecil di tengah
-- kalimat, judul buatan pengurus tidak diubah.
create or replace function public.nama_sesi(p_title text, p_start timestamptz)
returns text
language sql
stable
set search_path = ''
as $$
  select case when p_title ~ '^(Latihan rutin|Sparing|Main bareng)$'
           then lower(left(p_title, 1)) || substr(p_title, 2)
           else p_title end
    || ' ' || public.tanggal_id(p_start);
$$;

-- Ke semua pengurus aktif satu PB, selain yang sedang mengerjakannya.
create or replace function public.push_pb_managers(
  p_pb text, p_topic text, p_title text, p_body text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
begin
  for r in
    select user_id from public.pb_managers
     where pb_id = p_pb and status = 'aktif' and user_id is not null
       and user_id is distinct from auth.uid()
  loop
    perform public.push_manager_news(r.user_id, p_topic, p_title, p_body);
  end loop;
end;
$$;

-- ---------------------------------------------------------------------------
-- Permintaan gabung
-- ---------------------------------------------------------------------------

create or replace function public.join_requests_push()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_pb text;
  v_waiting integer;
begin
  select name into v_pb from public.pbs where id = new.pb_id;
  if tg_op = 'INSERT' then
    select count(*) into v_waiting from public.join_requests
     where pb_id = new.pb_id and status = 'menunggu';
    perform public.push_pb_managers(
      new.pb_id, 'gabung|' || new.pb_id,
      case when v_waiting > 1 then format('%s orang mau gabung %s 🏸', v_waiting, v_pb)
           else format('%s mau gabung %s 🏸', new.name, v_pb) end,
      case when v_waiting > 1 then format('Terbaru dari %s. Terima atau tolak di app.', new.name)
           else 'Lihat dulu levelnya, lalu terima atau tolak.' end
    );
  elsif new.status = 'diterima' then
    perform public.push_manager_news(
      new.user_id, 'diterima|' || new.pb_id, format('Kamu diterima di %s 🎉', v_pb),
      'Jadwal dan iurannya sudah ada di PB-ku.');
  elsif new.status = 'ditolak' then
    perform public.push_manager_news(
      new.user_id, 'ditolak|' || new.pb_id, format('Permintaan ke %s belum diterima', v_pb),
      'Tanya dulu ke pengurusnya, lalu kirim lagi.');
  end if;
  return null;
end;
$$;

drop trigger if exists join_requests_push_new on public.join_requests;
create trigger join_requests_push_new after insert on public.join_requests
  for each row when (new.status = 'menunggu')
  execute function public.join_requests_push();
drop trigger if exists join_requests_push_answer on public.join_requests;
create trigger join_requests_push_answer after update of status on public.join_requests
  for each row when (old.status = 'menunggu' and new.status in ('diterima', 'ditolak'))
  execute function public.join_requests_push();

-- ---------------------------------------------------------------------------
-- Diikutkan pengurus
-- ---------------------------------------------------------------------------

-- Kapan pengurus mengikutkan member ini. Kosong kalau menjawab sendiri.
alter table public.rsvps add column if not exists added_at timestamptz;

-- Sama dengan versi di 20261207090000_daftar_tunggu.sql, ditambah added_at.
-- Nilainya selalu diisi di sini, tidak pernah dari app.
create or replace function public.rsvps_before_write()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_was text := case when tg_op = 'UPDATE' then old.status end;
begin
  if new.status = 'tunggu' then
    if v_was is distinct from 'tunggu' then
      new.queued_at := now();
    else
      new.queued_at := coalesce(new.queued_at, old.queued_at, now());
    end if;
    new.promoted_at := null;
  else
    new.queued_at := null;
    if new.status = 'ikut' and v_was = 'tunggu' then
      new.promoted_at := now();
    elsif new.status <> 'ikut' then
      new.promoted_at := null;
    end if;
  end if;

  if new.status = v_was or (v_was = 'tunggu' and new.status = 'ikut') then
    -- Tidak berubah, atau gilirannya tiba dari daftar tunggu.
    new.added_at := old.added_at;
  elsif new.status in ('ikut', 'tunggu')
        and public.is_pb_manager(public.event_pb(new.event_id))
        and not public.is_member_self(new.member_id) then
    new.added_at := now();
  else
    new.added_at := null;
  end if;
  return new;
end;
$$;

create or replace function public.rsvps_push_added()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  ev public.session_events;
  v_user uuid;
  v_pb text;
begin
  if tg_op = 'UPDATE' and new.added_at is not distinct from old.added_at then
    return null;
  end if;
  select * into ev from public.session_events where id = new.event_id;
  if ev.start_at <= now() then
    return null;
  end if;
  select m.user_id, p.name into v_user, v_pb
    from public.members m join public.pbs p on p.id = m.pb_id
   where m.id = new.member_id;
  if v_user is null then
    return null;
  end if;
  perform public.push_manager_news(
    v_user, format('ikut|%s|%s', ev.pb_id, ev.id),
    case when new.status = 'tunggu' then format('Kamu masuk daftar tunggu %s', v_pb)
         else format('Kamu diikutkan main di %s 🏸', v_pb) end,
    format('%s %s, %s di %s. Tidak bisa? Ubah di app.', ev.title,
      public.tanggal_id(ev.start_at),
      to_char(ev.start_at at time zone 'Asia/Jakarta', 'HH24.MI'), ev.venue)
  );
  return null;
end;
$$;

drop trigger if exists rsvps_push_added on public.rsvps;
create trigger rsvps_push_added after insert or update on public.rsvps
  for each row when (new.added_at is not null)
  execute function public.rsvps_push_added();

-- ---------------------------------------------------------------------------
-- Bukti transfer dan pembatalan
-- ---------------------------------------------------------------------------

create or replace function public.dues_push_managers()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_pb text;
  v_pb_name text;
  v_member text;
  v_session text;
  v_waiting integer;
begin
  select p.id, p.name, public.nama_sesi(e.title, e.start_at)
    into v_pb, v_pb_name, v_session
    from public.session_events e join public.pbs p on p.id = e.pb_id
   where e.id = new.event_id;
  select name into v_member from public.members where id = new.member_id;

  if new.proof_status = 'menunggu' and new.refund_status is null and not new.paid
     and (tg_op = 'INSERT' or old.proof_path is distinct from new.proof_path
          or old.proof_status is distinct from 'menunggu')
     -- Satu transfer untuk beberapa sesi: dikabarkan sekali.
     and not exists (
       select 1 from public.dues d
        where d.member_id = new.member_id and d.event_id <> new.event_id
          and d.proof_status = 'menunggu' and not d.paid
          and public.proof_file(d.proof_path) = public.proof_file(new.proof_path)
     ) then
    select count(*) into v_waiting from public.dues
     where event_id = new.event_id and proof_status = 'menunggu'
       and not paid and refund_status is null;
    perform public.push_pb_managers(
      v_pb, format('bukti|%s|%s', v_pb, new.event_id),
      case when v_waiting > 1 then format('%s bukti transfer menunggu dicek 💸', v_waiting)
           else format('%s sudah transfer 💸', v_member) end,
      format('%s: cek bukti iuran %s.', v_pb_name, v_session)
    );
  end if;

  -- Yang diputuskan pengurus sendiri tidak dikabarkan ke pengurus lain.
  if tg_op = 'UPDATE' and new.refund_status is distinct from old.refund_status
     and new.refund_status in ('perlu', 'diajukan')
     and not public.is_pb_manager(v_pb) then
    perform public.push_pb_managers(
      v_pb, format('batal|%s|%s|%s', v_pb, new.event_id, new.member_id),
      case when new.refund_status = 'perlu' then format('%s batal ikut', v_member)
           else format('%s minta uangnya kembali', v_member) end,
      case when new.refund_status = 'perlu' then
        format('%s: kembalikan %s untuk %s.', v_pb_name,
          public.rupiah(case when new.paid then new.amount else new.received end), v_session)
      else format('%s: %s. Setujui atau tolak di app.', v_pb_name, v_session) end
    );
  end if;
  return null;
end;
$$;

drop trigger if exists dues_push_managers on public.dues;
create trigger dues_push_managers
  after insert or update of proof_status, proof_path, refund_status on public.dues
  for each row execute function public.dues_push_managers();

revoke all on function
  public.push_pb_managers(text, text, text, text),
  public.join_requests_push(),
  public.rsvps_before_write(),
  public.rsvps_push_added(),
  public.dues_push_managers()
from public, anon, authenticated;
revoke all on function public.nama_sesi(text, timestamptz) from public, anon;

commit;
