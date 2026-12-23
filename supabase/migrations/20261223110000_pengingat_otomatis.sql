-- Pengingat iuran otomatis, kalimat notifikasi per tahap, dan data untuk ikon
-- app yang berekspresi.
--
-- - Pengurus mengisi dues.remind_next_at (kapan) dan dues.remind_every_days
--   (ulang tiap berapa hari, null berarti sekali). Hanya pengurus yang bisa
--   menulis dues (policy yb_dues_write), dan tidak ada fungsi untuk member
--   yang menyentuh kedua kolom ini.
-- - pg_cron memanggil run_due_reminders tiap menit. Fungsi itu mengisi
--   dues.reminded_at, lalu trigger push_due_reminder mengantrekan
--   notifikasinya, sama seperti saat pengurus menekan "Kirim sekarang".
-- - Jadwal berhenti sendiri begitu iuran lunas, batal, dikembalikan, atau
--   nominalnya Rp0. Selama bukti transfer dicek, jadwal hanya digeser.
-- - Saat iuran beres, HP yang mendukung ikon berekspresi dikirimi pesan diam
--   (kind "iuran_ubah") supaya ikonnya kembali.
--
-- claim_push tetap bisa dibaca fungsi `kirim-notifikasi` versi lama, jadi file
-- ini boleh dijalankan sebelum fungsinya di-deploy ulang.
--
-- Jalankan setelah 20261222090000_notifikasi_hp.sql. Aman dijalankan ulang,
-- tetapi jangan menjalankan ulang file 20261222090000 sesudahnya: file itu
-- mengembalikan fungsi versi lama.

-- pg_cron menjalankan pengingat walau app pengurus tertutup. Di Postgres lokal
-- untuk tes, ekstensi ini tidak ada dan penjadwalannya dilewati.
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron with schema pg_catalog;
    grant usage on schema cron to postgres;
    grant all privileges on all tables in schema cron to postgres;
  end if;
end $$;

begin;

-- ---------------------------------------------------------------------------
-- Jadwal pengingat di tiap iuran
-- ---------------------------------------------------------------------------

alter table public.dues
  add column if not exists remind_next_at timestamptz
    check (remind_next_at is null or isfinite(remind_next_at)),
  add column if not exists remind_every_days smallint
    check (remind_every_days is null or remind_every_days between 1 and 30);

comment on column public.dues.remind_next_at is
  'Kapan pengingat otomatis berikutnya. Null berarti tidak dijadwalkan.';
comment on column public.dues.remind_every_days is
  'Ulang tiap berapa hari. Null berarti sekali saja.';

create index if not exists dues_remind_next_idx
  on public.dues (remind_next_at) where remind_next_at is not null;
create index if not exists dues_member_idx on public.dues (member_id);

-- Iuran yang sudah beres tidak menyimpan jadwal. Bukti yang masih dicek tidak
-- termasuk: kalau ditolak, pengingatnya jalan lagi.
create or replace function public.dues_clear_schedule()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.paid
     or new.cancelled_at is not null
     or new.refund_status is not null
     or new.amount = 0 then
    new.remind_next_at := null;
  end if;
  if new.remind_next_at is null then
    new.remind_every_days := null;
  end if;
  return new;
end;
$$;

drop trigger if exists dues_clear_schedule on public.dues;
create trigger dues_clear_schedule
  before insert or update on public.dues
  for each row
  when (new.remind_next_at is not null or new.remind_every_days is not null)
  execute function public.dues_clear_schedule();

-- ---------------------------------------------------------------------------
-- Data tambahan di antrean notifikasi
-- ---------------------------------------------------------------------------

alter table public.push_queue
  -- "iuran" tampil sebagai notifikasi, "iuran_ubah" hanya memperbarui ikon.
  add column if not exists kind text not null default 'iuran'
    check (kind in ('iuran', 'iuran_ubah')),
  -- Akhir sesi tertua yang belum dibayar, untuk ekspresi ikon.
  add column if not exists unpaid_since timestamptz;

-- ---------------------------------------------------------------------------
-- Fungsi pembantu
-- ---------------------------------------------------------------------------

-- Iuran ini perlu dibayar sekarang. Syaratnya sama dengan pengingat di app.
create or replace function public.due_needs_payment(d public.dues)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select not d.paid
    and d.amount > 0
    and d.cancelled_at is null
    and d.refund_status is null
    and d.proof_status is distinct from 'menunggu';
$$;

-- Akhir sesi tertua yang iurannya masih perlu dibayar akun ini, di semua PB.
-- Sesi yang belum selesai tidak dihitung. Null kalau tidak ada tagihan.
create or replace function public.due_unpaid_since(p_user uuid)
returns timestamptz
language sql
stable
security definer
set search_path = ''
as $$
  select min(e.start_at + make_interval(mins => e.duration_minutes))
    from public.members m
    join public.dues d on d.member_id = m.id
    join public.session_events e on e.id = d.event_id
   where m.user_id = p_user
     and m.archived_at is null
     and public.due_needs_payment(d)
     and e.start_at + make_interval(mins => e.duration_minutes) <= now();
$$;

-- Jadwal berikutnya yang masih di masa depan, pada jam yang sama menurut waktu
-- Indonesia barat. Yang terlewat selama server mati tidak dikejar satu per satu.
create or replace function public.next_reminder_at(p_from timestamptz, p_days integer)
returns timestamptz
language sql
stable
set search_path = ''
as $$
  select ((p_from at time zone 'Asia/Jakarta') + make_interval(days => p_days * (
    1 + greatest(0, floor(extract(epoch from now() - p_from) / (p_days * 86400)))::integer
  ))) at time zone 'Asia/Jakarta';
$$;

-- Berapa pengingat yang sudah dikirim ke akun ini untuk satu iuran sejak
-- waktu tertentu. Yang gagal terkirim tidak dihitung, supaya boleh dicoba lagi.
create or replace function public.reminders_sent(
  p_user uuid, p_topic text, p_since timestamptz default '-infinity'
)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::integer from public.push_queue q
   where q.user_id = p_user and q.topic = p_topic and q.kind = 'iuran'
     and q.created_at > p_since and coalesce(q.sent, 1) > 0;
$$;

-- ---------------------------------------------------------------------------
-- HP yang ikon app-nya bisa berubah
-- ---------------------------------------------------------------------------

alter table public.push_devices
  add column if not exists mascot boolean not null default false;

-- Versi dua parameter dihapus supaya panggilan app lama tidak ambigu. App lama
-- tetap jalan karena p_mascot punya nilai bawaan.
drop function if exists public.register_push_device(text, text);

create or replace function public.register_push_device(
  p_fid text, p_platform text, p_mascot boolean default false
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Masuk dulu.' using errcode = '42501';
  end if;
  -- Hanya Android yang bisa menampilkan notifikasi dari pesan berisi data saja.
  insert into public.push_devices (fid, user_id, platform, mascot)
  values (p_fid, auth.uid(), p_platform,
    coalesce(p_mascot, false) and p_platform = 'android')
  on conflict (fid) do update
    set user_id = excluded.user_id,
        platform = excluded.platform,
        mascot = excluded.mascot,
        updated_at = now();
end;
$$;

revoke all on function public.register_push_device(text, text, boolean) from public, anon;
grant execute on function public.register_push_device(text, text, boolean) to authenticated;

-- ---------------------------------------------------------------------------
-- Mengantar isi antrean
-- ---------------------------------------------------------------------------

-- Memanggil fungsi pengirim. Yang dikirim hanya id acaknya.
create or replace function public.dispatch_push(p_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform net.http_post(
    url := 'https://nbmssaxkvrobuuvttjlf.supabase.co/functions/v1/kirim-notifikasi',
    body := jsonb_build_object('id', p_id),
    timeout_milliseconds := 10000
  );
end;
$$;

-- Mengambil satu notifikasi untuk dikirim. Null kalau tidak ada atau sudah
-- pernah diambil.
--
-- `fids` dibaca fungsi `kirim-notifikasi` versi lama. Untuk pesan diam isinya
-- kosong, supaya versi lama tidak menampilkannya sebagai notifikasi tanpa teks.
create or replace function public.claim_push(p_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  q public.push_queue;
begin
  update public.push_queue
     set claimed_at = now()
   where id = p_id and claimed_at is null
  returning * into q;
  if q.id is null then
    return null;
  end if;
  -- Dihitung sesudah baris di atas terkunci, jadi perubahan iuran yang
  -- menumpang pada pesan ini (lihat push_due_settled) sudah ikut terbaca.
  q.unpaid_since := public.due_unpaid_since(q.user_id);
  update public.push_queue set unpaid_since = q.unpaid_since where id = q.id;

  return (
    select jsonb_build_object(
      'kind', q.kind,
      'topic', q.topic,
      'title', q.title,
      'body', q.body,
      'unpaid_since',
        coalesce(floor(extract(epoch from q.unpaid_since) * 1000)::bigint::text, ''),
      'fids', coalesce(jsonb_agg(t.fid) filter (where q.kind = 'iuran'), '[]'::jsonb),
      'devices', coalesce(
        jsonb_agg(jsonb_build_object('fid', t.fid, 'mascot', t.mascot))
          filter (where q.kind = 'iuran' or t.mascot),
        '[]'::jsonb
      )
    )
    from public.push_devices t where t.user_id = q.user_id
  );
end;
$$;

revoke all on function public.claim_push(uuid) from public, anon, authenticated;
grant execute on function public.claim_push(uuid) to service_role;

-- ---------------------------------------------------------------------------
-- Notifikasi pengingat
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

  v_rp := 'Rp' || replace(to_char(new.amount, 'FM999,999,999'), ',', '.');
  v_sesi := format('%s %s, %s %s', v_event,
    hari[extract(dow from v_start)::int + 1],
    extract(day from v_start)::int,
    bulan[extract(month from v_start)::int]);
  v_n := floor(extract(epoch from now() - v_end) / 86400)::int;
  -- Dua pilihan kalimat bergantian, supaya pengingat berikutnya tidak sama.
  v_a := public.reminders_sent(v_user, v_topic) % 2 = 0;

  if v_end > now() then
    if v_a then
      v_title := 'Satu langkah lagi sebelum main 🏸';
      v_body := format('%s: bayar iuran %s untuk %s, ya.', v_pb, v_rp, v_sesi);
    else
      v_title := format('%s, tempatmu sudah siap 🙌', v_name);
      v_body := format('%s: tinggal iuran %s untuk %s.', v_pb, v_rp, v_sesi);
    end if;
  elsif v_n < 3 then
    if v_a then
      v_title := format('Halo %s, iurannya belum masuk 🏸', v_name);
      v_body := format('%s: %s untuk %s. Bayar sekarang, nanti tinggal main.', v_pb, v_rp, v_sesi);
    else
      v_title := format('Ada yang ketinggalan, %s 👀', v_name);
      v_body := format('%s: iuran %s untuk %s. Sebentar saja, kok.', v_pb, v_rp, v_sesi);
    end if;
  elsif v_n < 7 then
    if v_a then
      v_title := format('%s, masih ingat iuran ini? 🤔', v_name);
      v_body := format('%s: %s untuk %s. Sudah %s hari kami tunggu.', v_pb, v_rp, v_sesi, v_n);
    else
      v_title := 'Shuttlecock-nya sudah habis dipakai 😅';
      v_body := format('Iurannya yang belum masuk. %s: %s untuk %s.', v_pb, v_rp, v_sesi);
    end if;
  elsif v_n < 14 then
    if v_a then
      v_title := format('SUDAH %s HARI, %s 😮', v_n, v_name);
      v_body := format('%s: %s untuk %s BELUM dibayar. Yuk, bereskan hari ini.', v_pb, v_rp, v_sesi);
    else
      v_title := 'Tolong jangan lupa lagi, ya 🙏';
      v_body := format('Pengurus %s masih menunggu %s untuk %s.', v_pb, v_rp, v_sesi);
    end if;
  else
    if v_a then
      v_title := 'IURAN BELUM DIBAYAR ❗';
      v_body := format('%s: %s untuk %s, sudah %s hari. Mohon dibayar hari ini.', v_pb, v_rp, v_sesi, v_n);
    else
      v_title := format('%s, kami masih menunggu 😔', v_name);
      v_body := format('%s: %s untuk %s, sudah %s hari. Kalau ada kendala, kabari pengurus, ya.',
        v_pb, v_rp, v_sesi, v_n);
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

-- ---------------------------------------------------------------------------
-- Pesan diam saat iuran beres
-- ---------------------------------------------------------------------------

-- Iuran yang tadinya perlu dibayar menjadi lunas, batal, dibebaskan, dihapus,
-- atau buktinya sudah dikirim: ikon di HP pemiliknya perlu diperbarui.
create or replace function public.push_due_settled()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_topic text := 'iuran|' || old.event_id || '|' || old.member_id;
  v_user uuid;
  v_end timestamptz;
  v_since timestamptz;
  v_id uuid;
begin
  if not public.due_needs_payment(old) then
    return null;
  end if;
  if tg_op = 'UPDATE' then
    if public.due_needs_payment(new) then
      return null;
    end if;
  end if;

  select user_id into v_user from public.members where id = old.member_id;
  if not found then
    -- PB-nya dihapus, jadi membernya sudah tidak ada. Akunnya masih tercatat
    -- di pengingat yang pernah dikirim.
    select user_id into v_user from public.push_queue where topic = v_topic limit 1;
  end if;
  if v_user is null
     or not exists (
       select 1 from public.push_devices where user_id = v_user and mascot
     )
     or not exists (
       select 1 from public.push_queue
        where user_id = v_user and kind = 'iuran'
          and created_at > now() - interval '60 days'
          and coalesce(sent, 1) > 0
     ) then
    return null;
  end if;

  -- Ikon mengikuti sesi tertua yang belum dibayar. Kalau sesi ini bukan yang
  -- tertua atau belum selesai, ikonnya tidak berubah.
  select start_at + make_interval(mins => duration_minutes) into v_end
    from public.session_events where id = old.event_id;
  v_since := public.due_unpaid_since(v_user);
  if v_end > now() or v_since <= v_end then
    return null;
  end if;

  -- Beberapa iuran orang yang sama beres berurutan: cukup satu pesan. Baris
  -- yang belum diambil dikunci dulu, jadi pengirimnya menunggu perubahan ini
  -- tersimpan dan membaca keadaan terbaru.
  perform 1 from public.push_queue
   where user_id = v_user and kind = 'iuran_ubah' and claimed_at is null
     and created_at > now() - interval '2 minutes'
   limit 1
   for update skip locked;
  if found then
    return null;
  end if;

  insert into public.push_queue (user_id, kind, topic, title, body, unpaid_since)
  values (v_user, 'iuran_ubah', v_topic, '', '', v_since)
  returning id into v_id;
  perform public.dispatch_push(v_id);
  return null;
exception when others then
  -- Ikon yang terlambat berubah tidak boleh menggagalkan pembayaran.
  raise warning 'Pembaruan ikon gagal disiapkan: %', sqlerrm;
  return null;
end;
$$;

drop trigger if exists dues_push_settled on public.dues;
create trigger dues_push_settled
  after update or delete on public.dues
  for each row when (not old.paid)
  execute function public.push_due_settled();

-- ---------------------------------------------------------------------------
-- Menjalankan jadwal
-- ---------------------------------------------------------------------------

-- Mengirim semua pengingat yang waktunya sudah lewat, lalu menggeser atau
-- mengosongkan jadwalnya. Mengembalikan jumlah iuran yang diingatkan.
create or replace function public.run_due_reminders()
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
  v_later timestamptz;
  v_full boolean;
  v_count integer := 0;
begin
  perform set_config('yukbadmin.pengingat_jadwal', 'ya', true);
  for r in
    select d.event_id, d.member_id, d.remind_next_at, d.remind_every_days,
           d.proof_status, m.user_id, m.archived_at,
           public.due_needs_payment(d) as payable
      from public.dues d
      join public.members m on m.id = d.member_id
     where d.remind_next_at <= now()
     order by d.remind_next_at
     limit 500
       for update of d skip locked
  loop
    begin
      v_later := public.next_reminder_at(r.remind_next_at, coalesce(r.remind_every_days, 1));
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
               remind_next_at = case when r.remind_every_days is not null then v_later end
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

-- Semua fungsi di atas hanya dipanggil trigger, pg_cron, atau fungsi lain.
revoke all on function
  public.dues_clear_schedule(),
  public.due_needs_payment(public.dues),
  public.due_unpaid_since(uuid),
  public.next_reminder_at(timestamptz, integer),
  public.reminders_sent(uuid, text, timestamptz),
  public.dispatch_push(uuid),
  public.push_due_reminder(),
  public.push_due_settled(),
  public.run_due_reminders()
from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Penjadwalan tiap menit
-- ---------------------------------------------------------------------------

-- Nama yang sama menimpa jadwal lama, jadi tidak pernah dobel. Riwayat pg_cron
-- tidak dibersihkan sendiri; tanpa jadwal kedua, isinya bertambah tiap menit.
do $$
begin
  if to_regprocedure('cron.schedule(text,text,text)') is null then
    raise notice 'pg_cron tidak tersedia: pengingat otomatis tidak dijadwalkan.';
    return;
  end if;
  perform cron.schedule('pengingat-iuran', '* * * * *',
    'select public.run_due_reminders()');
  perform cron.schedule('pengingat-iuran-riwayat', '30 20 * * *',
    $sql$delete from cron.job_run_details
          where end_time < now() - interval '7 days'
            and jobid in (select jobid from cron.job where jobname like 'pengingat-iuran%')$sql$);
end $$;

commit;
