-- Edge Function (buat-pembayaran, notifikasi-midtrans) memakai service_role.
-- Di server, service_role ternyata tidak punya hak apa pun atas tabel public
-- (proyek dibuat tanpa grant bawaan), sehingga pembayaran gagal dengan
-- "permission denied for table shop_offers". service_role hanya dipakai di
-- server dan memang melewati RLS, jadi ini hak bawaan Supabase yang
-- dikembalikan, tidak membuka apa pun ke app.

grant usage on schema public to service_role;
grant select, insert, update, delete on all tables in schema public to service_role;
grant usage, select on all sequences in schema public to service_role;

-- Tabel dan sequence baru ikut mendapat hak yang sama.
alter default privileges in schema public
  grant select, insert, update, delete on tables to service_role;
alter default privileges in schema public
  grant usage, select on sequences to service_role;
