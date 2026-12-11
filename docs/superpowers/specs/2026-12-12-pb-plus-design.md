# PB Plus: desain

Tanggal: 12 Desember 2026. Sumber konsep: bagian 3 di [STATISTIK_TOKO_DAN_PB_PLUS.md](../../STATISTIK_TOKO_DAN_PB_PLUS.md).

## Keputusan tim (12 Desember 2026)

- PB Plus dibangun **utuh dan langsung hidup**, termasuk pembayaran Midtrans (masih Sandbox) dan penahanan member baru.
- **Harga dan batas bersifat sementara**, mengikuti rencana awal: Rp49.000 per bulan, Rp490.000 per tahun, batas 35 member aktif, masa tenggang 30 hari, pengurus 1 (Gratis) dan 5 (Plus). Semuanya disimpan di server (tabel `pb_plus_config`), bukan di kode, supaya bisa diubah setelah wawancara tanpa merilis app.
- Program 20 PB Pertama **belum dibuat**. Pengurus ganda yang sudah ada tetap dipertahankan.

## Tujuan dan bukan tujuan

Tujuan: PB serius bisa naik ke Plus sendiri lewat app, tanpa lewat admin; PB santai tetap gratis dan tidak pernah dikunci dari Cari PB, jadwal, atau kuota.

Bukan tujuan: Program PB Pendiri, harga final, pembayaran produksi, IAP iOS untuk rilis App Store (cukup `purchaseChannelProvider` yang sudah ada).

## Pendekatan

Tiga pilihan dipertimbangkan:

1. **Semua di server, app membaca status** (dipilih). Server memegang `plan_until`, jumlah member aktif, masa tenggang, dan penolakan member baru. App menampilkan dan menghitung ulang di sisi pengguna hanya untuk tampilan.
2. Semua di app: ditolak, karena pengurus bisa menembusnya.
3. Paket lewat penawaran admin seperti toko: ditolak, karena PB membayar sendiri dan nominalnya tetap.

## Server

Migrasi `20261212090000_pb_plus.sql`:

- `pb_plus_config(key, value)`: `price_month`, `price_year`, `member_limit`, `grace_days`, `managers_free`, `managers_plus`. Bisa dibaca semua orang, hanya admin yang mengubah.
- `pbs.plan_until` dan `pbs.limit_since`. Pengurus tidak bisa mengubah keduanya (`pb_guard_update`).
- `pb_active_members(pb)`: member tidak diarsipkan yang hadir minimal sekali di sesi 30 hari terakhir.
- `pb_plus_status(pb)`: untuk pengurus. Mengembalikan paket, tanggal berakhir, member aktif, batas, `grace_until`, dan `blocked`. Fungsi ini juga memulai atau mereset masa tenggang.
- Trigger `members` (sebelum insert): kalau PB bukan Plus, member aktif sudah mencapai batas, dan masa tenggang lewat, member baru ditolak dengan pesan yang menjelaskan cara memperbaikinya. Kehadiran member yang sudah ada tidak pernah diblokir.
- Trigger `pb_managers` (sebelum insert): Gratis sampai `managers_free` pengurus, Plus sampai `managers_plus`. Yang sudah ada tidak dihapus.
- `payments.kind` bertambah `pb_plus_bulan` dan `pb_plus_tahun`; `mark_payment_paid` memperpanjang `plan_until` (1 bulan atau 1 tahun dari yang lebih akhir antara sekarang dan `plan_until`).
- Edge Function `buat-pembayaran` membaca harga dari `pb_plus_config`, memastikan pembayar adalah pemilik atau pengurus aktif PB itu. `cek-pembayaran` menerima kedua jenis baru.

## App

- `Pb.plusUntil` dan `Pb.isPlus(now)`; label "PB Plus" di kartu Cari PB dan halaman detail.
- `lib/features/pb_plus/`: model dan repository status, provider, halaman **Paket PB** (`/kelola/paket`), pratinjau fitur Plus, tiga pengingat.
- Penghitung member aktif dihitung di app dari data sesi (sama aturannya dengan server) supaya jalan juga di mode lokal.
- Penahanan member baru di tiga pintu: tambah member, terima permintaan gabung, impor. Pesan galat dari server dipetakan ke teks yang sama.
- Pengurus: undangan ke pengurus kedua ditahan di Gratis dan membuka pratinjau Plus.
- Fitur Plus: **laporan kas bulanan**, **rekap kehadiran per member**, **ekspor CSV** (salin ke papan klip), dan **pengingat iuran otomatis** yang berupa notifikasi HP ke pengurus berisi jumlah member yang belum bayar. Pengingatnya ke pengurus, bukan ke member, karena app tidak punya jalur WhatsApp otomatis ke member.
- Pembayaran memakai `PaymentGateway` yang ada. Mode lokal memakai gerbang demo yang langsung memperpanjang paket.

## Yang diserahkan ke pembuat

Kata-kata di layar, urutan tombol, dan bentuk kartu mengikuti `DESIGN.md` dan Halaman Paket toko yang sudah ada.

## Risiko

- Masa tenggang dimulai saat `pb_plus_status` dipanggil atau saat ada percobaan menambah member di batas. Kalau pengurus tidak pernah membuka app dan tidak ada yang menambah member, jamnya belum jalan. Ini sengaja: tidak ada yang ditahan tanpa pengurus sempat diberi tahu.
- Edge Function perlu di-deploy ulang oleh pengguna (`buat-pembayaran`, `cek-pembayaran`).
