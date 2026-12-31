-- Pengingat iuran lewat app hanya untuk PB Plus.
--
-- Notifikasi pengingat (langsung maupun terjadwal) dan ikon app yang ikut
-- berubah adalah fitur PB Plus. PB Gratis tetap melihat siapa yang belum bayar
-- dan menghubunginya lewat WhatsApp.
--
-- 1. Pengingat PB Gratis tidak mengirim notifikasi.
-- 2. Jadwal yang dulu diatur tidak dihapus, hanya digeser. Begitu PB Plus
--    diperpanjang, jadwalnya jalan lagi pada jam yang sama.
-- 3. Ikon hanya menghitung iuran PB Plus. Saat PB Plus berakhir, HP member
--    diberi tahu supaya ikonnya berhenti berubah.
--
-- Kabar hasil bukti bayar (lunas, kurang) tetap untuk semua PB.
--
-- Aman dijalankan ulang. Jalankan setelah 20261230110000_uang_sesi.sql.

begin;

-- ---------------------------------------------------------------------------
-- Kirim sekarang
-- ---------------------------------------------------------------------------

-- Dipakai syarat trigger di bawah, jadi harus bisa dipanggil oleh siapa pun
-- yang mengubah iuran. Paket sebuah PB memang terlihat di halamannya.
create or replace function public.event_pb_plus(p_event text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
      from public.session_events e
      join public.pbs p on p.id = e.pb_id
     where e.id = p_event and p.plan_until > now()
  );
$$;

revoke all on function public.event_pb_plus(text) from public, anon;
grant execute on function public.event_pb_plus(text) to authenticated, service_role;

drop trigger if exists dues_push_reminder_insert on public.dues;
create trigger dues_push_reminder_insert
  after insert on public.dues
  for each row
  when (new.reminded_at is not null and public.event_pb_plus(new.event_id))
  execute function public.push_due_reminder();

drop trigger if exists dues_push_reminder_update on public.dues;
create trigger dues_push_reminder_update
  after update on public.dues
  for each row
  when (new.reminded_at is distinct from old.reminded_at
    and public.event_pb_plus(new.event_id))
  execute function public.push_due_reminder();

-- ---------------------------------------------------------------------------
-- Ikon app
-- ---------------------------------------------------------------------------

-- Batas bayar terlama yang sudah lewat di semua PB Plus: tanggalnya, pukul
-- 00.00 WIB. Aturannya sama dengan oldestMissedDeadline di app, jadi ubah
-- bersamaan.
create or replace function public.due_unpaid_since(p_user uuid)
returns timestamptz
language sql
stable
security definer
set search_path = ''
as $$
  select min(b.deadline)::timestamp at time zone 'Asia/Jakarta'
    from public.members m
    join public.dues d on d.member_id = m.id
    join public.session_events e on e.id = d.event_id
    join public.pbs p on p.id = m.pb_id
   cross join lateral public.due_deadline(e.start_at, d.billed_at, p.dues_system) b
   where m.user_id = p_user
     and m.archived_at is null
     and p.plan_until > now()
     and public.due_needs_payment(d)
     and b.late_days is not null;
$$;

-- Ikon di HP makin lama makin marah tanpa pesan baru, jadi saat PB Plus
-- berakhir HP member yang iurannya telat dikirimi satu pesan diam. Dilihat
-- sehari ke belakang, supaya tidak terlewat kalau jadwalnya sempat berhenti.
create or replace function public.push_plus_ended()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
  v_id uuid;
  v_count integer := 0;
begin
  for r in
    select distinct on (m.user_id) m.user_id, p.id as pb_id
      from public.pbs p
      join public.members m on m.pb_id = p.id and m.archived_at is null
      join public.dues d on d.member_id = m.id
      join public.session_events e on e.id = d.event_id
     cross join lateral public.due_deadline(e.start_at, d.billed_at, p.dues_system) b
     where p.plan_until <= now()
       and p.plan_until > now() - interval '1 day'
       and public.due_needs_payment(d)
       and b.late_days is not null
       and exists (
         select 1 from public.push_devices v where v.user_id = m.user_id and v.mascot
       )
       and not exists (
         select 1 from public.push_queue q
          where q.user_id = m.user_id and q.kind = 'iuran_ubah'
            and q.created_at >= p.plan_until
       )
     limit 200
  loop
    insert into public.push_queue (user_id, kind, topic, title, body, unpaid_since)
    values (r.user_id, 'iuran_ubah', 'paket|' || r.pb_id, '', '',
      public.due_unpaid_since(r.user_id))
    returning id into v_id;
    perform public.dispatch_push(v_id);
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;

-- ---------------------------------------------------------------------------
-- Jadwal
-- ---------------------------------------------------------------------------

-- Sama seperti sebelumnya, tetapi jadwal PB Gratis hanya digeser.
create or replace function public.run_due_reminders()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
  v_later timestamptz;
  v_next timestamptz;
  v_full boolean;
  v_count integer := 0;
begin
  perform set_config('yukbadmin.pengingat_jadwal', 'ya', true);
  for r in
    select d.event_id, d.member_id, d.remind_next_at, d.remind_every_days,
           d.proof_status, m.user_id, m.archived_at,
           e.start_at + make_interval(mins => e.duration_minutes) as ended_at,
           public.due_needs_payment(d) as payable,
           coalesce(p.plan_until > now(), false) as plus
      from public.dues d
      join public.members m on m.id = d.member_id
      join public.session_events e on e.id = d.event_id
      join public.pbs p on p.id = e.pb_id
     where d.remind_next_at <= now()
     order by d.remind_next_at
     limit 500
       for update of d skip locked
  loop
    begin
      v_later := public.next_reminder_at(r.remind_next_at, coalesce(r.remind_every_days, 1));
      -- Lewat 30 hari, pengingat yang berulang paling sering seminggu sekali.
      -- Diingatkan tiap hari sebulan penuh malah membuat orang mematikan
      -- notifikasinya. Jarak pilihan pengurus tidak diubah.
      v_next := case when r.ended_at <= now() - interval '30 days'
        then public.next_reminder_at(r.remind_next_at, greatest(coalesce(r.remind_every_days, 1), 7))
        else v_later end;
      v_full := r.user_id is not null and public.reminders_sent(
        r.user_id, 'iuran|' || r.event_id || '|' || r.member_id, now() - interval '24 hours'
      ) >= 3;
      if not r.plus or r.proof_status = 'menunggu' or v_full then
        -- PB Plus sudah berakhir, bukti sedang dicek, atau sudah 3 kali
        -- diingatkan dalam 24 jam: dilewati. Yang "sekali" pun ditunda sehari,
        -- bukan dihapus.
        update public.dues set remind_next_at = v_later
         where event_id = r.event_id and member_id = r.member_id;
      elsif r.payable and r.user_id is not null and r.archived_at is null then
        update public.dues
           set reminded_at = now(),
               remind_next_at = case when r.remind_every_days is not null then v_next end
         where event_id = r.event_id and member_id = r.member_id;
        v_count := v_count + 1;
      else
        update public.dues
           set remind_next_at = case when r.remind_every_days is not null then v_later end
         where event_id = r.event_id and member_id = r.member_id;
      end if;
    exception when others then
      raise warning 'Pengingat iuran % % gagal: %', r.event_id, r.member_id, sqlerrm;
      -- Dicoba lagi besok, supaya tidak gagal berulang tiap menit.
      begin
        update public.dues
           set remind_next_at = public.next_reminder_at(
             r.remind_next_at, coalesce(r.remind_every_days, 1))
         where event_id = r.event_id and member_id = r.member_id;
      exception when others then
        raise warning 'Jadwal iuran % % tidak bisa digeser: %', r.event_id, r.member_id, sqlerrm;
      end;
    end;
  end loop;
  perform set_config('yukbadmin.pengingat_jadwal', '', true);

  begin
    perform public.push_plus_ended();
  exception when others then
    -- Ikon yang terlambat berubah tidak boleh membatalkan pengingat.
    raise warning 'Pesan PB Plus berakhir gagal disiapkan: %', sqlerrm;
  end;
  return v_count;
end;
$$;

revoke all on function
  public.due_unpaid_since(uuid),
  public.push_plus_ended(),
  public.run_due_reminders()
from public, anon, authenticated;

commit;
