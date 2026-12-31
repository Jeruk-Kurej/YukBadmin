-- Uji panjang teks kategori lomba setelah ada usia dan level per kategori.
-- Jalankan setelah tiruan dan semua migrasi.
\set QUIET on
\pset tuples_only on
\pset format unaligned

create table public._hasil (no serial, label text, ok boolean);
create function public._ok(label text, ok boolean) returns void
language sql as $$ insert into public._hasil (label, ok) values (label, coalesce(ok, false)) $$;
create function public._galat(q text) returns text language plpgsql as $$
begin
  execute q;
  return null;
exception when others then
  return sqlerrm;
end $$;

create function public._lomba(p_id text, p_panjang integer) returns text
language sql as $$
  select format(
    'insert into public.competitions (id, title, organizer, city, venue, start_date, end_date, registration_deadline, categories, contact_whatsapp) '
    'values (%L, %L, %L, %L, %L, current_date + 9, current_date + 9, current_date + 5, repeat(%L, %s), %L)',
    p_id, 'Lomba', 'Panitia', 'Surabaya', 'GOR', 'a', p_panjang, '6281234567890');
$$;

select public._ok('kategori sepanjang 1000 huruf diterima', public._galat(public._lomba('k-1000', 1000)) is null);
select public._ok('lebih dari 1000 huruf ditolak', public._galat(public._lomba('k-1001', 1001)) is not null);
select public._ok('kategori tetap wajib', public._galat(public._lomba('k-0', 0)) is not null);
select public._ok('hanya ada satu aturan panjang kategori', (
  select count(*) = 1 from pg_constraint
  where conrelid = 'public.competitions'::regclass and contype = 'c'
    and pg_get_constraintdef(oid) like '%char_length(categories)%'
));

select format('%s %s', case when ok then 'LOLOS' else 'GAGAL' end, label) from public._hasil order by no;
select format('%s lolos, %s gagal', count(*) filter (where ok), count(*) filter (where not ok)) from public._hasil;
