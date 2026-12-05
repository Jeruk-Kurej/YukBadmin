# Ringkasan dan daftar kerja (5 Desember 2026)

Untuk diteruskan ke anggota tim atau sesi Claude Code berikutnya. Detail lengkap ada di [PROGRESS.md](PROGRESS.md) dan arah desain di [DESIGN.md](DESIGN.md).

## Sudah sampai mana

- **Bilah kaca gaya iOS di semua layar sudah lengkap di branch `hanzel`.** Isinya tab bar mengambang dengan ikon gaya SF Symbols, bilah judul ringkas kaca dengan tombol kembali, dan bar tombol bawah kaca. Keenam bagian zip sudah masuk: Bryan, Anjello, dan Hanzelius lewat branch `hanzel`, sedangkan Filemon, Jason, dan Mario lewat `main` yang sudah di-merge ke `hanzel`. Zip tahap 1 (`YukBadmin-commit-5des`) tidak dipakai lagi.
- **Preferensi main (commit `ac24ae5`, belum di-push):** level dipilih per huruf F sampai S dalam tiga kelompok (Baru mulai F–E, Menengah D–C, Mahir B–S), dan ada keterangan arti huruf yang dipilih. Pilihan "Belum tahu" dihapus. Pemain yang belum tahu levelnya atau melewati preferensi dianggap F.
- **Uji coba desain "Lapangan" dibatalkan.** Uji cobanya berupa latar bergaris lapangan, kartu pastel, dan font Bricolage Grotesque + Barlow Condensed di Beranda. Kodenya sudah dikembalikan, tapi idenya masih bisa dipakai sebagai bahan.
- **Desain lebih konsisten (bagian 1) sudah diterapkan, belum di-commit:** ada penanda judul seksi, ikon baris berwarna, kepala biru malam di tujuh layar tujuan, dan `YbFormHeader` di sembilan formulir. Rinciannya di PROGRESS.md.
- **Kondisi kode:** `flutter analyze` bersih dan 304 tes lolos.
- **Isi server:** artikel 0 dan lomba 0. Bagian Tips, Edukasi, dan Info lomba di Beranda baru muncul setelah admin mengisinya dari mode Admin, tab Konten atau Lomba.

## Daftar kerja

### 1. Desain lebih konsisten (prioritas)

Masukan tim: sebagian layar masih polos. Aksen biru malam dan limau yang ada di Beranda tidak terbawa ke layar lain.

- [x] Inventaris layar yang masih polos, yaitu yang hanya latar krem dan kartu putih tanpa hero atau aksen. Contoh yang perlu dicek: Preferensi, form-form (Daftarkan PB, Tambah member, Buat sesi), layar admin, toko, artikel, dan lomba. Hasilnya ada di tabel DESIGN.md §5a.
- [x] Tetapkan aturan aksen yang berlaku di semua layar (DESIGN.md §5a, masih menunggu persetujuan tim), misalnya:
  - kepala biru malam (`YbNightHeader` atau `YbSheetHeader`) di setiap layar tujuan;
  - satu sorotan limau per layar;
  - ikon dalam lingkaran berwarna;
  - judul seksi dengan penanda warna.
- [x] Terapkan lewat komponen bersama (`yb_widgets.dart`, `yb_brand.dart`, `manage_widgets.dart`), bukan per layar, supaya konsisten. Sudah diterapkan, belum di-commit dan belum dicek di emulator.
- [x] Perbarui DESIGN.md.
- [ ] Perbarui Figma "Final Design V5" (Jason) setelah aturannya disepakati.
- [ ] Cek di emulator, terang dan gelap.

### 2. Font yang mencerminkan YukBadmin

Masukan tim: Inter terasa seperti template, belum punya karakter app badminton.

- [x] Pasangan font dipilih Hanzelius (5 Des 2026): judul Bricolage Grotesque, isi Plus Jakarta Sans, angka papan skor Barlow Condensed.
- [x] Dibundel di `assets/fonts` (lisensi `OFL-*.txt`), tidak perlu internet. Inter dihapus.
- [x] Diganti di satu tempat, yaitu `YbFonts` dan `YbText` di `lib/app/theme.dart`.
- [ ] Perbarui font di Figma (Jason).

### Isi artikel

- [x] 7 Tips (pesan atlet: Susy Susanti, Hendra Setiawan, Greysia Polii, Viktor Axelsen) dan 8 Edukasi (fakta raket, senar, grip, kok, sepatu), semua dengan sumber yang sudah dicek. Ada di `seedArticles` (mode lokal).
- [ ] Jalankan `supabase/isi_artikel.sql` di Supabase SQL Editor supaya artikelnya muncul di server.

### 3. Lain-lain yang masih tertunda

- [ ] Push commit `ac24ae5` (preferensi level).
- [ ] Tambahkan `pius.marioruby@gmail.com` sebagai admin setelah Mario masuk sekali ke app.
- [ ] Isi artikel tips dan edukasi serta lomba lewat mode Admin supaya Beranda tidak kosong.
- [ ] Terapkan migrasi Supabase yang belum dipasang (lihat PROGRESS.md).
- [ ] Keputusan publish OAuth Google.

## Catatan kerja

- Folder repo ada di OneDrive. Kalau `flutter run` gagal dengan "Unable to delete directory … mergeDebugAssets", hapus folder `build\app\intermediates\assets\debug\mergeDebugAssets` lalu jalankan lagi.
- Jalankan app: `flutter run -d emulator-5554 --dart-define-from-file=env/dev.json`. Log `Realtime: subscribed` berarti sudah tersambung ke Supabase. Log ini baru muncul setelah ada akun yang masuk.
- Kalau log menunjukkan `Realtime: channelError ... Failed host lookup`, berarti DNS emulator macet. Matikan emulator, lalu nyalakan dengan cold boot dan DNS tetap: `emulator -avd Medium_Phone_API_36.1 -no-snapshot-load -dns-server 8.8.8.8,1.1.1.1`.
- Sebelum menyatakan selesai: `flutter analyze` bersih dan `flutter test` lolos semua.
