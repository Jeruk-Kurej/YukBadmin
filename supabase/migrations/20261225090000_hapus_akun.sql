-- Hapus akun dari dalam app, dan PB yang berpindah pemilik.
--
-- PB tidak ikut hilang selama masih ada orang lain di dalamnya yang punya akun.
-- Urutan pemilik berikutnya (lihat pb_successors):
-- 1. pengurus lain,
-- 2. member tetap yang paling lama,
-- 3. member insidental yang paling lama.
-- Pemilik lama boleh memilih sendiri orangnya sebelum menghapus akun, atau
-- menyerahkan PB-nya tanpa menghapus akun (transfer_pb).
--
-- Yang terjadi saat sebuah akun dihapus:
-- - PB miliknya diteruskan. Kalau tidak ada orang lain yang punya akun, PB itu
--   ikut terhapus.
-- - Di PB lain dia keluar seperti member yang dihapus pengurus: jawaban ikut,
--   kehadiran, dan tagihan yang belum dibayar hilang, dan daftar tunggu maju.
--   Uang yang sudah masuk tetap di kas, tanpa nama dan nomornya.
-- - Toko, produk, lomba, profil, dan semua fotonya terhapus.
--
-- Aturannya dipasang di auth.users, jadi berlaku juga kalau akunnya dihapus
-- dari dashboard Supabase. Semuanya satu transaksi: berhasil semua atau tidak
-- ada yang berubah. Aman dijalankan ulang.

begin;

-- ---------------------------------------------------------------------------
-- Pemilik baru belum menampilkan nomornya
-- ---------------------------------------------------------------------------
-- Nama, nomor, dan foto pemilik PB bisa dilihat siapa saja. Orang yang menerima
-- PB belum tentu mau nomornya langsung tampil, jadi ketiganya kosong sampai dia
-- menyimpan nomornya sendiri di Profil PB. Nomor kosong juga penanda di app
-- bahwa PB ini baru berpindah tangan.

do $$
declare
  c record;
begin
  for c in
    select conname from pg_constraint
     where conrelid = 'public.pbs'::regclass and contype = 'c'
       and pg_get_constraintdef(oid) like '%manager_whatsapp%'
  loop
    execute format('alter table public.pbs drop constraint %I', c.conname);
  end loop;
end $$;
alter table public.pbs
  add constraint pbs_manager_whatsapp_check
  check (manager_whatsapp = '' or manager_whatsapp ~ '^62[0-9]{8,13}$');

create or replace function public.pb_manager_photo_from_owner()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.manager_whatsapp = '' then
    new.manager_photo_url := null;
    return new;
  end if;
  -- Tanpa pemilik atau tanpa foto, hasilnya null.
  new.manager_photo_url :=
    (select avatar_url from public.profiles where id = new.owner_id);
  if tg_op = 'UPDATE' then
    if old.manager_whatsapp = '' then
      new.manager_name := coalesce(
        (select btrim(name) from public.profiles
          where id = new.owner_id and char_length(btrim(name)) between 2 and 80),
        new.manager_name
      );
    end if;
  end if;
  return new;
end;
$$;

revoke all on function public.pb_manager_photo_from_owner() from public;

-- Sama seperti sebelumnya, kecuali PB yang pemilik barunya belum menampilkan
-- nomornya: namanya juga belum ikut tampil.
create or replace function public.profile_name_to_pbs()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.name is distinct from old.name
     and char_length(new.name) between 2 and 80 then
    update public.pbs set manager_name = new.name
      where owner_id = new.id and manager_whatsapp <> ''
        and manager_name is distinct from new.name;
    update public.pb_managers set name = new.name
      where user_id = new.id and name is distinct from new.name;
    update public.members set name = new.name
      where user_id = new.id and name is distinct from new.name;
  end if;
  return null;
end;
$$;

revoke all on function public.profile_name_to_pbs() from public;

-- Sama seperti sebelumnya, tetapi diperiksa lebih dulu. "on conflict do
-- nothing" saja tidak cukup: batas member PB Gratis ditolak sebelum bentrokan
-- itu terlihat, jadi PB yang penuh tidak bisa berpindah pemilik.
create or replace function public.pb_manager_join_as_member()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status = 'aktif' and new.user_id is not null
     and (tg_op = 'INSERT'
          or old.status is distinct from new.status
          or old.user_id is distinct from new.user_id)
     and not exists (
       select 1 from public.members
        where pb_id = new.pb_id and user_id = new.user_id
     ) then
    insert into public.members (pb_id, user_id, name, type, whatsapp)
    select new.pb_id, new.user_id, new.name,
           case when 'tetap' = any (p.member_types) then 'tetap' else 'insidental' end,
           new.whatsapp
    from public.pbs p
    where p.id = new.pb_id
    on conflict (pb_id, user_id) do nothing;
  end if;
  return null;
end;
$$;

revoke all on function public.pb_manager_join_as_member() from public;

-- ---------------------------------------------------------------------------
-- Berkas yang harus dibuang
-- ---------------------------------------------------------------------------
-- Isi Storage hanya bisa dihapus lewat API-nya, bukan lewat SQL. Server
-- mencatat berkas mana yang harus dibuang, lalu app menghapusnya dengan sesi
-- yang masih berlaku sesaat setelah akunnya hilang. Yang tertinggal karena
-- internet putus dibersihkan app milik admin.

create table if not exists public.deleted_files (
  bucket_id text not null,
  name text not null,
  -- Akun yang dihapus. Tanpa foreign key, karena akunnya memang sudah tidak ada.
  user_id uuid not null,
  created_at timestamptz not null default now(),
  primary key (bucket_id, name)
);

-- Tanpa policy: app hanya membacanya lewat deleted_files_left.
alter table public.deleted_files enable row level security;
revoke all on public.deleted_files from anon, authenticated;

create or replace function public.is_deleted_file(p_bucket text, p_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.deleted_files
     where bucket_id = p_bucket and name = p_name
       and (user_id = auth.uid() or public.is_admin())
  );
$$;

revoke all on function public.is_deleted_file(text, text) from public, anon;
grant execute on function public.is_deleted_file(text, text) to authenticated;

-- Menghapus lewat API Storage butuh izin membaca dan menghapus.
drop policy if exists yb_berkas_dibuang_select on storage.objects;
create policy yb_berkas_dibuang_select on storage.objects
  for select to authenticated
  using (public.is_deleted_file(bucket_id, name));

drop policy if exists yb_berkas_dibuang_delete on storage.objects;
create policy yb_berkas_dibuang_delete on storage.objects
  for delete to authenticated
  using (public.is_deleted_file(bucket_id, name));

-- Berkas yang masih harus dibuang akun ini. Admin melihat semua yang tersisa.
create or replace function public.deleted_files_left()
returns table (bucket_id text, name text)
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.deleted_files f
   where not exists (
     select 1 from storage.objects o
      where o.bucket_id = f.bucket_id and o.name = f.name
   );
  return query
    select f.bucket_id, f.name from public.deleted_files f
     where f.user_id = auth.uid() or public.is_admin()
     order by f.bucket_id, f.name;
end;
$$;

revoke all on function public.deleted_files_left() from public, anon;
grant execute on function public.deleted_files_left() to authenticated;

-- Menandai semua isi satu folder.
create or replace function public.mark_folder_deleted(
  p_bucket text, p_folder text, p_user uuid
)
returns void
language sql
security definer
set search_path = ''
as $$
  insert into public.deleted_files (bucket_id, name, user_id)
  select o.bucket_id, o.name, p_user
    from storage.objects o
   where o.bucket_id = p_bucket and starts_with(o.name, p_folder || '/')
  on conflict do nothing;
$$;

-- ---------------------------------------------------------------------------
-- Pemilik berikutnya
-- ---------------------------------------------------------------------------

-- Calon pemilik sebuah PB selain p_owner, dari yang paling berhak.
--
-- Undangan pengurus belum tertaut ke akun, jadi pengurus yang diundang dikenali
-- dari nomor WhatsApp-nya di daftar member.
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
        on i.pb_id = m.pb_id and i.status = 'diundang' and i.whatsapp = m.whatsapp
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

-- Memberi tahu pemilik baru di HP-nya. Memakai jenis "iuran" karena itulah
-- jenis yang ditampilkan sebagai notifikasi; topiknya sendiri, jadi tidak
-- menggantikan pengingat iuran.
create or replace function public.push_new_owner(
  p_user uuid, p_pb text, p_pb_name text, p_account_deleted boolean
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
  values (
    p_user, 'iuran', 'pemilik|' || p_pb,
    format('Kamu sekarang pemilik %s 🏸', p_pb_name),
    case when p_account_deleted
      then 'Pemilik sebelumnya menghapus akunnya, jadi PB ini diteruskan ke kamu.'
      else 'Pemilik sebelumnya menyerahkan PB ini ke kamu.'
    end || ' Buka app untuk mengisi nomor WhatsApp dan cara bayar.'
  )
  returning id into v_id;
  perform public.dispatch_push(v_id);
exception when others then
  -- Kabar yang gagal tidak boleh menggagalkan perpindahannya. Di app, pemilik
  -- baru tetap melihatnya.
  raise warning 'Kabar pemilik baru gagal disiapkan: %', sqlerrm;
end;
$$;

-- Memindahkan PB dari p_from ke p_to. Pemanggil sudah memastikan p_to ada di
-- pb_successors. Member, jadwal, iuran, dan PB Plus tidak berubah.
create or replace function public.pb_hand_over(
  p_pb text, p_from uuid, p_to uuid, p_account_deleted boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
  v_whatsapp text;
  v_pb_name text;
begin
  -- Dikunci supaya akun penerimanya tidak terhapus di tengah jalan. Yang sedang
  -- dihapus saat ini dianggap sudah tidak ada, bukan ditunggu: keduanya bisa
  -- saling menunggu.
  perform 1 from auth.users where id = p_to for key share skip locked;
  if not found then
    raise exception 'Calon pemilik ini sudah tidak punya akun. Muat ulang, lalu pilih lagi.'
      using errcode = 'P0002';
  end if;

  v_name := coalesce(
    (select btrim(p.name) from public.profiles p
      where p.id = p_to and char_length(btrim(p.name)) between 2 and 80),
    (select btrim(m.name) from public.members m
      where m.pb_id = p_pb and m.user_id = p_to
        and char_length(btrim(m.name)) between 2 and 80),
    'Pengurus baru'
  );
  v_whatsapp := coalesce(
    (select m.whatsapp from public.pb_managers m
      where m.pb_id = p_pb and m.user_id = p_to),
    (select m.whatsapp from public.members m
      where m.pb_id = p_pb and m.user_id = p_to)
  );

  -- Undangan pengurus untuk orang yang sama tidak diperlukan lagi.
  delete from public.pb_managers
   where pb_id = p_pb and user_id is null and whatsapp = v_whatsapp;

  if exists (
    select 1 from public.pb_managers where pb_id = p_pb and user_id = p_to
  ) then
    delete from public.pb_managers where pb_id = p_pb and user_id = p_from;
    update public.pb_managers set role = 'pemilik', status = 'aktif'
     where pb_id = p_pb and user_id = p_to;
  else
    -- Barisnya diganti di tempat, bukan ditambah: PB Gratis hanya boleh punya
    -- satu pengurus.
    update public.pb_managers
       set user_id = p_to, role = 'pemilik', status = 'aktif',
           name = v_name, whatsapp = v_whatsapp, created_at = now()
     where pb_id = p_pb and user_id = p_from;
    if not found then
      insert into public.pb_managers (pb_id, user_id, role, status, name, whatsapp)
      values (p_pb, p_to, 'pemilik', 'aktif', v_name, v_whatsapp);
    end if;
  end if;

  update public.pbs
     set owner_id = p_to, manager_name = 'Pengurus baru', manager_whatsapp = ''
   where id = p_pb
  returning name into v_pb_name;
  -- Berisi rekening pemilik lama. Kalau dibiarkan, member terus transfer ke situ.
  update public.pb_private set payment_info = null where pb_id = p_pb;

  -- Tidak mengubah apa pun, tetapi membuat app keduanya yang sedang terbuka
  -- memuat ulang PB-nya lewat Realtime.
  update public.members set type = type
   where pb_id = p_pb and user_id in (p_from, p_to);

  perform public.push_new_owner(p_to, p_pb, v_pb_name, p_account_deleted);
end;
$$;

-- ---------------------------------------------------------------------------
-- Melepas satu akun dari semua datanya
-- ---------------------------------------------------------------------------

-- Mengeluarkan satu member lewat jalan yang sama dengan "Hapus member" di app,
-- lalu menghapus identitas dari catatan uang yang tersisa.
create or replace function public.forget_member(p_member text, p_user uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_pb text;
begin
  select pb_id into v_pb from public.members where id = p_member for update;
  if not found then
    return;
  end if;

  -- Bukti transfer memuat nama dan rekening. Satu berkas bisa dipakai beberapa
  -- iuran, jadi yang masih dipakai member lain tidak dibuang.
  insert into public.deleted_files (bucket_id, name, user_id)
  select distinct 'bukti-transfer', f.name, p_user
    from public.dues d
   cross join lateral unnest(array_append(d.part_proofs, d.proof_path)) as f(name)
   where d.member_id = p_member
     and f.name is not null
     and not exists (
       select 1 from public.dues o
        where o.member_id <> p_member
          and (o.proof_path = f.name or f.name = any (o.part_proofs))
     )
  on conflict do nothing;
  update public.dues
     set proof_path = null, proof_status = null, proof_reason = null,
         proof_sent_at = null, part_proofs = '{}', refund_reason = null
   where member_id = p_member;

  -- Pengembalian yang belum selesai ditutup dan uangnya tetap di kas. Kalau
  -- dibiarkan, pengurus melihat permintaan tanpa nama yang tidak bisa diurus.
  update public.dues
     set refund_status = 'tidakKembali', refund_requested = false,
         refund_rejected = false
   where member_id = p_member and refund_status in ('perlu', 'diajukan');

  -- Yang baru dibayar sebagian dicatat lunas sebesar uang yang masuk, supaya
  -- tidak tertinggal sebagai tunggakan tanpa nama.
  update public.dues
     set amount = received, paid = true, paid_at = coalesce(received_at, now())
   where member_id = p_member and not paid and received > 0 and refund_status is null;

  update public.session_events set usage = usage - p_member
   where pb_id = v_pb and usage ? p_member;

  -- Trigger members_before_delete membuang tagihan yang belum dibayar,
  -- kehadiran, dan jawaban ikut. Barisnya diarsipkan kalau masih ada uangnya.
  delete from public.members where id = p_member;
  update public.members
     set user_id = null, name = 'Akun dihapus', whatsapp = null,
         photo_url = null, level = null
   where id = p_member;
end;
$$;

-- Menghapus PB yang tidak punya penerus. Sesi dan member dihapus lebih dulu:
-- kalau PB-nya langsung dihapus, trigger member mencoba menyimpan arsip untuk PB
-- yang sudah tidak ada.
create or replace function public.close_pb(p_pb text, p_user uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.mark_folder_deleted('pb-media', p_pb, p_user);
  perform public.mark_folder_deleted('bukti-transfer', p_pb, p_user);
  delete from public.session_events where pb_id = p_pb;
  delete from public.members where pb_id = p_pb;
  delete from public.pbs where id = p_pb;
end;
$$;

-- Melepas p_user dari semua data. p_successors berisi pilihan pemilik baru:
-- {"<id PB>": "<id akun>"}. Pilihan yang kosong atau tidak berlaku memakai
-- urutan pb_successors. Aman dipanggil dua kali.
create or replace function public.release_account(
  p_user uuid, p_successors jsonb default '{}'
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
  v_to uuid;
  v_old text[];
begin
  -- Alamat HP-nya dulu, supaya perubahan di bawah tidak mengirim notifikasi ke
  -- akun yang sedang dihapus.
  delete from public.push_devices where user_id = p_user;
  delete from public.push_queue where user_id = p_user;

  -- Catatan lamanya di PB yang dulu sudah mengeluarkannya: tautan ke akunnya
  -- sudah lepas, tetapi nama dan nomornya masih ada. Dikumpulkan sekarang,
  -- sebelum baris pengurusnya berpindah. Permintaan gabung dari orang ini tidak
  -- dicocokkan lewat nomornya, karena nomor di situ bebas diketik.
  select array_agg(m.id) into v_old
    from public.members m
   where m.archived_at is not null and m.user_id is null
     and (m.id in (select j.member_id from public.join_requests j
                    where j.user_id = p_user)
          or exists (select 1 from public.pb_managers g
                      where g.user_id = p_user and g.pb_id = m.pb_id
                        and g.whatsapp = m.whatsapp));

  for r in
    select id from public.pbs where owner_id = p_user order by created_at, id for update
  loop
    select s.user_id into v_to
      from public.pb_successors(r.id, p_user) s
      join auth.users u on u.id = s.user_id
     order by s.user_id::text is distinct from (p_successors ->> r.id), s.place
     limit 1
       for key share of u skip locked;
    if v_to is not null then
      perform public.pb_hand_over(r.id, p_user, v_to, true);
    elsif exists (select 1 from public.pb_successors(r.id, p_user)) then
      raise exception 'Data PB ini sedang berubah. Coba lagi sebentar lagi.'
        using errcode = 'P0001';
    else
      perform public.close_pb(r.id, p_user);
    end if;
  end loop;

  for r in
    select id from public.members where user_id = p_user or id = any (v_old)
  loop
    perform public.forget_member(r.id, p_user);
  end loop;

  for r in select id from public.shops where owner_id = p_user loop
    perform public.mark_folder_deleted('toko-media', r.id, p_user);
    delete from public.shops where id = r.id;
  end loop;

  -- Lomba yang dipasang admin adalah info dari app, jadi tetap tampil.
  if not exists (select 1 from public.admins where user_id = p_user) then
    delete from public.competitions where created_by = p_user;
  end if;

  perform public.mark_folder_deleted('profil-media', p_user::text, p_user);
  insert into public.deleted_files (bucket_id, name, user_id)
  select o.bucket_id, o.name, p_user
    from storage.objects o
   where o.bucket_id = 'lomba-media' and starts_with(o.name, p_user::text || '/')
     and not exists (
       select 1 from public.competitions c where position(o.name in c.poster_url) > 0
     )
  on conflict do nothing;
  -- Bukti yang dia unggah tetapi tidak dipakai iuran mana pun. Bukti yang dia
  -- unggahkan untuk member lain sebagai pengurus tetap ada.
  insert into public.deleted_files (bucket_id, name, user_id)
  select o.bucket_id, o.name, p_user
    from storage.objects o
   where o.bucket_id = 'bukti-transfer'
     and (storage.foldername(o.name))[3] = p_user::text
     and not exists (
       select 1 from public.dues d
        where d.proof_path = o.name or o.name = any (d.part_proofs)
     )
  on conflict do nothing;
end;
$$;

-- Penjaga terakhir: akun yang dihapus dari dashboard Supabase melewati aturan
-- yang sama, jadi tidak pernah ada PB tanpa pemilik.
create or replace function public.auth_user_before_delete()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- Penghapusan akun berjalan satu per satu. Tanpa ini, pemilik dan penerusnya
  -- yang menghapus akun bersamaan bisa meninggalkan PB tanpa pemilik.
  perform pg_advisory_xact_lock(hashtext('yukbadmin.hapus_akun'));
  perform public.release_account(old.id);
  return old;
end;
$$;

drop trigger if exists on_auth_user_deleted on auth.users;
create trigger on_auth_user_deleted
  before delete on auth.users
  for each row execute function public.auth_user_before_delete();

-- Semua fungsi di atas hanya dipanggil trigger atau fungsi di bawah.
revoke all on function
  public.mark_folder_deleted(text, text, uuid),
  public.pb_successors(text, uuid),
  public.push_new_owner(uuid, text, text, boolean),
  public.pb_hand_over(text, uuid, uuid, boolean),
  public.forget_member(text, uuid),
  public.close_pb(text, uuid),
  public.release_account(uuid, jsonb),
  public.auth_user_before_delete()
from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Dipanggil app
-- ---------------------------------------------------------------------------

-- Calon pemilik PB milik akun ini. Kosong untuk PB orang lain.
create or replace function public.pb_successor_list(p_pb text)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', s.user_id, 'name', s.name, 'photo_url', s.photo_url,
           'role', s.role, 'since', s.since) order by s.place), '[]'::jsonb)
    from public.pb_successors(p_pb, auth.uid()) s
   where public.is_pb_owner(p_pb);
$$;

-- Menyerahkan PB tanpa menghapus akun. Pemilik lama jadi member biasa.
create or replace function public.transfer_pb(p_pb text, p_to uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform pg_advisory_xact_lock(hashtext('yukbadmin.hapus_akun'));
  if not public.is_pb_owner(p_pb) then
    raise exception 'Hanya pemilik PB yang bisa menyerahkannya.' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.pb_successors(p_pb, auth.uid()) s where s.user_id = p_to
  ) then
    raise exception 'Orang ini sudah tidak ada di PB ini. Muat ulang, lalu pilih lagi.'
      using errcode = 'P0002';
  end if;
  perform public.pb_hand_over(p_pb, auth.uid(), p_to, false);
end;
$$;

create or replace function public.is_last_admin(p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.admins where user_id = p_user)
    and (select count(*) from public.admins) = 1;
$$;

-- Apa yang terjadi pada PB milik akun ini kalau akunnya dihapus, untuk
-- ditunjukkan lebih dulu di halaman Hapus akun.
create or replace function public.account_deletion_plan()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'last_admin', public.is_last_admin(auth.uid()),
    'pbs', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', p.id, 'name', p.name, 'members', p.member_count,
               'plan_until', case when p.plan_until > now() then p.plan_until end,
               'successors', public.pb_successor_list(p.id)
             ) order by lower(p.name), p.id)
        from public.pbs p
       where p.owner_id = auth.uid()
    ), '[]'::jsonb)
  );
$$;

-- Menghapus akun yang sedang masuk. p_successors: pemilik baru yang dipilih,
-- {"<id PB>": "<id akun>"}. p_closing: PB yang sudah disetujui ikut terhapus.
-- Keadaannya bisa berubah sejak halamannya dibuka, jadi diperiksa lagi di sini.
create or replace function public.delete_my_account(
  p_successors jsonb default '{}', p_closing text[] default '{}'
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_me uuid := auth.uid();
  r record;
begin
  if v_me is null then
    raise exception 'Masuk dulu.' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtext('yukbadmin.hapus_akun'));
  perform 1 from auth.users where id = v_me for update;
  if not found then
    -- Percobaan sebelumnya sudah berhasil, hanya jawabannya yang tidak sampai.
    return;
  end if;
  if public.is_last_admin(v_me) then
    raise exception 'Kamu satu-satunya admin YukBadmin. Jadikan akun lain admin dulu.'
      using errcode = 'P0001';
  end if;

  for r in
    select p.id, p.name, p_successors ->> p.id as chosen,
           (select array_agg(s.user_id::text)
              from public.pb_successors(p.id, v_me) s) as candidates
      from public.pbs p
     where p.owner_id = v_me
  loop
    if r.candidates is null and not r.id = any (coalesce(p_closing, '{}')) then
      raise exception '% sekarang tidak punya calon pemilik lagi. Periksa dulu, lalu ulangi.', r.name
        using errcode = 'P0002';
    end if;
    if r.candidates is not null and r.chosen is not null
       and not r.chosen = any (r.candidates) then
      raise exception 'Calon pemilik % sudah tidak ada di PB itu. Pilih orang lain, lalu ulangi.', r.name
        using errcode = 'P0002';
    end if;
  end loop;

  perform public.release_account(v_me, p_successors);

  -- Dokumentasi Supabase masih menyebut pemilik berkas Storage tidak bisa
  -- dihapus. Kunci penyebabnya sudah dilepas di versi sekarang; kalau project
  -- ini masih punya, pemilik berkasnya dikosongkan dulu.
  if exists (
    select 1 from pg_catalog.pg_constraint
     where contype = 'f' and conrelid = 'storage.objects'::regclass
       and confrelid = 'auth.users'::regclass
  ) then
    update storage.objects set owner = null where owner = v_me;
  end if;

  delete from auth.users where id = v_me;
end;
$$;

revoke all on function public.is_last_admin(uuid) from public, anon, authenticated;
revoke all on function
  public.pb_successor_list(text),
  public.transfer_pb(text, uuid),
  public.account_deletion_plan(),
  public.delete_my_account(jsonb, text[])
from public, anon;
grant execute on function
  public.pb_successor_list(text),
  public.transfer_pb(text, uuid),
  public.account_deletion_plan(),
  public.delete_my_account(jsonb, text[])
to authenticated;

commit;
