-- Notifikasi HP yang tetap masuk saat app tertutup.
--
-- Alurnya:
-- 1. App mendaftarkan alamat HP dari Firebase lewat register_push_device.
-- 2. Pengurus menekan "Ingatkan" sehingga dues.reminded_at berubah. Trigger
--    menaruh satu baris di push_queue, lalu memanggil Edge Function
--    `kirim-notifikasi` dengan id baris itu.
-- 3. Fungsi mengambil isinya lewat claim_push, mengirimnya lewat Firebase
--    Cloud Messaging, lalu mencatat hasilnya lewat finish_push.
--
-- Edge Function dipanggil tanpa kunci. Yang dikirim ke sana hanya id acak,
-- dan satu baris hanya bisa diambil sekali, jadi memanggilnya sembarangan
-- tidak bisa mengirim notifikasi baru atau membaca isi apa pun.
--
-- Data tetap di Supabase. Firebase hanya mengantar notifikasinya.
-- Aman dijalankan ulang.

-- pg_net memanggil Edge Function dari database. Di Postgres lokal untuk tes,
-- ekstensi ini tidak ada dan diganti tiruan.
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_net') then
    create extension if not exists pg_net with schema extensions;
  end if;
end $$;

begin;

-- ---------------------------------------------------------------------------
-- HP yang dipakai tiap akun
-- ---------------------------------------------------------------------------

create table if not exists public.push_devices (
  -- Alamat HP dari Firebase (Firebase Installation ID).
  fid text primary key check (char_length(fid) between 16 and 256),
  user_id uuid not null references auth.users (id) on delete cascade,
  platform text not null check (platform in ('android', 'ios')),
  updated_at timestamptz not null default now()
);

create index if not exists push_devices_user_idx on public.push_devices (user_id);

-- Tanpa policy: app tidak bisa membaca atau mengubah tabel ini langsung.
alter table public.push_devices enable row level security;
revoke all on public.push_devices from anon, authenticated;
grant select, insert, update, delete on public.push_devices to service_role;

-- Satu HP hanya milik akun yang terakhir masuk di situ, supaya tagihan akun
-- sebelumnya tidak muncul di HP yang sudah berganti pemakai.
create or replace function public.register_push_device(p_fid text, p_platform text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Masuk dulu.' using errcode = '42501';
  end if;
  insert into public.push_devices (fid, user_id, platform)
  values (p_fid, auth.uid(), p_platform)
  on conflict (fid) do update
    set user_id = excluded.user_id,
        platform = excluded.platform,
        updated_at = now();
end;
$$;

revoke all on function public.register_push_device(text, text) from public, anon;
grant execute on function public.register_push_device(text, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Antrean notifikasi
-- ---------------------------------------------------------------------------

create table if not exists public.push_queue (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  -- Notifikasi dengan topik yang sama saling menggantikan di HP.
  topic text not null,
  title text not null,
  body text not null,
  created_at timestamptz not null default now(),
  claimed_at timestamptz,
  -- Jumlah HP yang berhasil dikirimi. Null berarti belum selesai.
  sent integer,
  error text
);

create index if not exists push_queue_topic_idx
  on public.push_queue (user_id, topic, created_at);

alter table public.push_queue enable row level security;
revoke all on public.push_queue from anon, authenticated;
grant select, insert, update, delete on public.push_queue to service_role;

-- Mengambil satu notifikasi untuk dikirim. Null kalau tidak ada atau sudah
-- pernah diambil.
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
  return jsonb_build_object(
    'topic', q.topic,
    'title', q.title,
    'body', q.body,
    'fids', coalesce(
      (select jsonb_agg(t.fid) from public.push_devices t where t.user_id = q.user_id),
      '[]'::jsonb
    )
  );
end;
$$;

-- Mencatat hasil kirim dan membuang alamat HP yang sudah tidak berlaku.
create or replace function public.finish_push(
  p_id uuid,
  p_sent integer,
  p_dead text[] default '{}',
  p_error text default null
)
returns void
language sql
security definer
set search_path = ''
as $$
  delete from public.push_devices where fid = any (p_dead);
  update public.push_queue
     set sent = p_sent, error = left(p_error, 500)
   where id = p_id;
$$;

revoke all on function public.claim_push(uuid) from public, anon, authenticated;
revoke all on function public.finish_push(uuid, integer, text[], text) from public, anon, authenticated;
grant execute on function public.claim_push(uuid) to service_role;
grant execute on function public.finish_push(uuid, integer, text[], text) to service_role;

-- ---------------------------------------------------------------------------
-- Pengingat iuran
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
  v_user uuid;
  v_event text;
  v_pb text;
  v_start timestamp;
  v_topic text := 'iuran|' || new.event_id || '|' || new.member_id;
  v_id uuid;
begin
  -- Syaratnya sama dengan pengingat di app: belum lunas, tidak batal, tidak
  -- sedang dikembalikan, dan buktinya tidak sedang dicek.
  if new.reminded_at is null
     or new.paid
     or new.cancelled_at is not null
     or new.refund_status is not null
     or new.proof_status = 'menunggu'
     -- Terkirim terlambat karena HP pengurus lama tanpa internet.
     or new.reminded_at < now() - interval '1 day' then
    return null;
  end if;

  select m.user_id, e.title, p.name, e.start_at at time zone 'Asia/Jakarta'
    into v_user, v_event, v_pb, v_start
    from public.members m
    join public.session_events e on e.id = new.event_id
    join public.pbs p on p.id = m.pb_id
   where m.id = new.member_id and m.archived_at is null;
  if v_user is null then
    return null; -- Member tanpa akun diingatkan lewat WhatsApp.
  end if;

  -- App sudah membatasi sekali sehari. Ini menjaga batas yang sama walau
  -- datanya diubah tanpa lewat app.
  if exists (
    select 1 from public.push_queue q
     where q.user_id = v_user and q.topic = v_topic
       and q.created_at > now() - interval '20 hours'
       -- Yang gagal terkirim boleh dicoba lagi.
       and coalesce(q.sent, 1) > 0
  ) then
    return null;
  end if;

  insert into public.push_queue (user_id, topic, title, body)
  values (
    v_user,
    v_topic,
    'Pengurus ' || v_pb || ' mengingatkan iuran',
    format(
      'Rp%s untuk %s, %s, %s %s belum dibayar.',
      replace(to_char(new.amount, 'FM999,999,999'), ',', '.'),
      v_event,
      hari[extract(dow from v_start)::int + 1],
      extract(day from v_start)::int,
      bulan[extract(month from v_start)::int]
    )
  )
  returning id into v_id;

  perform net.http_post(
    url := 'https://nbmssaxkvrobuuvttjlf.supabase.co/functions/v1/kirim-notifikasi',
    body := jsonb_build_object('id', v_id),
    timeout_milliseconds := 10000
  );
  return null;
exception when others then
  -- Notifikasi yang gagal tidak boleh menggagalkan pengingat atau
  -- perubahan iuran lain. Di app, pengingatnya tetap tercatat.
  raise warning 'Notifikasi iuran gagal disiapkan: %', sqlerrm;
  return null;
end;
$$;

revoke all on function public.push_due_reminder() from public, anon, authenticated;

drop trigger if exists dues_push_reminder_insert on public.dues;
create trigger dues_push_reminder_insert
  after insert on public.dues
  for each row when (new.reminded_at is not null)
  execute function public.push_due_reminder();

drop trigger if exists dues_push_reminder_update on public.dues;
create trigger dues_push_reminder_update
  after update on public.dues
  for each row when (new.reminded_at is distinct from old.reminded_at)
  execute function public.push_due_reminder();

commit;
