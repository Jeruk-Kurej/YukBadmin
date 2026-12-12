# Desain: splash dengan pemain baru dan efek pembuka tanpa api

Tanggal: 12 Desember 2026. Status: menunggu persetujuan.

## Maksud dan alasan

Splash "smash" sekarang (`lib/app/smash_splash.dart`) dirasa kurang bagus oleh pemilik produk karena:

1. Gerak pemain kaku. Lengan dan raket berputar di satu titik tanpa memperhitungkan badan, sehingga raket terlihat menembus badan.
2. Kok terbang ke arah tengah-kanan dan api mulai dari sana. Seharusnya kok lebih ke bawah dan efek mulai dari pojok kanan bawah.
3. Gambar pemain kurang menarik. Pemilik produk memberi gambar karakter baru (anak laki-laki berikat kepala biru, jersey putih berlengan biru, celana biru tua, sepatu biru) dan meminta karakter itu dibuat **sama persis**, kecuali kok-nya.
4. Api berwarna merah, tidak ada di palet app (biru malam, limau, putih).

Tujuan akhirnya: pembuka app yang terasa hidup, ramah, dan jelas bertema badminton, serasi dengan palet dan arah desain (`docs/DESIGN.md`).

## Tujuan

- Karakter baru dengan bentuk, warna, garis tepi tebal, dan ekspresi semirip mungkin dengan gambar acuan.
- Gerak luwes dan wajar: antisipasi (menekuk), ayunan berurutan dari badan ke lengan ke raket, hentakan saat kena, dan pegas setelahnya. Raket tidak pernah menembus badan atau kepala.
- Kok terbang ke arah kanan bawah. Efek pembuka layar mulai dari pojok kanan bawah.
- Tidak ada warna api. Efek hanya memakai biru malam, limau, putih, dan biru muda dari `YbColors` / `YbBrand`.
- Semua tetap mengikuti perilaku sekarang: lama sekitar 2,4 detik, ketukan tidak tembus ke app, "kurangi gerak" hanya memudar, perpindahan dari layar bawaan HP (logo kok di tengah) tidak terlihat melompat.

## Bukan tujuan

- Tidak mengganti ikon app, layar bawaan HP, atau logo.
- Tidak membuat maskot baru untuk layar lain.
- Tidak memakai alat animasi luar (Rive, Lottie) dan tidak menambah paket baru.
- Tidak mengubah jalur pemasangan splash di `main.dart` (`splashEnabledProvider`, `SmashSplash(child: app)`).

## Hal yang harus dihindari

- Karakter yang tidak terlihat karena warna rambut, celana, dan garis tepinya (biru tua) melebur dengan latar biru malam `#13283F`.
- Gerak yang terasa seperti boneka kayu: semua sendi berputar bersamaan dengan kecepatan sama.
- Warna baru di luar `lib/app/theme.dart`. Warna karakter baru boleh ditambahkan sebagai konstanta di `YbBrand` (menggantikan `skin`, `skinShade`, `hair`, dan warna api yang tidak dipakai lagi), bukan ditulis langsung di layar.

## Kendala

- Flutter, tanpa paket baru. Karakter digambar dengan `CustomPainter` (bagian demi bagian, dari bentuk jalur/`Path`), seperti splash sekarang.
- Layar kecil (320×640) dan skala teks 1,3 tidak boleh meluber. Ukuran karakter mengikuti lebar layar.
- Dua palet (terang dan gelap) tetap bekerja. Splash selalu di atas biru malam.
- Aturan proyek: komentar dan teks Bahasa Indonesia, tes untuk logika baru, `flutter analyze` bersih dan `flutter test` lolos.
- Tidak ada commit sebelum diminta.

## Pendekatan yang dipertimbangkan

| | Pendekatan | Untung | Rugi |
|---|---|---|---|
| **A (dipilih)** | Gambar ulang karakter jadi vektor berlapis di `CustomPainter`, tiap bagian punya engsel | Gerak luwes penuh, tajam di semua layar, tanpa paket baru, sesuai pola kode yang ada | Kemiripan sangat dekat tapi bisa berbeda tipis dari gambar acuan |
| B | Potong gambar asli jadi lapisan lalu diputar | Persis sama saat diam | Ada celah di sambungan saat sendi diputar, buram di layar besar, raket mudah terlihat tembus |
| C | Rive atau Lottie | Paling halus | Perlu editor dan pekerjaan luar proyek, paket baru |

Pemilik produk memilih A.

## Rancangan

### Karakter (bagian yang bergerak)

Gambar acuan tersimpan di `docs/superpowers/specs/assets/pemain-acuan.webp`. Dari gambar itu: kepala besar (rambut biru tua dengan jambul, ikat kepala biru-putih dengan ekor berkibar, mata besar dengan pupil, alis, mulut terbuka tersenyum, telinga), badan (kaus putih, lengan baju biru, logo kecil biru di dada), celana biru tua dengan garis putih di sisi, kaus kaki putih, sepatu biru-putih, tangan berbentuk kepalan bergaris tebal, raket biru dengan senar putih keabuan. Bayangan oval di lantai.

Bagian yang digerakkan terpisah: badan (dengan membungkuk), kepala (sedikit menunduk atau mendongak), ekor ikat kepala (mengikuti dengan terlambat), lengan raket (bahu, siku, tangan), lengan lain, dua kaki (paha, betis, sepatu), raket (engsel di tangan, ikut terlambat sedikit), bayangan (mengecil saat melompat).

Garis tepi biru tua tebal di semua bagian, bentuk membulat, mengikuti gambar acuan.

### Latar

Latar splash tetap biru malam (supaya sama dengan layar bawaan HP). Di belakang karakter ada **bidang terang** (lingkaran atau lapangan putih kebiruan dengan garis lapangan tipis) yang memberi kontras pada rambut dan celana biru tua. Bidang itu sudah ada saat karakter masuk.

### Animasi (sekitar 2,4 detik, urutan kasar)

1. **Masuk (0–0,6 dtk):** karakter melompat kecil masuk dari kiri bawah ke tengah, mendarat dengan menekuk, ikat kepala berkibar. Kok bergoyang pelan di atasnya (posisi kok sama dengan logo layar bawaan HP di awal).
2. **Ancang-ancang (0,6–1,0 dtk):** badan menekuk ke belakang, lengan raket naik, raket jatuh di belakang kepala (digambar di belakang kepala), mata menatap kok.
3. **Pukul (1,0–1,25 dtk):** badan melompat dan melengkung, urutan gerak dari pinggul ke bahu ke siku ke tangan ke raket, raket lurus di atas depan kepala. Saat kena: kilatan dan garis kecepatan putih-limau, layar bergetar sangat tipis, kok melesat.
4. **Lanjutan (1,25–1,6 dtk):** raket turun di depan badan, badan mendarat dengan pegas, ikat kepala dan ekornya menyusul.
5. **Buka layar (mulai sekitar 1,3 dtk):** kok terbang ke kanan bawah dan menghantam pojok kanan bawah, efek pembuka layar menyebar dari sana sampai app terbuka. Karakter memudar saat disapu.

Kurva gerak memakai ease yang berbeda per sendi dan sedikit keterlambatan (lag) antar sendi. Tidak ada gerak linear.

### Efek pembuka layar

Pilihan saya (**belum dikonfirmasi**): **sapuan diagonal**: garis cahaya putih berpendar limau dari pojok kanan bawah ke kiri atas, dengan garis kecepatan dan percikan limau. Cadangan: gelombang kejut melingkar dari pojok kanan bawah (lebih ringan digambar). Jaring net digugurkan karena paling ramai dan paling berat. Seluruh warna api merah, oranye, kuning, dan arang dihapus.

### Perilaku lain

- "Kurangi gerak": tetap hanya memudar (logo diam seperti sekarang).
- Ketukan ke app tetap diserap selama animasi (`AbsorbPointer`).
- Ikon status bar putih selama animasi.
- Teks semantik "YukBadmin" tetap.

## Tes

- Perbarui `test/splash_test.dart`: tes sekarang untuk garis bakar (`burnFrontX`) diganti tes untuk fungsi geometri efek baru (misalnya posisi garis sapuan pada waktu tertentu).
- Tes logika gerak: raket tidak menembus badan atau kepala (jarak kepala raket ke pusat kepala dan badan lebih besar dari batas pada tiap bingkai sampel).
- Tetap ada tes: berjalan 2,4 detik lalu membuka app, kurangi gerak, layar kecil dan teks besar tanpa luberan.

## Dokumen

Perbarui baris splash di `docs/KONDISI_APLIKASI.md` dan bagian splash di `docs/DESIGN.md` bila menyebut api.

## Diserahkan ke pembangun

- Ukuran, proporsi, dan bentuk persis tiap bagian karakter (mengikuti gambar acuan).
- Durasi dan kurva ease per sendi, selama total tetap sekitar 2,4 detik.
- Bentuk akhir bidang terang di belakang karakter (lingkaran atau lapangan), selama kontras cukup.
- Cara memeriksa "raket tidak menembus" di tes.

## Pilihan saya, belum disetujui pemilik produk

- Latar biru malam dengan bidang terang di belakang karakter.
- Efek sapuan diagonal (gelombang kejut sebagai cadangan).
- Karakter tidak berganti pose lewat gambar terpisah, tetapi digerakkan lewat sendi.
