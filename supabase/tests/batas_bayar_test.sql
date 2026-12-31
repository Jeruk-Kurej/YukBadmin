-- Uji batas bayar iuran. Hitungannya harus sama dengan test/pay_deadline_test.dart.
-- Jalankan setelah tiruan dan semua migrasi. Jangan dijalankan di project
-- Supabase sungguhan: tes ini menambah pengguna palsu ke auth.users.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil_batas (no serial, label text, ok boolean);
create function public._okb(label text, ok boolean) returns void
language sql as $$ insert into public._hasil_batas (label, ok) values (label, coalesce(ok, false)) $$;
grant insert, select on public._hasil_batas to authenticated;
grant usage on sequence public._hasil_batas_no_seq to authenticated;
delete from public.push_queue;

-- Tanggal di Indonesia bagian barat, sekian hari dari hari ini.
create function public._hari(n integer) returns date
language sql as $$ select (now() at time zone 'Asia/Jakarta')::date + n $$;
-- Batas bayar dan telatnya dalam satu teks. Mulai dan tagihannya dihitung
-- dari hari ini: "-3 19:00" adalah tiga hari lalu pukul 19.00 WIB.
create function public._waktu(s text) returns timestamptz
language sql as $$
  select (public._hari(split_part(s, ' ', 1)::integer) + split_part(s, ' ', 2)::time) at time zone 'Asia/Jakarta'
$$;
create function public._batas(mulai text, ditagih text, aturan jsonb) returns text
language sql as $$
  select format('%s, %s', b.deadline - public._hari(0), coalesce(b.late_days::text, 'belum'))
    from public.due_deadline(public._waktu(mulai), public._waktu(ditagih), aturan) b
$$;

-- ---------------- Hitungannya ----------------
select public._okb('batas: ' || label, public._batas(mulai, ditagih, aturan::jsonb) = harap)
from (values
  ('sebelum main, besok', '1 19:00', null, '{"timing": "sebelum"}', '1, belum'),
  ('sebelum main, kemarin malam', '-1 23:59', null, '{"timing": "sebelum"}', '-1, 1'),
  ('sebelum main, 10 hari lalu', '-10 19:00', null, '{"timing": "sebelum"}', '-10, 10'),
  ('sebelum main tidak memakai pilihan harinya', '-1 19:00', null, '{"timing": "sebelum", "payDays": 7}', '-1, 1'),
  ('PB lama tanpa aturan', '-2 19:00', null, '{}', '-2, 2'),
  ('setelah main, hari terakhir', '-3 19:00', null, '{"timing": "setelahTetap"}', '0, belum'),
  ('setelah main, lewat sehari', '-4 00:01', null, '{"timing": "setelahTetap"}', '-1, 1'),
  ('per orang, 1 hari', '-4 19:00', null, '{"timing": "perOrang", "payDays": 1}', '-3, 3'),
  ('per orang, 7 hari', '-4 19:00', null, '{"timing": "perOrang", "payDays": 7}', '3, belum'),
  ('ditagih sebelum sesinya', '-10 19:00', '-20 08:00', '{"timing": "sebelum"}', '-10, 10'),
  ('sebelum main, baru ditagih kemarin', '-10 19:00', '-1 08:00', '{"timing": "sebelum"}', '2, belum'),
  ('setelah main, baru ditagih 5 hari lalu', '-10 19:00', '-5 08:00', '{"timing": "setelahTetap"}', '-2, 2'),
  ('pilihan yang aneh dianggap 3 hari', '-4 19:00', null, '{"timing": "perOrang", "payDays": "x"}', '-1, 1'),
  ('pilihan kosong dianggap 3 hari', '-4 19:00', null, '{"timing": "perOrang", "payDays": null}', '-1, 1')
) v(label, mulai, ditagih, aturan, harap);
select public._okb('sebelum main: lewat tepat saat sesinya mulai',
  (select late_days = 0 from public.due_deadline(now(), null, '{"timing": "sebelum"}'))
  and (select late_days is null from public.due_deadline(now() + interval '1 second', null, '{"timing": "sebelum"}')));

-- ---------------- Waktu tagihan ----------------
insert into auth.users (id, email, raw_user_meta_data) values
  ('99999999-0000-0000-0000-00000000000a', 'pengurus9@contoh.id', '{"name":"Pengurus"}'),
  ('99999999-0000-0000-0000-00000000000b', 'member9@contoh.id', '{"name":"Budi Santoso"}');
set role authenticated;
set request.jwt.claim.sub = '99999999-0000-0000-0000-00000000000a';
insert into public.pbs (id, name, venue, district, area, quota, min_level, max_level, member_types, fee_per_session, manager_name, manager_whatsapp, dues_system)
  values ('pb-batas', 'PB Batas', 'GOR Uji', 'Gubeng', 'Surabaya Timur', 20, 'f', 'c', '{tetap}', 30000, 'Andi', '628122223333',
    '{"timing": "setelahTetap", "cancelHours": 24, "payDays": 3}');
reset role;
-- Pengingat lewat app hanya untuk PB Plus.
update public.pbs set plan_until = now() + interval '30 days' where id = 'pb-batas';
insert into public.members (id, pb_id, name, type, user_id) values
  ('mb-budi', 'pb-batas', 'Budi Santoso', 'tetap', '99999999-0000-0000-0000-00000000000b');
insert into public.session_events (id, pb_id, title, start_at, duration_minutes, venue) values
  ('eb-1', 'pb-batas', 'Latihan rutin', public._waktu('-10 08:00'), 120, 'GOR Uji'),
  ('eb-2', 'pb-batas', 'Latihan sore', public._waktu('-5 08:00'), 120, 'GOR Uji');

create function public._ditagih(e text) returns timestamptz
language sql as $$ select billed_at from public.dues where event_id = e $$;
grant execute on function public._ditagih(text) to authenticated;
-- Tagihan dari sebelum kolomnya ada, atau yang dibuat pada waktu tertentu.
create function public._tagih(e text, w timestamptz) returns void language plpgsql as $$
begin
  perform set_config('session_replication_role', 'replica', true);
  update public.dues set billed_at = w where event_id = e;
  perform set_config('session_replication_role', 'origin', true);
end $$;

set role authenticated;
insert into public.dues (event_id, member_id, amount, billed_at) values ('eb-1', 'mb-budi', 30000, '2020-01-01');
select public._okb('waktu tagihan diisi server, bukan pengurus', public._ditagih('eb-1') > now() - interval '1 minute');
reset role;
select public._tagih('eb-1', public._waktu('-9 08:00'));
set role authenticated;
update public.dues set billed_at = now(), amount = 40000 where event_id = 'eb-1';
select public._okb('mengubah nominal tidak menggeser batasnya', public._ditagih('eb-1') < now() - interval '8 days');
insert into public.dues (event_id, member_id, amount) values ('eb-1', 'mb-budi', 40000)
  on conflict (event_id, member_id) do update set amount = excluded.amount;
select public._okb('disimpan ulang oleh app: tetap', public._ditagih('eb-1') < now() - interval '8 days');
update public.dues set amount = 0 where event_id = 'eb-1';
update public.dues set amount = 30000 where event_id = 'eb-1';
select public._okb('dari gratis menjadi ditagih: dihitung sejak sekarang', public._ditagih('eb-1') > now() - interval '1 minute');
reset role;

-- ---------------- Notifikasi dan ikon ----------------
create function public._isi() returns text language plpgsql as $$
begin
  delete from public.push_queue;
  update public.dues set reminded_at = null where event_id = 'eb-1';
  update public.dues set reminded_at = now() where event_id = 'eb-1';
  return (select title || ' | ' || body from public.push_queue);
end $$;
create function public._tanggal(d date) returns text language sql as $$
  select format('%s, %s %s %s',
    (array['Minggu', 'Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu'])[extract(dow from d)::int + 1],
    extract(day from d),
    (array['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober',
      'November', 'Desember'])[extract(month from d)::int],
    extract(year from d))
$$;
create function public._sejak() returns timestamptz language sql as $$
  select public.due_unpaid_since('99999999-0000-0000-0000-00000000000b')
$$;

select public._okb('baru ditagih hari ini: tidak langsung telat',
  public._isi() = format('Oh iya, iurannya belum! 👀 | Dari PB Batas: Rp30.000 untuk Latihan rutin %s. Batas bayarnya %s.',
    public._tanggal(public._hari(-10)), public._tanggal(public._hari(3))));
select public._okb('belum telat: ikonnya biasa',
  public._sejak() is null and (select unpaid_since is null from public.push_queue));
select public._tagih('eb-1', null);
select public._okb('tagihan lama dihitung dari sesinya: 10 hari lalu, telat 7 hari',
  public._isi() = format('TELAT 7 HARI, Budi 😮 | Dari PB Batas: Rp30.000 untuk Latihan rutin %s belum dibayar. Yuk, bereskan hari ini.',
    public._tanggal(public._hari(-10))));
select public._okb('ikonnya dari tanggal batas bayar',
  public._sejak() = public._waktu('-7 00:00') and (select unpaid_since = public._sejak() from public.push_queue));
update public.pbs set dues_system = dues_system || '{"payDays": 7}' where id = 'pb-batas';
select public._okb('pengurus memberi 7 hari: telatnya ikut berkurang', public._sejak() = public._waktu('-3 00:00'));
update public.pbs set dues_system = dues_system || '{"payDays": 3}' where id = 'pb-batas';

-- Lunas: ikon hanya berubah kalau yang lunas memang yang telat paling lama.
insert into public.push_devices (user_id, fid, platform, mascot)
  values ('99999999-0000-0000-0000-00000000000b', 'fid-batas-hp-000000', 'android', true);
insert into public.dues (event_id, member_id, amount) values ('eb-2', 'mb-budi', 30000);
create function public._diam() returns integer
language sql as $$ select count(*)::integer from public.push_queue where kind = 'iuran_ubah' $$;
update public.dues set paid = true where event_id = 'eb-2';
select public._okb('yang belum telat lunas: tidak ada pesan', public._diam() = 0);
select public._isi() \g /dev/null
update public.dues set paid = false where event_id = 'eb-2';
select public._tagih('eb-2', null);
update public.dues set paid = true where event_id = 'eb-1';
select public._okb('yang telat paling lama lunas: ikonnya pindah ke berikutnya',
  public._diam() = 1
  and (select unpaid_since from public.push_queue where kind = 'iuran_ubah') = public._waktu('-2 00:00'));

-- Dibersihkan supaya tes lain bisa dijalankan di database yang sama.
delete from auth.users where id::text like '99999999-%';
truncate net._panggilan;

select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil_batas order by no;
select count(*) filter (where ok) as lolos, count(*) filter (where not ok) as gagal from public._hasil_batas;
