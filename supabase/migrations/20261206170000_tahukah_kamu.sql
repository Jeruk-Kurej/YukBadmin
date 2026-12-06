-- Tahukah Kamu? (dulu Edukasi): artikel bisa punya gambar sampul dan daftar
-- jenis bergambar (maksimal 8), plus topik baru Aturan, Skor, dan Lapangan.
-- Gambar disimpan di bucket artikel-media yang sudah ada (hanya admin).

begin;

alter table public.articles
  add column if not exists cover_url text,
  add column if not exists items_title text,
  add column if not exists items jsonb not null default '[]'::jsonb;

alter table public.articles
  drop constraint if exists articles_items_check;
alter table public.articles
  add constraint articles_items_check check (
    jsonb_typeof(items) = 'array'
    and jsonb_array_length(items) <= 8
    and char_length(coalesce(items_title, '')) <= 80
  );

-- Batasan topik lama tidak bernama; cari lewat isinya lalu hapus.
do $$
declare
  c record;
begin
  for c in
    select conname from pg_constraint
    where conrelid = 'public.articles'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) like '%raket%'
  loop
    execute format('alter table public.articles drop constraint %I', c.conname);
  end loop;
end;
$$;

alter table public.articles
  add constraint articles_topic_check check (
    (kind = 'tips' and topic in ('teknik', 'fisik', 'strategi', 'mental'))
    or (kind = 'edukasi' and topic in (
      'raket', 'sepatu', 'senar', 'grip', 'kok', 'aturan', 'skor', 'lapangan'
    ))
  );

commit;
