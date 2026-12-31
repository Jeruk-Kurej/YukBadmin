-- Uang per sesi: isi iuran, biaya pelatih, pengeluaran, dan bayar dulu.
--
-- 1. pbs.courts, pbs.fee_covers, pbs.coach_fee: jumlah lapangan bawaan, yang
--    sudah termasuk iuran, dan biaya pelatih per orang. Kosong artinya
--    pengurus belum mengisinya, jadi app tidak menebak.
-- 2. session_events.coach_fee: biaya pelatih satu sesi. Kosong artinya tanpa
--    pelatih, 0 artinya sudah termasuk iuran.
-- 3. session_expenses: pengeluaran tiap sesi. Hanya untuk pengurus PB-nya.
-- 4. Pilihan "Harus bayar dulu" di Sistem iuran (dues_system.payFirst): member
--    baru tercatat ikut setelah mengirim bukti bayarnya.
--
-- Aman dijalankan ulang. Jalankan setelah 20261230100000_kabar_pengurus.sql.

begin;

-- ---------------------------------------------------------------------------
-- Profil PB dan sesinya
-- ---------------------------------------------------------------------------

alter table public.pbs
  add column if not exists courts smallint
    check (courts between 1 and 20),
  add column if not exists fee_covers text[]
    check (fee_covers <@ array['lapangan', 'shuttlecock']),
  add column if not exists coach_fee integer
    check (coach_fee between 0 and 5000000);

alter table public.session_events
  add column if not exists coach_fee integer
    check (coach_fee between 0 and 5000000);

comment on column public.pbs.courts is
  'Jumlah lapangan bawaan tiap sesi. Kosong kalau belum diisi.';
comment on column public.pbs.fee_covers is
  'Yang sudah termasuk iuran per sesi. Kosong kalau belum diisi.';
comment on column public.pbs.coach_fee is
  'Biaya pelatih per orang untuk sesi baru. Kosong kalau tanpa pelatih, 0 kalau sudah termasuk iuran.';
comment on column public.session_events.coach_fee is
  'Biaya pelatih per orang di sesi ini. Kosong kalau tanpa pelatih, 0 kalau sudah termasuk iuran.';

-- ---------------------------------------------------------------------------
-- Pengeluaran
-- ---------------------------------------------------------------------------

create table if not exists public.session_expenses (
  id text primary key default public.new_id('x'),
  event_id text not null references public.session_events (id) on delete cascade,
  kind text not null
    check (kind in ('lapangan', 'shuttlecock', 'pelatih', 'konsumsi', 'lainnya')),
  amount integer not null check (amount between 1 and 100000000),
  note text not null default '' check (char_length(note) <= 100),
  created_at timestamptz not null default now()
);

create index if not exists session_expenses_event_idx
  on public.session_expenses (event_id);

alter table public.session_expenses enable row level security;
revoke all on public.session_expenses from anon, authenticated;
grant select, insert, update, delete on public.session_expenses to authenticated;

drop policy if exists yb_session_expenses_select on public.session_expenses;
create policy yb_session_expenses_select on public.session_expenses
  for select to authenticated
  using (event_id in (select public.my_managed_event_ids()));

drop policy if exists yb_session_expenses_insert on public.session_expenses;
create policy yb_session_expenses_insert on public.session_expenses
  for insert to authenticated
  with check (public.is_pb_manager(public.event_pb(event_id)));

drop policy if exists yb_session_expenses_update on public.session_expenses;
create policy yb_session_expenses_update on public.session_expenses
  for update to authenticated
  using (public.is_pb_manager(public.event_pb(event_id)))
  with check (public.is_pb_manager(public.event_pb(event_id)));

drop policy if exists yb_session_expenses_delete on public.session_expenses;
create policy yb_session_expenses_delete on public.session_expenses
  for delete to authenticated
  using (public.is_pb_manager(public.event_pb(event_id)));

-- Menyentuh baris sesinya, jadi penanda versinya (revision) berganti dan HP
-- pengurus lain langsung mengambil yang baru lewat langganan session_events.
create or replace function public.session_expenses_touch()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op <> 'DELETE' then
    update public.session_events set title = title where id = new.event_id;
  end if;
  if tg_op <> 'INSERT'
     and (tg_op = 'DELETE' or old.event_id is distinct from new.event_id) then
    update public.session_events set title = title where id = old.event_id;
  end if;
  return null;
end;
$$;

drop trigger if exists session_expenses_touch on public.session_expenses;
create trigger session_expenses_touch
  after insert or update or delete on public.session_expenses
  for each row execute function public.session_expenses_touch();

-- ---------------------------------------------------------------------------
-- Tagihan dengan biaya pelatih
-- ---------------------------------------------------------------------------

-- Iuran satu orang: iuran PB ditambah pelatihnya. Sama dengan
-- SessionEvent.feeFor di app.
create or replace function public.session_fee(p_event text)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select least(p.fee_per_session + coalesce(e.coach_fee, 0), 5000000)
    from public.session_events e join public.pbs p on p.id = e.pb_id
   where e.id = p_event;
$$;

-- Sama dengan versi di 20261207090000_daftar_tunggu.sql, ditambah biaya
-- pelatih. Dipakai untuk yang menjawab ikut dan yang naik dari daftar tunggu.
create or replace function public.rsvp_admit_dues(p_event text, p_member text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  d public.dues;
  before_play boolean;
begin
  select coalesce(p.dues_system ->> 'timing', 'sebelum') = 'sebelum' into before_play
    from public.session_events e join public.pbs p on p.id = e.pb_id
   where e.id = p_event;

  select * into d from public.dues
    where event_id = p_event and member_id = p_member for update;
  if not found then
    if before_play then
      insert into public.dues (event_id, member_id, amount)
      values (p_event, p_member, public.session_fee(p_event));
    end if;
  elsif d.refund_status = 'selesai' then
    -- Uang sudah kembali: tagihan dibuat ulang dari awal.
    delete from public.dues where event_id = p_event and member_id = p_member;
    if before_play then
      insert into public.dues (event_id, member_id, amount)
      values (p_event, p_member, public.session_fee(p_event));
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

-- ---------------------------------------------------------------------------
-- Bayar dulu, baru ikut
-- ---------------------------------------------------------------------------

-- Yang harus dibayar member sebelum bisa tercatat ikut. 0 berarti boleh
-- langsung menjawab: PB-nya tidak meminta, sudah terdaftar, tempatnya penuh
-- (masuk daftar tunggu dulu), sudah lunas, atau buktinya sedang dicek.
-- Sama dengan SessionEvent.payFirst di app, jadi ubah bersamaan.
create or replace function public.pay_first_amount(p_event text, p_member text)
returns integer
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_rules jsonb;
  v_quota integer;
  d public.dues;
begin
  select p.dues_system, e.quota into v_rules, v_quota
    from public.session_events e join public.pbs p on p.id = e.pb_id
   where e.id = p_event;
  if coalesce(v_rules ->> 'timing', 'sebelum') <> 'sebelum'
     or coalesce(v_rules ->> 'payFirst', 'false') <> 'true' then
    return 0;
  end if;
  if exists (select 1 from public.rsvps
              where event_id = p_event and member_id = p_member
                and status in ('ikut', 'tunggu')) then
    return 0;
  end if;
  if v_quota is not null
     and (select count(*) from public.rsvps
           where event_id = p_event and status = 'ikut') >= v_quota then
    return 0;
  end if;

  select * into d from public.dues
    where event_id = p_event and member_id = p_member;
  if not found or d.refund_status = 'selesai' then
    return public.session_fee(p_event);
  end if;
  if d.paid or (d.proof_status = 'menunggu' and d.refund_status is null) then
    return 0;
  end if;
  return greatest(d.amount - d.received, 0);
end;
$$;

-- Sama dengan versi di 20261223120000_kalimat_pengingat.sql, ditambah
-- pemeriksaan bayar dulu.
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
    if public.pay_first_amount(p_event, me) > 0 then
      raise exception 'Kirim bukti bayar dulu supaya tercatat ikut.'
        using errcode = '22023';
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
    elsif d.received > 0 then
      -- Baru dibayar sebagian: uang yang sudah masuk ikut aturan pengembalian.
      update public.dues set
        refund_status = case
          when ev.start_at - now() >= make_interval(hours => cancel_hours)
            then 'perlu'
          else 'tidakKembali' end,
        refund_cancelled_at = now()
      where event_id = p_event and member_id = me;
    elsif d.cancelled_at is null then
      delete from public.dues where event_id = p_event and member_id = me;
    end if;
  end if;
end;
$$;

-- Ikut sekaligus mengirim bukti bayarnya, dalam satu langkah. Hasilnya 'ikut',
-- atau 'penuh' kalau tempatnya keburu habis: tidak ada yang dicatat, jadi
-- member bisa memilih masuk daftar tunggu atau bertanya ke pengurus.
create or replace function public.member_join_paid(p_event text, p_path text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  ev public.session_events;
  me text;
  cur text;
begin
  if auth.uid() is null then
    raise exception 'Masuk dulu untuk menjawab.' using errcode = '28000';
  end if;
  -- Dikunci supaya tempat terakhir tidak didapat dua orang.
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
  -- Path wajib di folder milik pengirim: <pb>/<sesi>/<akun>/<berkas>.
  if p_path is null
     or split_part(p_path, '/', 1) <> ev.pb_id
     or split_part(p_path, '/', 2) <> p_event
     or split_part(p_path, '/', 3) <> auth.uid()::text then
    raise exception 'Letak berkas bukti tidak sesuai.' using errcode = '22023';
  end if;

  select status into cur from public.rsvps
    where event_id = p_event and member_id = me;
  if cur is distinct from 'ikut' then
    if ev.quota is not null
       and (select count(*) from public.rsvps
             where event_id = p_event and status = 'ikut') >= ev.quota then
      return 'penuh';
    end if;
    insert into public.rsvps (event_id, member_id, status, updated_at)
    values (p_event, me, 'ikut', now())
    on conflict (event_id, member_id)
      do update set status = 'ikut', updated_at = now();
    perform public.rsvp_admit_dues(p_event, me);
  end if;

  update public.dues set
    proof_path = p_path, proof_status = 'menunggu', proof_reason = null,
    proof_sent_at = now()
  where event_id = p_event and member_id = me and not paid and refund_status is null;
  if not found
     and not exists (select 1 from public.dues where event_id = p_event and member_id = me) then
    -- Cara bayarnya baru saja diganti jadi setelah main. Uangnya sudah
    -- terkirim, jadi buktinya tetap dicatat.
    insert into public.dues
      (event_id, member_id, amount, proof_path, proof_status, proof_sent_at)
    values (p_event, me, public.session_fee(p_event), p_path, 'menunggu', now());
  end if;
  return 'ikut';
end;
$$;

revoke all on function
  public.session_expenses_touch(),
  public.session_fee(text),
  public.rsvp_admit_dues(text, text),
  public.pay_first_amount(text, text)
from public, anon, authenticated;
revoke all on function
  public.member_set_rsvp(text, text),
  public.member_join_paid(text, text)
from public, anon;
grant execute on function
  public.member_set_rsvp(text, text),
  public.member_join_paid(text, text)
to authenticated;

commit;

-- Supaya kolom, tabel, dan fungsi barunya langsung dikenali app.
notify pgrst, 'reload schema';
