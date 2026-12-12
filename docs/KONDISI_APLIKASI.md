# Kondisi aplikasi YukBadmin (11 Desember 2026)

Laporan keadaan aplikasi per branch `main` di GitHub (`Jeruk-Kurej/YukBadmin`, commit `9fca5d4`, 11 Desember 2026). Semua angka dan status di bawah dicek langsung dari salinan `main`, bukan dari catatan lama.

Untuk penjelasan setiap layar dan alurnya, baca [PANDUAN_APLIKASI.md](PANDUAN_APLIKASI.md). Untuk rencana Statistik Pengunjung toko dan PB Plus, baca [STATISTIK_TOKO_DAN_PB_PLUS.md](STATISTIK_TOKO_DAN_PB_PLUS.md).

---

## 1. Ringkasan cepat

| Aspek | Keadaan |
|---|---|
| Kesehatan kode | `flutter analyze`: **No issues found!**. `flutter test`: **491 tes, semua lolos** (di branch `statistik-toko`) |
| Fitur pemain, pengurus, toko, admin | Lengkap dan tersambung ke Supabase |
| Pembayaran | Midtrans Sandbox: promosi lomba dan paket toko |
| Tampilan | Tema "Lapangan" baru diterapkan di semua mode (11 Desember, oleh Jason). Belum dicek di simulator oleh tim |
| Model bisnis | Paket toko dan Statistik Pengunjung toko sudah dibuat di branch `statistik-toko` (migrasi belum dijalankan di Supabase). PB Plus dibuat 12 Desember 2026 (harga dan batas sementara, pembayaran Midtrans Sandbox, langsung hidup). Migrasi `20261212090000_pb_plus.sql` dan deploy ulang `buat-pembayaran` dan `cek-pembayaran` perlu dijalankan di Supabase |
| Branch tim | Semua branch anggota sudah masuk ke `main`; tidak ada pekerjaan yang tertinggal di branch lain |
| Perlu tindakan manual | Deploy Edge Function `buat-pembayaran` (harga Rp49.000), uji di HP, beberapa tugas di Supabase dan Figma |

---

## 2. Ukuran proyek

| Hal | Jumlah |
|---|---|
| Kode Dart di `lib/` | ± 44.300 baris |
| Berkas layar (`lib/features/*/pages/*.dart`) | 51 |
| Berkas tes (`test/`) | 50 |
| Migrasi Supabase | 28 (terakhir `20261211090000_statistik_pengunjung.sql`, belum dijalankan di server) |
| Edge Function | 4: `baca-catatan`, `buat-pembayaran`, `cek-pembayaran`, `notifikasi-midtrans` |
| Mode aplikasi | 4: Pemain, Kelola PB, Toko, Admin |
| Flutter | 3.47.5 (stable) |

---

## 3. Riwayat terakhir di `main`

| Tanggal | Commit | Oleh | Isi |
|---|---|---|---|
| 11 Des | `9fca5d4` | Jason | Simpan `Package.resolved` Swift Package Manager iOS |
| 11 Des | `ac8d5df` | Jason | Perbarui `DESIGN.md` dan panduan aplikasi untuk tema Lapangan |
| 11 Des | `97349d1` | Jason | Tema Lapangan di mode Toko dan Admin; daftar produk, konten, lomba, dan toko jadi berhalaman; formulir Daftarkan toko dibagi per bagian |
| 11 Des | `85008ca` | Jason | Tema Lapangan di mode Pengurus: dasbor, Member, Jadwal, Iuran, keadaan kosong, formulir Profil PB per bagian |
| 11 Des | `bd197d7` | Jason | Tema Lapangan di tampilan pemain dan Akun; Cari PB berhalaman; baris Bantuan di Akun dihapus |
| 11 Des | `d7a02cf` | Jason | Komponen tema Lapangan, `YbPager`, `YbPagedGroup`, gaya formulir |
| 11 Des | `771e38c` | Hanzelius | Paket toko (harga baru, masa coba, Minta ganti paket) dan aturan pembayaran iOS |
| 7 Des | `85b54f5` | Hanzelius | Notifikasi HP dan poles alur aplikasi |
| 6 Des | beberapa | tim | Kuota sesi dan daftar tunggu, Tips Legenda, Tahukah Kamu?, potong foto |

### Status branch anggota

| Branch | Dibanding `main` | Commit terakhir |
|---|---|---|
| `jason` | sama dengan `main` | 11 Des |
| `hanzel`, `bryan`, `mario` | tertinggal 6 commit (tema Lapangan), tidak ada commit sendiri | 11 Des, paket toko |
| `Filemon` | tertinggal 47 commit, tidak ada commit sendiri | 4 Des, skema backend |

Artinya, tidak ada pekerjaan yang hanya ada di branch anggota. Sebelum mulai kerja baru, setiap anggota perlu memperbarui branch-nya dari `main`.

---

## 4. Fitur per mode

Status: ✅ jalan dan tersambung ke server, 🟡 jalan dengan batasan, ❌ belum ada.

### 4.1 Awal pemakaian

| Fitur | Status | Catatan |
|---|---|---|
| Splash animasi smash | ✅ | Karakter 12 bingkai gerakan smash, kok memecahkan kaca layar di kanan bawah dan kepingan rontok membuka app. Hormati "kurangi gerak"; dilewati bila gambar gagal dibaca |
| Pengenalan 3 slide + layar sambutan | ✅ | Sekali per HP |
| Masuk dan daftar dengan email | ✅ | Supabase Auth |
| Lanjut dengan Google | 🟡 | OAuth masih mode "Testing": hanya akun yang didaftarkan sebagai test user |
| Lupa kata sandi | 🟡 | Belum jalan penuh |
| Verifikasi email | 🟡 | Tidak menahan pengguna; hanya pengingat di Akun |
| Preferensi main (level F–S, area, hari) | ✅ | |
| Tur pemain dan tur pengurus | ✅ | |

### 4.2 Pemain

| Fitur | Status | Catatan |
|---|---|---|
| Beranda | ✅ | Hero dengan papan skor (sesi 7 hari, belum dijawab, belum lunas), Jadwalmu, Iuranku (hanya kalau ada tagihan), Info lomba, Tips Legenda, Tahukah Kamu? |
| Cari PB, filter | ✅ | Kini berhalaman, 5 PB per halaman |
| Peta PB | 🟡 | PB tanpa titik lokasi tidak tampil; ubin OpenStreetMap punya batas pemakaian |
| Detail PB, simpan, tanya lewat WhatsApp | ✅ | Daftar member opt-in |
| Gabung PB lewat app dan status gabung | ✅ | Realtime |
| PB-ku: jadwal, ikut/batal, daftar tunggu, Iuranku, bukti transfer, pengembalian | ✅ | |
| Perlengkapan, detail produk, detail toko | ✅ | Hanya toko aktif, sebanyak batas paket |
| Saran perlengkapan (berbasis aturan) | ✅ | |
| Tips Legenda, Tahukah Kamu? | ✅ | Isi bergantung pada artikel yang ditulis admin di server |
| Info lomba, promosikan lomba (Rp25.000), Lombaku | ✅ | Ditinjau dulu, lalu bayar |
| Akun, Notifikasi, Riwayat transaksi | ✅ | Baris Bantuan dihapus; bantuan lewat tombol tanya di kepala Akun |
| Notifikasi HP | 🟡 | Hanya saat app berjalan atau dibuka; belum ada push dari server |

### 4.3 Pengurus PB

| Fitur | Status | Catatan |
|---|---|---|
| Daftarkan PB (3 langkah) | ✅ | |
| Dasbor, permintaan gabung | ✅ | |
| Member (tambah, ubah, hapus) | ✅ | Berhalaman, 10 per halaman |
| Impor catatan dari teks | ✅ | |
| Impor catatan dari foto (Gemini) | 🟡 | Hanya kalau Edge Function `baca-catatan` dan secret `GEMINI_API_KEY` terpasang; tanpa itu tampil "Foto (segera)" |
| Jadwal, buat sesi, kuota | ✅ | |
| Kehadiran, catat pemakaian, kirim tagihan | ✅ | |
| Iuran, cek bukti, pengingat WhatsApp, pembatalan | ✅ | Pengingat dikirim manual per orang |
| Sistem iuran, Profil PB, Pengurus PB, Lihat sebagai member | ✅ | Profil PB kini dibagi per bagian |
| Paket PB (PB Gratis dan PB Plus) | 🟡 | Halaman Paket PB (`/kelola/paket`), bayar bulanan Rp49.000 atau tahunan Rp490.000 lewat Midtrans Sandbox, label PB Plus di Cari PB, pengingat 30 dari 35 member aktif dan Plus hampir berakhir. Butuh migrasi dan deploy ulang dua Edge Function |
| Batas 35 member aktif | 🟡 | Masa tenggang 30 hari, lalu hanya penerimaan member baru yang ditahan (tambah member, terima permintaan gabung, impor). Dijaga di app dan di server |
| Pengurus per paket | 🟡 | Gratis 1 pengurus (pemilik), Plus sampai 5. PB yang sudah punya pengurus ganda tidak dihapus, hanya tidak bisa menambah |
| Fitur PB Plus | 🟡 | Laporan kas bulanan, rekap kehadiran per member, salin sebagai tabel (CSV ke papan klip), notifikasi HP iuran belum dibayar. Pengingatnya ke pengurus, bukan WhatsApp otomatis ke member |

### 4.4 Toko partner

| Fitur | Status | Catatan |
|---|---|---|
| Ajukan kerja sama | ✅ | Formulir dibagi per bagian |
| Produk (1–5 foto, kategori, stok) | ✅ | Berhalaman |
| Profil toko, jam buka, lokasi peta | ✅ | |
| Paket toko: Basic Rp29.000, Plus Rp49.000, Pro Rp99.000 | ✅ | Harga diatur server |
| Masa coba Plus 30 hari, pengingat masa coba | ✅ | |
| Minta ganti paket | ✅ | Notifikasi ke admin |
| Statistik Pengunjung (tayangan, tekan, kontak WhatsApp, tren, sumber, peminat) | 🟡 | Sudah ada di app; butuh migrasi `20261211090000_statistik_pengunjung.sql` di Supabase. Semua toko uji melihat semuanya, belum dibedakan per paket. Kontak dari tombol di halaman toko belum dicatat (kejadian wajib punya produk) |

### 4.5 Admin

| Fitur | Status | Catatan |
|---|---|---|
| Konten: tulis, ubah, turunkan, hapus artikel | ✅ | Berhalaman |
| Lomba: tinjau, setujui, tolak, tambah lomba gratis | ✅ | Berhalaman |
| Toko: tinjau pengajuan, kirim penawaran, masa coba, tolak | ✅ | Berhalaman |
| Ringkasan pemasukan, Riwayat pembayaran | ✅ | |

---

## 5. Tampilan: tema "Lapangan"

Diterapkan Jason pada 11 Desember 2026 di semua mode. Aturannya ditulis di [DESIGN.md](DESIGN.md) bagian "Arah Lapangan".

- **Asal-usul:** tim sempat mencoba gaya "stiker" (tepi gelap, bayangan padat). Hasilnya terasa terlalu komik, jadi bayangan padat dikurangi.
- **Bayangan padat hanya untuk sorotan utama:**
  - tiket sesi;
  - kartu ajakan limau ("Punya toko perlengkapan?", "Punya catatan member lama?", kartu iuran di Beranda, promo Perlengkapan);
  - tombol utama di bar bawah.
- **Bertepi tegas tanpa bayangan:** grup daftar, keadaan kosong, kartu PB, kolom isian, chip, pilihan bersegmen, pager, Tips Legenda, dan Tahukah Kamu?.
- **Ciri badminton:**
  - **siku garis lapangan** limau di sudut kartu ringkasan utama (`YbCardLook.court`);
  - **motif net** samar (`YbNetPattern`);
  - dua garis miring **"smash"** di depan setiap judul seksi.
- **Label miring hanya untuk label kecil:** harga, "Ramah pemula", "Sisa N slot", cap "Slot penuh", label lomba.
- **Komponen baru:**
  - `YbPager` dan `YbPagedGroup` untuk daftar panjang;
  - `FormSection`, yaitu bagian formulir bernomor;
  - `LabeledField(optional: true)` untuk label "Opsional";
  - `YbCard(look:)` dengan pilihan `soft`, `sticker`, `edged`, `court`.
- **Perubahan teks:** "Kuota tinggal N" menjadi "Sisa N slot", "Kuota penuh" menjadi "Slot penuh".

**Yang belum:** tema ini belum dicek bersama di simulator iOS dan Android oleh tim (terang dan gelap, layar kecil), dan Figma "Final Design V5" belum disamakan.

---

## 6. Server (Supabase)

| Hal | Keadaan |
|---|---|
| Migrasi | 27 berkas. Hanzelius sudah menjalankan migrasi terakhir (`harga_paket_toko`) pada 11 Desember |
| Edge Function `buat-pembayaran` | **Perlu di-deploy ulang.** Kode di `main` sudah memakai harga Rp49.000 untuk `langganan_toko`, tapi deploy gagal karena Supabase CLI belum terpasang. Deploy bisa lewat dashboard, atau `npx supabase functions deploy buat-pembayaran` |
| `baca-catatan` | Butuh secret `GEMINI_API_KEY`. Gemini gratis memakai isi foto untuk melatih model, jadi aktifkan billing sebelum dipakai pengguna sungguhan |
| Midtrans | Sandbox. Secret `MIDTRANS_SERVER_KEY` di Supabase |
| Realtime | 10 tabel |
| Auth Google | OAuth consent masih "Testing" |
| Artikel | `supabase/isi_artikel.sql` perlu dijalankan kalau artikel contoh belum ada di server |

---

## 7. Masalah dan kekurangan yang diketahui

### 7.1 Kecil, dari fitur Paket toko (masih ada di `main`)

| Masalah | Letak |
|---|---|
| Semua penawaran Rp0 Basic/Plus/Pro dianggap masa coba | `isTrialOffer` di `shop_offer.dart` |
| Pesan admin setelah mengirim masa coba tetap "Toko bisa membayarnya dalam 7 hari." | `admin_shop_detail_page.dart:158` |
| Teks pengingat masa coba masih "Pilih paket…", padahal toko tidak memilih sendiri | `shop_plan_page.dart:243` |
| Tanggal permintaan ganti paket dari server tidak diubah ke waktu lokal | `supabase_gear_repository.dart:48` |
| Halaman Paket belum punya keadaan memuat | `shop_plan_page.dart` |
| Belum ada tes layar kecil untuk pengingat dan kartu permintaan | `test/` |

### 7.2 Batasan umum

- Notifikasi HP belum push dari server.
- Pemilih tanggal masih bawaan Material berbahasa Inggris.
- Ubin peta OpenStreetMap punya batas pemakaian.
- Untuk rilis App Store perlu dicek apakah "Sign in with Apple" wajib (aturan 4.8), dan sakelar `APP_STORE_RELEASE=true` perlu dinyalakan.
- Lupa kata sandi belum jalan penuh.

### 7.3 Dokumen yang usang

- `docs/PROGRESS.md` terakhir diperbarui 5 Desember. Beberapa isinya sudah tidak berlaku, misalnya harga promosi lomba, font Inter, dan nama "Edukasi".
- `docs/RINGKASAN_DAN_TODO.md` juga per 5 Desember.

Acuan terbaru sekarang ada di `PANDUAN_APLIKASI.md`, `DESIGN.md`, dan dokumen ini.

---

## 8. Yang belum dibuat (urutan yang disarankan)

1. **Uji menyeluruh di HP** (iOS dan Android, terang dan gelap) untuk tema Lapangan dan alur Paket toko, termasuk pembayaran Midtrans Sandbox dari HP.
2. **Deploy `buat-pembayaran`** dengan harga baru.
3. **Perbaiki temuan kecil Paket toko** (bagian 7.1).
4. **Statistik Pengunjung toko:** kodenya sudah ada (pencatatan, halaman statistik, sakelar persetujuan di Akun, laporan bulanan). Tinggal menjalankan migrasinya di Supabase dan mengujinya. Fitur jangkauan (artikel dan sorotan Beranda) dan unduhan laporan belum dibuat. Rinciannya di [STATISTIK_TOKO_DAN_PB_PLUS.md](STATISTIK_TOKO_DAN_PB_PLUS.md).
5. **Program 20 PB Pertama** (PB Pendiri) belum dibuat. Harga dan batas PB Plus sekarang sementara dan disimpan di tabel `pb_plus_config`; setelah wawancara, ubah angkanya di tabel itu, tidak perlu merilis app.
6. **Wawancara validasi harga:** 8–10 pengurus PB dan 5 toko.
7. **Samakan Figma "Final Design V5"** dengan tema Lapangan (Jason).
8. **Perbarui `PROGRESS.md`** atau tandai sebagai arsip.

---

## 9. Tugas manual tim

| Tugas | Siapa |
|---|---|
| Deploy Edge Function `buat-pembayaran` | Hanzelius |
| Tambahkan Mario sebagai admin setelah ia masuk sekali | Hanzelius |
| Isi artikel dan lomba lewat mode Admin supaya Beranda tidak kosong | Admin |
| Keputusan publish OAuth Google | Tim |
| Perbarui branch masing-masing dari `main` | Semua anggota |
| Perbarui Figma | Jason |
