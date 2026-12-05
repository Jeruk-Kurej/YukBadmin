-- Kode undangan toko partner tidak dipakai lagi (5 Desember 2026). Toko
-- sekarang mengajukan kerja sama lewat apply_partner dan aktif setelah
-- membayar penawaran admin (20261205090000_tinjau_dulu_bayar.sql).
--
-- redeem_partner_invite membuat toko langsung aktif tanpa tinjauan, jadi
-- dihapus bersama tabel kodenya. Aman dijalankan ulang.

drop function if exists public.redeem_partner_invite(text, text, text, text, text, text, text, text);
drop table if exists public.partner_invites;
