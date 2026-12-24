-- Batas bayar iuran.
--
-- App menghitung telatnya iuran dari batas bayar. File ini membuat notifikasi
-- dan ikon app memakai hitungan yang sama:
--
-- 1. dues.billed_at: kapan iurannya mulai ditagih, diisi server.
-- 2. due_deadline: batas bayar satu iuran dan sudah telat berapa hari.
--    - PB yang dibayar sebelum main: saat sesinya mulai.
--    - PB yang dibayar setelah main: 1, 3, atau 7 hari setelah sesi, pilihan
--      pengurus di Sistem iuran (pbs.dues_system.payDays, bawaannya 3).
--    - Tagihan yang baru dibuat setelah sesinya mulai: sekian hari sejak
--      dibuat, supaya orang tidak langsung telat saat pertama melihatnya.
-- 3. Kalimat pengingat dan ikon mengikuti hari telat itu, bukan lagi hari
--    sejak sesinya selesai.
--
-- Hitungan yang sama ada di app (DuesSystem.deadlineOf di manage_models.dart),
-- jadi ubah bersamaan.
--
-- Jalankan setelah 20261223120000_kalimat_pengingat.sql. Kalau file itu atau
-- 20261223110000_pengingat_otomatis.sql dijalankan ulang, jalankan file ini
-- lagi. Aman dijalankan ulang, dan tidak perlu deploy ulang Edge Function.

-- ---------------------------------------------------------------------------
-- Kapan iurannya mulai ditagih
-- ---------------------------------------------------------------------------

alter table public.dues
  add column if not exists billed_at timestamptz;

comment on column public.dues.billed_at is
  'Kapan iurannya mulai ditagih, diisi server. Kosong untuk iuran yang dibuat sebelum kolom ini ada.';

-- App tidak bisa mengisi atau mengubahnya, jadi batas bayar tidak bisa
-- digeser dari HP.
create or replace function public.dues_set_billed_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    new.billed_at := now();
  elsif old.amount = 0 and new.amount > 0 then
    -- Tadinya gratis, jadi baru sekarang ada yang perlu dibayar.
    new.billed_at := now();
  else
    new.billed_at := old.billed_at;
  end if;
  return new;
end;
$$;

drop trigger if exists dues_set_billed_at on public.dues;
create trigger dues_set_billed_at
  before insert or update on public.dues
  for each row execute function public.dues_set_billed_at();

-- ---------------------------------------------------------------------------
-- Batas bayar
-- ---------------------------------------------------------------------------

-- late_days: kosong kalau belum lewat, 0 kalau baru lewat hari ini. Harinya
-- memakai tanggal Indonesia bagian barat.
create or replace function public.due_deadline(
  p_start timestamptz,
  p_billed timestamptz,
  p_system jsonb,
  out deadline date,
  out late_days integer
)
language plpgsql
stable
set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'Asia/Jakarta')::date;
  v_billed_late boolean := coalesce(p_billed > p_start, false);
  -- Isi dues_system bebas, jadi angka yang aneh dianggap belum memilih.
  v_days integer := case when p_system ->> 'payDays' ~ '^\d{1,2}$'
    then (p_system ->> 'payDays')::integer else 3 end;
begin
  if v_billed_late then
    deadline := (p_billed at time zone 'Asia/Jakarta')::date + v_days;
  elsif coalesce(p_system ->> 'timing', 'sebelum') = 'sebelum' then
    deadline := (p_start at time zone 'Asia/Jakarta')::date;
    if p_start <= now() then
      late_days := v_today - deadline;
    end if;
    return;
  else
    deadline := (p_start at time zone 'Asia/Jakarta')::date + v_days;
  end if;
  -- Boleh dibayar sampai harinya habis.
  if v_today > deadline then
    late_days := v_today - deadline;
  end if;
end;
$$;

-- Batas bayar terlama yang sudah lewat di semua PB: tanggalnya, pukul 00.00
-- WIB. Hari penuh sejak itu sama dengan angka telat di app dan menentukan
-- ikonnya. Kosong kalau tidak ada yang telat.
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
     and public.due_needs_payment(d)
     and b.late_days is not null;
$$;

-- ---------------------------------------------------------------------------
-- Kalimat pengingat
-- ---------------------------------------------------------------------------

-- Tahapnya: belum telat, telat 0-2, 3-6, 7-13, 14-29, dan 30 hari ke atas.
-- Batas harinya sama dengan ikon app (Mood.kt).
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
  v_day date;
  v_deadline date;
  v_late integer;
  v_rp text;
  v_sesi text;
  v_batas text;
  v_telat text := '';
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
         (e.start_at at time zone 'Asia/Jakarta')::date, b.deadline, b.late_days
    into v_user, v_name, v_event, v_pb, v_day, v_deadline, v_late
    from public.members m
    join public.session_events e on e.id = new.event_id
    join public.pbs p on p.id = m.pb_id
   cross join lateral public.due_deadline(e.start_at, new.billed_at, p.dues_system) b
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
  v_sesi := format('%s %s, %s %s %s', v_event,
    hari[extract(dow from v_day)::int + 1],
    extract(day from v_day)::int,
    bulan[extract(month from v_day)::int],
    extract(year from v_day)::int);
  v_batas := format('%s, %s %s %s',
    hari[extract(dow from v_deadline)::int + 1],
    extract(day from v_deadline)::int,
    bulan[extract(month from v_deadline)::int],
    extract(year from v_deadline)::int);
  if v_late > 0 then
    v_telat := format(', telat %s hari', v_late);
  end if;
  -- Dua pilihan kalimat bergantian, supaya pengingat berikutnya tidak sama.
  v_a := public.reminders_sent(v_user, v_topic) % 2 = 0;

  -- Isinya selalu dibuka nama PB, karena satu orang bisa ikut beberapa PB.
  if v_late is null and v_deadline = v_day then
    -- Dibayar sebelum main, dan sesinya belum mulai.
    if v_a then
      v_title := 'Mau main? Iurannya dulu, ya 🏸';
      v_body := format('Dari %s: %s untuk %s. Batas bayarnya sebelum main.', v_pb, v_rp, v_sesi);
    else
      v_title := format('%s, iurannya sudah belum? 🙌', v_name);
      v_body := format('Dari %s: %s untuk %s. Bayar sekarang, mainnya jadi tenang.', v_pb, v_rp, v_sesi);
    end if;
  elsif v_late is null then
    if v_a then
      v_title := 'Oh iya, iurannya belum! 👀';
      v_body := format('Dari %s: %s untuk %s. Batas bayarnya %s.', v_pb, v_rp, v_sesi, v_batas);
    else
      v_title := format('%s, iurannya sudah belum? 🙌', v_name);
      v_body := format('Dari %s: %s untuk %s. Ditunggu sampai %s.', v_pb, v_rp, v_sesi, v_batas);
    end if;
  elsif v_late < 3 then
    if v_a then
      v_title := 'Oh iya, iurannya belum! 👀';
      v_body := format('Dari %s: %s untuk %s%s. Sebentar saja, kok.', v_pb, v_rp, v_sesi, v_telat);
    else
      v_title := format('%s, ada yang lupa dibayar 🏸', v_name);
      v_body := format('Dari %s: %s untuk %s%s.', v_pb,
        case when new.received > 0 then replace(v_rp, 'sisa ', 'sisa iuran ')
          else 'iuran ' || v_rp end, v_sesi, v_telat);
    end if;
  elsif v_late < 7 then
    if v_a then
      v_title := 'Sesinya sudah, bayarnya belum 😅';
      v_body := format('Dari %s: %s untuk %s%s. Yuk, dibereskan.', v_pb, v_rp, v_sesi, v_telat);
    else
      v_title := format('%s, sudah telat %s hari, lho ⏰', v_name, v_late);
      v_body := format('Dari %s: %s untuk %s belum dibayar.', v_pb, v_rp, v_sesi);
    end if;
  elsif v_late < 14 then
    if v_a then
      v_title := format('TELAT %s HARI, %s 😮', v_late, v_name);
      v_body := format('Dari %s: %s untuk %s belum dibayar. Yuk, bereskan hari ini.', v_pb, v_rp, v_sesi);
    else
      v_title := 'Seminggu lewat, iurannya mana? 😟';
      v_body := format('Dari %s: %s untuk %s%s. Masih ditunggu pengurus.', v_pb, v_rp, v_sesi, v_telat);
    end if;
  elsif v_late < 30 then
    if v_a then
      v_title := 'IURAN BELUM DIBAYAR ❗';
      v_body := format('Dari %s: %s untuk %s%s. Mohon dibayar hari ini.', v_pb, v_rp, v_sesi, v_telat);
    else
      v_title := format('Telat %s hari, %s. Kami menunggu 😔', v_late, v_name);
      v_body := format('Dari %s: %s untuk %s. Kalau ada kendala, kabari pengurus, ya.', v_pb, v_rp, v_sesi);
    end if;
  else
    if v_a then
      v_title := format('%s, iuranmu sampai beku 🧊', v_name);
      v_body := format('Dari %s: %s untuk %s%s. Yuk, cairkan hari ini.', v_pb, v_rp, v_sesi, v_telat);
    else
      v_title := format('TELAT %s HARI. Kabari pengurus, ya 🙏', v_late);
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

-- ---------------------------------------------------------------------------
-- Pesan diam saat iuran beres
-- ---------------------------------------------------------------------------

-- Sama seperti sebelumnya, tetapi dibandingkan menurut batas bayarnya.
create or replace function public.push_due_settled()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_topic text := 'iuran|' || old.event_id || '|' || old.member_id;
  v_user uuid;
  v_deadline date;
  v_late integer;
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

  -- Ikon mengikuti iuran yang telatnya paling lama. Kalau iuran ini belum
  -- telat atau bukan yang paling lama, ikonnya tidak berubah.
  select b.deadline, b.late_days into v_deadline, v_late
    from public.session_events e
    join public.pbs p on p.id = e.pb_id
   cross join lateral public.due_deadline(e.start_at, old.billed_at, p.dues_system) b
   where e.id = old.event_id;
  if found and v_late is null then
    return null;
  end if;
  v_since := public.due_unpaid_since(v_user);
  if v_since <= v_deadline::timestamp at time zone 'Asia/Jakarta' then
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

-- Semua fungsi di atas hanya dipanggil trigger atau fungsi lain.
revoke all on function
  public.dues_set_billed_at(),
  public.due_deadline(timestamptz, timestamptz, jsonb),
  public.due_unpaid_since(uuid),
  public.push_due_reminder(),
  public.push_due_settled()
from public, anon, authenticated;
