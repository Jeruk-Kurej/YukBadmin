-- Kalimat pengingat iuran yang baru, pengingat mingguan setelah 30 hari, dan
-- iuran yang baru dibayar sebagian.
--
-- 1. push_due_reminder: tiap tahap punya rasa sendiri (belum main, 0-2, 3-6,
--    7-13, 14-29, dan 30 hari ke atas), dan isinya selalu dibuka dengan nama
--    PB. Batas harinya sama dengan ikon app (Mood.kt).
-- 2. run_due_reminders: kalau sesinya sudah lewat 30 hari, pengingat yang
--    berulang dikirim paling sering seminggu sekali.
-- 3. Kurang bayar: uang yang sudah masuk dicatat di dues.received. Fotonya
--    pindah ke dues.part_proofs, lalu member menambah satu bukti untuk
--    sisanya. Pengingat hanya menagih sisanya, dan uang yang sudah masuk tidak
--    hilang kalau membernya batal ikut atau dihapus.
--
-- Jalankan setelah 20261223110000_pengingat_otomatis.sql. Kalau file itu,
-- 20261127090200, atau 20261207090000 dijalankan ulang, jalankan file ini lagi. Aman dijalankan ulang, dan tidak
-- perlu deploy ulang Edge Function.

-- ---------------------------------------------------------------------------
-- Uang yang masuk sebagian
-- ---------------------------------------------------------------------------

alter table public.dues
  add column if not exists received integer not null default 0
    check (received between 0 and 5000000),
  add column if not exists received_at timestamptz,
  add column if not exists part_proofs text[] not null default '{}'
    check (cardinality(part_proofs) <= 50);

comment on column public.dues.received is
  'Uang yang sudah masuk selama iurannya belum lunas.';
comment on column public.dues.part_proofs is
  'Bukti yang uangnya sudah dihitung di received, dari yang paling lama.';

-- Sama seperti sebelumnya, ditambah: masih ada sisanya.
create or replace function public.due_needs_payment(d public.dues)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select not d.paid
    and d.amount > d.received
    and d.cancelled_at is null
    and d.refund_status is null
    and d.proof_status is distinct from 'menunggu';
$$;

create or replace function public.rupiah(p_amount bigint)
returns text
language sql
immutable
set search_path = ''
as $$
  select 'Rp' || replace(to_char(p_amount, 'FM999,999,999'), ',', '.');
$$;

-- ---------------------------------------------------------------------------
-- Pengingat
-- ---------------------------------------------------------------------------

create or replace function public.push_due_reminder()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  hari constant text[] := array['Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu'];
  bulan constant text[] := array['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli',
    'Agustus', 'September', 'Oktober', 'November', 'Desember'];
  v_topic text := 'iuran|' || new.event_id || '|' || new.member_id;
  -- Diisi run_due_reminders. App tidak punya jalan untuk mengisinya, karena
  -- API Supabase tidak membuka set_config.
  v_auto boolean := coalesce(current_setting('yukbadmin.pengingat_jadwal', true), '') = 'ya';
  v_user uuid;
  v_name text;
  v_event text;
  v_pb text;
  v_start timestamp;
  v_end timestamptz;
  v_rp text;
  v_sesi text;
  v_n integer;
  v_a boolean;
  v_title text;
  v_body text;
  v_id uuid;
begin
  if new.reminded_at is null
     or not public.due_needs_payment(new)
     -- Terkirim terlambat karena HP pengurus lama tanpa internet.
     or new.reminded_at < now() - interval '1 day' then
    return null;
  end if;

  select m.user_id, split_part(btrim(m.name), ' ', 1), e.title, p.name,
         e.start_at at time zone 'Asia/Jakarta',
         e.start_at + make_interval(mins => e.duration_minutes)
    into v_user, v_name, v_event, v_pb, v_start, v_end
    from public.members m
    join public.session_events e on e.id = new.event_id
    join public.pbs p on p.id = m.pb_id
   where m.id = new.member_id and m.archived_at is null;
  if v_user is null then
    return null; -- Member tanpa akun diingatkan lewat WhatsApp.
  end if;

  -- App sudah membatasi "Kirim sekarang" sekali sehari. Ini menjaga batas yang
  -- sama walau datanya diubah tanpa lewat app. Jadwal yang dipilih pengurus
  -- boleh lebih rapat, tetapi tidak pernah lebih dari 3 dalam 24 jam.
  if not v_auto
     and public.reminders_sent(v_user, v_topic, now() - interval '20 hours') > 0 then
    return null;
  end if;
  if public.reminders_sent(v_user, v_topic, now() - interval '24 hours') >= 3 then
    return null;
  end if;

  v_rp := public.rupiah(new.amount - new.received);
  if new.received > 0 then
    v_rp := 'sisa ' || v_rp;
  end if;
  v_sesi := format('%s %s, %s %s', v_event,
    hari[extract(dow from v_start)::int + 1],
    extract(day from v_start)::int,
    bulan[extract(month from v_start)::int]);
  v_n := floor(extract(epoch from now() - v_end) / 86400)::int;
  -- Dua pilihan kalimat bergantian, supaya pengingat berikutnya tidak sama.
  v_a := public.reminders_sent(v_user, v_topic) % 2 = 0;

  -- Isinya selalu dibuka nama PB, karena satu orang bisa ikut beberapa PB.
  if v_end > now() then
    if v_a then
      v_title := 'Mau main? Iurannya dulu, ya 🏸';
      v_body := format('Dari %s: %s untuk %s.', v_pb, v_rp, v_sesi);
    else
      v_title := format('%s, iurannya sudah belum? 🙌', v_name);
      v_body := format('Dari %s: %s untuk %s. Bayar sekarang, mainnya jadi tenang.', v_pb, v_rp, v_sesi);
    end if;
  elsif v_n < 3 then
    if v_a then
      v_title := 'Oh iya, iurannya belum! 👀';
      v_body := format('Dari %s: %s untuk %s. Sebentar saja, kok.', v_pb, v_rp, v_sesi);
    else
      v_title := format('%s, ada yang lupa dibayar 🏸', v_name);
      v_body := format('Dari %s: %s untuk %s.', v_pb,
        case when new.received > 0 then replace(v_rp, 'sisa ', 'sisa iuran ')
          else 'iuran ' || v_rp end, v_sesi);
    end if;
  elsif v_n < 7 then
    if v_a then
      v_title := 'Sesinya sudah, bayarnya belum 😅';
      v_body := format('Dari %s: %s untuk %s. Yuk, dibereskan.', v_pb, v_rp, v_sesi);
    else
      v_title := format('%s, ini sudah %s hari, lho ⏰', v_name, v_n);
      v_body := format('Dari %s: %s untuk %s belum dibayar.', v_pb, v_rp, v_sesi);
    end if;
  elsif v_n < 14 then
    if v_a then
      v_title := format('SUDAH %s HARI, %s 😮', v_n, v_name);
      v_body := format('Dari %s: %s untuk %s belum dibayar. Yuk, bereskan hari ini.', v_pb, v_rp, v_sesi);
    else
      v_title := 'Seminggu lewat, iurannya mana? 😟';
      v_body := format('Dari %s: %s untuk %s masih ditunggu pengurus.', v_pb, v_rp, v_sesi);
    end if;
  elsif v_n < 30 then
    if v_a then
      v_title := 'IURAN BELUM DIBAYAR ❗';
      v_body := format('Dari %s: %s untuk %s, sudah %s hari. Mohon dibayar hari ini.', v_pb, v_rp, v_sesi, v_n);
    else
      v_title := format('%s hari, %s. Kami masih menunggu 😔', v_n, v_name);
      v_body := format('Dari %s: %s untuk %s. Kalau ada kendala, kabari pengurus, ya.', v_pb, v_rp, v_sesi);
    end if;
  else
    if v_a then
      v_title := format('%s, iuranmu sampai beku 🧊', v_name);
      v_body := format('Dari %s: %s untuk %s, sudah %s hari. Yuk, cairkan hari ini.', v_pb, v_rp, v_sesi, v_n);
    else
      v_title := format('SUDAH %s HARI. Kabari pengurus, ya 🙏', v_n);
      v_body := format('Dari %s: %s untuk %s belum dibayar.', v_pb, v_rp, v_sesi);
    end if;
  end if;

  insert into public.push_queue (user_id, kind, topic, title, body, unpaid_since)
  values (v_user, 'iuran', v_topic, v_title, v_body, public.due_unpaid_since(v_user))
  returning id into v_id;
  perform public.dispatch_push(v_id);
  return null;
exception when others then
  -- Notifikasi yang gagal tidak boleh menggagalkan pengingat atau
  -- perubahan iuran lain. Di app, pengingatnya tetap tercatat.
  raise warning 'Notifikasi iuran gagal disiapkan: %', sqlerrm;
  return null;
end;
$$;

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
           public.due_needs_payment(d) as payable
      from public.dues d
      join public.members m on m.id = d.member_id
      join public.session_events e on e.id = d.event_id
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
      if r.proof_status = 'menunggu' or v_full then
        -- Bukti sedang dicek, atau sudah 3 kali diingatkan dalam 24 jam:
        -- dilewati. Yang "sekali" pun ditunda sehari, bukan dihapus.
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
  return v_count;
end;
$$;

-- ---------------------------------------------------------------------------
-- Kabar "transfermu kurang"
-- ---------------------------------------------------------------------------

-- Nama berkas tanpa folder. Satu transfer untuk beberapa sesi disimpan dengan
-- nama yang sama di folder tiap sesi.
create or replace function public.proof_file(p_path text)
returns text
language sql
immutable
set search_path = ''
as $$
  select regexp_replace(p_path, '^.*/', '');
$$;

-- Pengurus mencatat uang yang masuk sebagian. Transfer untuk beberapa sesi
-- diperbarui satu per satu, jadi kabarnya dikirim sekali, setelah sesi yang
-- terakhir.
create or replace function public.push_due_short()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_file text := public.proof_file(new.part_proofs[cardinality(new.part_proofs)]);
  v_user uuid;
  v_name text;
  v_pb text;
  v_left bigint;
  v_in bigint;
  v_total bigint;
  v_id uuid;
begin
  if exists (
    select 1 from public.dues d
     where d.member_id = new.member_id and d.event_id <> new.event_id
       and not d.paid and d.refund_status is null
       and d.proof_status = 'menunggu'
       and public.proof_file(d.proof_path) = v_file
  ) then
    return null;
  end if;

  select sum(d.amount - d.received), sum(d.received), sum(d.amount)
    into v_left, v_in, v_total
    from public.dues d
   where d.member_id = new.member_id
     and d.received > 0
     and public.due_needs_payment(d)
     and (d.event_id = new.event_id
       or public.proof_file(d.part_proofs[cardinality(d.part_proofs)]) = v_file);
  if coalesce(v_left, 0) <= 0 then
    return null; -- Membernya sudah batal ikut: urusannya pengembalian.
  end if;

  select m.user_id, split_part(btrim(m.name), ' ', 1), p.name
    into v_user, v_name, v_pb
    from public.members m
    join public.pbs p on p.id = m.pb_id
   where m.id = new.member_id and m.archived_at is null;
  if v_user is null then
    return null;
  end if;

  insert into public.push_queue (user_id, kind, topic, title, body, unpaid_since)
  values (
    v_user, 'iuran', 'kurang|' || new.member_id || '|' || coalesce(v_file, new.event_id),
    format('Kurang %s lagi, %s 🙌', public.rupiah(v_left), v_name),
    format('Dari %s: yang masuk baru %s dari %s. Transfer sisanya, lalu kirim satu bukti lagi.',
      v_pb, public.rupiah(v_in), public.rupiah(v_total)),
    public.due_unpaid_since(v_user)
  )
  returning id into v_id;
  perform public.dispatch_push(v_id);
  return null;
exception when others then
  -- Notifikasi yang gagal tidak boleh menggagalkan catatan uangnya.
  raise warning 'Notifikasi kurang bayar gagal disiapkan: %', sqlerrm;
  return null;
end;
$$;

drop trigger if exists dues_push_short on public.dues;
create trigger dues_push_short
  after update on public.dues
  for each row
  when (new.received > old.received and not new.paid)
  execute function public.push_due_short();

-- ---------------------------------------------------------------------------
-- Uang yang sudah masuk tidak ikut terhapus
-- ---------------------------------------------------------------------------

-- Sama dengan versi di 20261207090000_daftar_tunggu.sql, ditambah iuran yang
-- baru dibayar sebagian.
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

-- Sama dengan versi di 20261127090200_skema_trigger.sql, ditambah iuran yang
-- baru dibayar sebagian.
create or replace function public.members_before_delete()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.dues
    where member_id = old.id and not paid and received = 0 and refund_status is null;
  delete from public.attendance where member_id = old.id;
  delete from public.rsvps where member_id = old.id;
  if exists (select 1 from public.dues where member_id = old.id) then
    if old.archived_at is null then
      update public.members set archived_at = now(), user_id = null where id = old.id;
      update public.pbs set member_count = greatest(member_count - 1, 0) where id = old.pb_id;
    end if;
    return null;
  end if;
  if old.archived_at is not null then
    -- Sudah tidak dihitung saat diarsipkan; batalkan pengurangan berikutnya.
    update public.pbs set member_count = member_count + 1 where id = old.pb_id;
  end if;
  return old;
end;
$$;

revoke all on function
  public.push_due_reminder(),
  public.run_due_reminders(),
  public.push_due_short(),
  public.proof_file(text),
  public.rupiah(bigint),
  public.due_needs_payment(public.dues)
from public, anon, authenticated;

revoke all on function public.member_set_rsvp(text, text) from public, anon;
grant execute on function public.member_set_rsvp(text, text) to authenticated;
