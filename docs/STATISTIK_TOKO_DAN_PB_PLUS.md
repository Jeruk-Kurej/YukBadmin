# Statistik Pengunjung toko dan PB Plus

Dokumen ini menjelaskan dua rencana model bisnis YukBadmin:
- **Statistik Pengunjung untuk toko partner**: toko bisa melihat produk mana yang sering dilihat dan berapa orang yang menghubunginya.
- **PB Plus**: konsep PB berbayar, termasuk harga dan alasannya.

Keadaan per 11 Desember 2026, dicocokkan dengan branch `main` di GitHub (`Jeruk-Kurej/YukBadmin`, commit `9fca5d4`). Sumber rencananya adalah dokumen "Model Bisnis YukBadmin: Freemium PB dan Paket Toko" (Claude Docs, 7 Desember 2026). Semua harga di dokumen ini masih **usulan** dan perlu diuji lewat wawancara PB dan toko sebelum dikunci.

**Ringkasan status:**

| Bagian | Di `main` sekarang |
|---|---|
| Paket toko Basic, Plus, Pro (harga, batas produk, masa coba 30 hari, Minta ganti paket) | **Sudah ada** |
| Statistik Pengunjung toko (tayangan, tekan produk, kontak WhatsApp, tren, peminat) | **Sudah dibuat di branch `statistik-toko`** (11 Desember 2026): tabel dan fungsi server, pencatatan di app, halaman Statistik, sakelar di Akun, laporan bulanan. Migrasi belum dijalankan di Supabase. Semua toko uji melihat semua bagian; pembagian per paket belum ada |
| Fitur tambahan Plus/Pro (tampil di artikel, sorotan Beranda) | **Belum ada** |
| PB Plus, batas 35 member aktif | **Sudah dibuat** (12 Desember 2026, desain di `docs/superpowers/specs/2026-12-12-pb-plus-design.md`). Harga dan batas sementara, disimpan di server; pembayaran Midtrans Sandbox langsung hidup |
| Program 20 PB Pertama | **Belum ada** |

---

## 1. Masalah yang mau diselesaikan

Dosen mempertanyakan hal ini saat mentoring: **biaya server naik mengikuti jumlah PB dan pemain, tetapi pendapatan hanya naik mengikuti jumlah toko.**

- **Yang menambah biaya:**
  - foto PB dan produk (penyimpanan dan egress);
  - jadwal dan kehadiran (baris database);
  - notifikasi dan login pemain.

  Supabase Pro mulai $25 per bulan (sekitar Rp400.000), lalu dihitung per pemakaian di atas kuotanya.
- **Yang membawa uang sekarang:** hanya paket toko dan promosi lomba (Rp25.000 per lomba).
- **Akibatnya:** PB paling aktif (member terbanyak, sesi paling sering) adalah pemakai sumber daya terbesar, tapi menyumbang nol rupiah.

Ada dua jawaban:
1. **Toko perlu bukti bahwa langganannya menghasilkan.** Tanpa angka, toko tidak punya alasan memperpanjang. Jawabannya Statistik Pengunjung.
2. **PB yang tumbuh besar ikut menanggung biaya**, tanpa menutup pintu untuk PB kecil. Jawabannya PB Plus dengan model freemium.

**Prinsip yang dipegang:** pemain gratis selamanya. Pemain adalah audiens yang "dibeli" toko dan PB. Kalau pemain dikenai biaya, sisi lainnya ikut kehilangan nilai.

---

## 2. Paket toko dan Statistik Pengunjung

### 2.1 Kenapa toko butuh statistik

Kalau Basic hanya menjual tempat memajang produk, toko tidak punya alasan membayar, karena Instagram dan marketplace sudah memberikannya gratis. Yang hanya bisa diberikan YukBadmin adalah dua hal:
1. **pembeli yang memang sedang butuh barang badminton**, misalnya pemain yang membuka Saran raket;
2. **bukti bahwa mereka menghubungi toko.**

Karena itu, semua paket mendapat tombol Hubungi toko **dan** laporan jumlah kontak. Perbedaan antarpaket ada di jangkauan dan detail datanya.

### 2.2 Isi tiap paket (rencana lengkap)

| Yang didapat toko | Basic **Rp29.000**/bln | Plus **Rp49.000**/bln | Pro **Rp99.000**/bln |
|---|---|---|---|
| Jumlah produk tampil | 5 | 10 | 25 |
| Tombol Hubungi toko (WhatsApp) di setiap produk | Ya | Ya | Ya |
| Tampil di Perlengkapan dan hasil Saran sesuai kategori | Ya | Ya | Ya |
| Tampil di artikel Tahukah Kamu? yang terkait (raket, sepatu, senar, grip) | – | Ya | Ya |
| Sorotan di Beranda | – | – | Ya |
| **Total tayangan, tekan produk, dan jumlah orang yang menghubungi lewat WhatsApp (30 hari terakhir)** | Ya | Ya | Ya |
| Laporan ringkas bulanan lewat notifikasi | Ya | Ya | Ya |
| Tren mingguan dan sumber kunjungan (Beranda, Perlengkapan, Saran, artikel) | – | Ya | Ya |
| Daftar pengguna yang tertarik (nama pengguna, jumlah tekan) | – | – | Ya, hanya pengguna yang setuju |
| Laporan bulanan yang bisa diunduh | – | – | Ya |

**Masa coba:** toko baru mendapat Plus gratis 30 hari. Setelah itu toko memilih Basic, Plus, atau Pro.

### 2.3 Arti tiap angka

| Angka | Artinya | Seberapa dekat ke pembelian |
|---|---|---|
| Tayangan | Produk muncul di layar pemain (di Perlengkapan, Saran, artikel, atau Beranda) | Rendah: baru terlihat |
| Tekan produk | Pemain membuka halaman produk | Sedang: ingin tahu |
| Kontak WhatsApp | Pemain menekan "Hubungi toko" atau "Tanya stok via WhatsApp" | Tinggi: paling dekat ke membeli |
| Sumber kunjungan | Dari mana tekan produk datang: Beranda, Perlengkapan, Saran, atau artikel | Membantu toko tahu jalur mana yang bekerja |
| Tren mingguan | Angka per minggu, supaya kelihatan naik atau turun | |
| Daftar peminat | Nama pengguna yang menekan produk dan berapa kali | Paling detail; hanya pengguna yang setuju |

Contoh jawaban yang bisa didapat toko: "Raket A dilihat 120 kali, ditekan 34 kali, dan 6 orang menghubungi lewat WhatsApp bulan ini. Kebanyakan datang dari hasil Saran."

### 2.4 Alasan pembagiannya

- **Jumlah kontak WhatsApp tampil di semua paket.** Tekan produk hanya menunjukkan rasa ingin tahu, sedangkan kontak WhatsApp paling dekat ke pembelian. Angka ini bukti terkuat bahwa langganan sepadan, jadi tidak disembunyikan di paket mahal.
- **Yang dibedakan adalah detail:** tren, sumber kunjungan, dan nama peminat.
- **Basic tetap layak dibayar:** produk muncul di hasil Saran tepat saat pemain sedang memilih, dan toko menerima laporan bulanan jumlah kontak.
- **Masa coba hanya sampai Plus, bukan Pro.** Daftar nama peminat terlalu berharga untuk dibagikan gratis, dan turun dari Pro membuat toko merasa terlalu banyak kehilangan.
- **Pola masa coba disebut _reverse trial_.** Toko mencoba fitur berbayar dulu, lalu memutuskan paketnya. Toggl Track dan Asana memakai pola serupa. Konversinya dilaporkan sekitar 7–21%, dibanding 3–15% untuk freemium biasa. Angka ini dari vendor (Amplitude, LogRocket), bukan studi terkontrol.
- **Harga turun satu tingkat dari usulan awal** (dulu Basic Rp49.000, Plus Rp99.000, Pro Rp149.000) supaya Basic terasa ringan untuk toko lokal.

### 2.5 Privasi: nama pengguna dan UU PDP

Menampilkan nama pengguna yang menekan produk ke pihak toko termasuk pemrosesan data pribadi (UU No. 27 Tahun 2022).
- **Sakelar terpisah di Akun:** "Izinkan toko melihat produk yang kamu minati", **mati secara bawaan**. Persetujuan ini tidak boleh digabung dengan syarat dan ketentuan (menurut Bisnis.com, PP 33/2026 melarangnya).
- **Pengguna yang tidak setuju** tetap dihitung di angka total, tanpa nama.
- **Tidak pernah dibagikan:** email, nomor HP, dan PB pengguna. Toko yang ingin menghubungi pengguna tetap menunggu pengguna menekan Hubungi toko.
- Ini bukan nasihat hukum. Bentuk persetujuan dan kebijakan privasinya sebaiknya diperiksa dosen sebelum dirilis.

### 2.6 Yang sudah ada di `main`

| Bagian | Berkas | Keterangan |
|---|---|---|
| Harga dan batas produk | `lib/features/shop/data/shop_offer.dart` (`ShopPlan`) | Basic 29.000/5, Plus 49.000/10, Pro 99.000/25, plus Kesepakatan khusus |
| Harga di server | `supabase/migrations/20261210090000_harga_paket_toko.sql` (`admin_send_offer`) | Server yang menentukan harga, bukan app |
| Halaman Paket toko | `lib/features/shop/pages/shop_plan_page.dart`, rute `/toko-saya/paket` | Status paket, penawaran (Bayar/Tolak), masa coba, Minta ganti paket |
| Masa coba 30 hari | Pintasan "Masa coba 30 hari" di lembar Kirim penawaran admin | Penawaran Plus 1 bulan dengan potongan penuh; total Rp0 langsung aktif |
| Pengingat masa coba | `TrialReminder` | Muncul saat sisa ≤ 7 hari, bisa ditutup |
| Minta ganti paket | RPC `request_plan_change`, notifikasi HP admin | Satu permintaan per toko, bisa dibatalkan |
| Batas produk tampil | Server dan app | Produk di atas batas tetap tersimpan, tapi tidak tampil |

Paket toko tidak dipilih sendiri oleh toko. Paket selalu datang lewat **penawaran admin** setelah obrolan WhatsApp, supaya ada sentuhan personal dan harganya bisa disesuaikan.

### 2.7 Yang sudah dibuat dan yang belum

**Sudah (putaran uji):** migrasi `20261211090000_statistik_pengunjung.sql` (tabel `product_events` dan `product_impressions`, kolom `profiles.share_interest`, fungsi `record_product_event`, `record_impressions`, `shop_stats`, `shop_interested`); `StatsRecorder` dan pemicu di detail produk, kartu produk, dan hasil Saran; sakelar di Akun; halaman `/toko-saya/statistik`; laporan bulanan lewat notifikasi HP (dihitung di app).

**Belum:** pembagian per paket, fitur jangkauan (artikel Tahukah Kamu? dan sorotan Beranda), laporan unduhan Pro, dan pencatatan kontak dari tombol di halaman toko (kejadian wajib punya produk). Rencana awalnya, untuk acuan:


1. **Pencatatan kejadian (server).** Tabel baru, misalnya `product_events`:
   - `product_id`, `shop_id`, `kind` (`tayang` / `tekan` / `kontak`), `source` (`beranda` / `perlengkapan` / `saran` / `artikel`), `user_id` (boleh kosong), `created_at`;
   - RLS: pemain hanya boleh menambah baris; toko hanya boleh membaca ringkasan tokonya sendiri lewat fungsi atau view, bukan baris mentah;
   - tayangan sebaiknya dicatat sekali per produk per sesi layar, supaya tidak membengkak.
2. **Pemicu di app:**
   - tayang dicatat saat kartu produk terlihat;
   - tekan dicatat saat membuka `/produk/:id`;
   - kontak dicatat saat tombol WhatsApp di produk atau toko ditekan;
   - sumbernya diambil dari layar asal.

   Saat ini `contactedProvider` hanya mencatat PB yang dihubungi, dan hanya di HP, jadi tidak bisa dipakai untuk toko.
3. **Halaman Statistik Pengunjung** di mode toko. Isinya: angka 30 hari terakhir, produk teratas, dan sesuai paket, tren mingguan, sumber kunjungan, serta daftar peminat. Perlu keadaan kosong ("Belum ada kunjungan") dan keadaan galat.
4. **Sakelar persetujuan** di Akun pemain, mati secara bawaan.
5. **Laporan bulanan** lewat notifikasi, dan versi unduhan untuk Pro.
6. **Fitur jangkauan:** produk Plus/Pro di artikel Tahukah Kamu? yang terkait, dan sorotan Pro di Beranda.

---

## 3. PB Plus (PB berbayar)

### 3.1 Konsep: freemium yang dibedakan oleh fitur pengurus

PB tetap bisa masuk **gratis**. Yang dijual adalah **kemudahan mengurus**: PB santai cukup memakai PB Gratis, sedangkan PB serius yang rajin menagih iuran dan mencatat kehadiran akan merasakan manfaat PB Plus.

| Fitur | PB Gratis | PB Plus |
|---|---|---|
| Tampil di Cari PB dan menerima pendaftaran | Ya | Ya, dengan label PB Plus |
| Member aktif | Sampai **35** | Tanpa batas |
| Jadwal sesi, kuota, daftar tunggu | Ya | Ya |
| Kehadiran | Catat manual | Catat manual + rekap per member |
| Iuran | Catat siapa sudah bayar | Pengingat iuran otomatis, laporan kas bulanan, ekspor |
| Pengurus | 1 orang | Sampai 5 orang |
| **Harga** | **Rp0** | **Rp49.000 per bulan**, atau **Rp490.000 per tahun** (dua bulan gratis) |

**Member aktif** adalah member yang hadir minimal sekali dalam 30 hari terakhir.

### 3.2 Alasan nominal dan aturannya

- **Rp49.000 sama dengan paket toko Plus**, supaya daftar harga YukBadmin mudah diingat. Untuk PB berisi 30 orang, biayanya sekitar **Rp1.633 per member per bulan**, jauh di bawah iuran satu sesi.
- **Harga tahunan Rp490.000** sama dengan 10 bulan, jadi pembayar tahunan mendapat dua bulan gratis. Ini mendorong PB berkomitmen lebih lama.
- **Kenapa ukuran PB tidak dijadikan pemisah utama:** kebanyakan PB berukuran mirip, sekitar 30 member. Batas di bawah angka itu memaksa hampir semua PB membayar; batas jauh di atasnya membuat hampir tidak ada yang membayar. Yang nilainya berbeda antar-PB adalah kebutuhan mengurus. Reclub juga menaruh pencatatan pembayaran host di paket berbayarnya.
- **Kenapa batasnya 35 member aktif:**
  - PB normal punya sekitar 20 member yang rutin main, jadi batas 35 memberi ruang sekitar 1,75 kali;
  - member yang jarang main tidak dihitung, jadi yang terkena hanya PB yang benar-benar ramai, yang juga paling banyak memakai server;
  - angka 20 masih dari pengamatan tim dan perlu dikonfirmasi lewat wawancara.
- **Melewati batas tidak langsung memblokir:**
  - pengurus mendapat pemberitahuan dan masa tenggang 30 hari;
  - selama masa tenggang semua fitur tetap jalan;
  - kehadiran member yang sudah ada tidak pernah diblokir;
  - kalau masa tenggang lewat tanpa naik ke Plus, yang ditahan **hanya penerimaan member baru**.
- **Yang dibutuhkan pemain tidak dikunci** (tampil di Cari PB, jadwal, kuota). Kalau dikunci, PB pindah ke grup WhatsApp dan Cari PB jadi sepi, padahal Cari PB adalah alasan toko mau membayar.
- **Yang sengaja tidak dibatasi:** jumlah sesi dan foto. Batas seperti itu menghukum PB yang rajin main, padahal PB itulah yang membuat aplikasi terlihat hidup.
- **Promosi lomba tidak masuk paket PB.** Penyelenggara lomba bisa GOR, EO, kampus, atau komunitas, dan kebanyakan PB tidak pernah mengadakan lomba. Promosi tetap dibayar terpisah Rp25.000 per lomba.
- **Pembanding:**
  - Spond memungut biaya per transaksi;
  - TeamSnap memberi paket gratis untuk tim kecil dan memungut biaya dari tim besar;
  - Reclub Supporter $2,99 per bulan;
  - AYO Indonesia gratis untuk pemain, dengan uang datang dari booking lapangan.

  Polanya sama: pemain gratis, uang datang dari pengelola atau pihak bisnis.

### 3.3 Program 20 PB Pertama Surabaya

- **Isi:** 20 PB pertama mendapat **PB Plus gratis 6 bulan**, lalu **diskon 50% seumur langganan** (Rp24.500 per bulan).
- **Kenapa 20, bukan 100:** menurut Antara, baru ada 29 klub terdaftar di Pengkot PBSI Surabaya. Kuota 20 terasa eksklusif, bisa dicapai, dan cukup untuk 8–10 wawancara.
- **Kenapa 6 bulan, bukan gratis selamanya:** PB pendiri biasanya yang paling aktif, jadi paling banyak memakai server. Enam bulan cukup untuk satu semester main dan beberapa siklus iuran, sehingga PB sempat merasakan manfaatnya sebelum membayar.
- **Syarat** (supaya kuota tidak habis oleh PB fiktif):
  - berlokasi di Surabaya dan lolos verifikasi PB;
  - minimal 4 sesi tercatat dan 10 member bergabung lewat app dalam 60 hari pertama (kalau tidak tercapai, slot dibuka untuk PB lain);
  - satu pengurus hanya untuk satu PB.
- **Yang diminta dari PB pendiri:** bersedia diwawancarai pada bulan ke-1 dan ke-6.
- **Di app:** lencana "PB Pendiri" dan hitung mundur kuota ("Tinggal 7 dari 20") di formulir Daftarkan PB.

### 3.4 Tempat upgrade di app (rencana)

Tiga aturan:
1. Tidak ada kunci di layar pemain.
2. Coba dulu sebelum membayar.
3. Tidak ada gembok yang tersebar di mana-mana.

- **Halaman Paket PB** (Akun mode pengurus → Paket PB). Pengurus memilih dan membayar sendiri lewat Midtrans, berbeda dari toko yang lewat penawaran admin. Isinya:
  - kartu status: Gratis, PB Plus, atau PB Pendiri beserta sisa bulan gratis;
  - member aktif dibanding batas 35;
  - perbandingan Gratis dan Plus;
  - tombol upgrade. Kalau Plus aktif, tombol diganti tanggal berakhir, Perpanjang, dan riwayat bayar.

  Galat: "Coba lagi". Pembayaran belum terkonfirmasi: kartu "Menunggu pembayaran" dengan "Cek status".
- **Tiga pengingat kecil**, masing-masing bisa ditutup dan punya tautan "Lihat paket":
  1. PB mencapai 30 dari 35 member aktif: baris di beranda pengurus.
  2. Pengurus membuka fitur Plus (laporan kas, pengingat otomatis, tambah pengurus kedua): tampil contoh singkat isi fitur itu, bukan layar kosong atau gembok.
  3. Masa gratis hampir habis (sisa 14 hari untuk PB pendiri): notifikasi HP dan baris di beranda.

### 3.5 Keadaan sebelum PB Plus dibuat (11 Desember 2026)

Bagian ini menggambarkan keadaan sebelum PB Plus dibuat. Untuk keadaan sekarang, baca `KONDISI_APLIKASI.md`.

- **Belum ada kode PB Plus sama sekali.** `PaymentKind` hanya punya `promosi_lomba`, `langganan_toko`, dan `penawaran_toko`.
- **Semua PB gratis tanpa batas member.**
- **Beberapa pengurus per PB sudah bisa dipakai gratis** (Pengurus PB, `/kelola/pengurus`). Kalau PB Plus dibuat sesuai rencana, fitur ini pindah ke Plus (Gratis hanya 1 pengurus). Pengurus PB yang sudah ada perlu dipertahankan, misalnya lewat masa transisi. Ini perlu diputuskan tim.
- Pengingat iuran sekarang dikirim manual per penerima lewat WhatsApp. Ini tetap gratis; yang masuk Plus adalah pengingat **otomatis**.
- **Belum ada:** laporan kas bulanan, ekspor, rekap kehadiran per member, dan penghitung member aktif.

### 3.6 Yang perlu dibuat untuk PB Plus

1. **Server:**
   - kolom paket di `pbs` (`plan`, `plan_until`, `founder`);
   - fungsi penghitung member aktif (hadir dalam 30 hari dari `attendance`);
   - jenis pembayaran baru `pb_plus` di `buat-pembayaran` dan `notifikasi-midtrans`;
   - aturan masa tenggang;
   - RLS supaya status paket tidak bisa diubah pengurus sendiri.
2. **App:**
   - halaman Paket PB;
   - label PB Plus di Cari PB;
   - lencana PB Pendiri;
   - tiga pengingat;
   - pratinjau fitur Plus;
   - fitur Plus-nya sendiri (laporan kas, pengingat otomatis, ekspor, rekap kehadiran).
3. **Cara bayar per platform:**
   - memakai `purchaseChannelProvider` yang sudah ada;
   - selama tugas kuliah, Midtrans di Android dan iOS;
   - saat rilis App Store, iOS hanya menampilkan status karena PB Plus termasuk layanan digital (App Review Guidelines 3.1.1).

---

## 4. Hitungan kasar per bulan (skenario, bukan proyeksi)

| Pos | Tahun 1 | Tahun 2 |
|---|---|---|
| PB pendiri | 20 PB, gratis: Rp0 | 30% lanjut dengan diskon 50%: 6 × Rp24.500 = Rp147.000 |
| PB biasa yang naik ke Plus (5%) | 30 PB → 1 × Rp49.000 = Rp49.000 | 60 PB → 3 × Rp49.000 = Rp147.000 |
| Toko (rata-rata Rp55.000) | 10 toko = Rp550.000 | 20 toko = Rp1.100.000 |
| Promosi lomba | 1 × Rp25.000 | 2 × Rp25.000 = Rp50.000 |
| **Total pendapatan** | **± Rp624.000** | **± Rp1.444.000** |
| Biaya server | ± Rp400.000 | ± Rp400.000–800.000 |

Angka konversi 5% diambil dari tengah benchmark freemium B2B: 3,7% (First Page Sage), median 8% (ChartMogul), dan 6–8% (Userpilot).

**Pesan untuk dosen:** pendapatan dari PB memang kecil di awal. Fungsinya membuat pendapatan ikut naik bersama biaya, bukan menjadi sumber untung utama. Toko tetap menjadi sumber utama.

**Asumsi yang paling perlu diuji:**
- jumlah PB aktif di Surabaya;
- persentase PB pendiri yang lanjut membayar (30% masih tebakan);
- konversi 5%;
- rata-rata toko Rp55.000 (bulan masa coba belum dikurangkan);
- biaya akun Apple Developer (± $99 per tahun) belum dihitung.

---

## 5. Validasi sebelum harga dikunci

Target: 8–10 pengurus PB dan 5 pemilik toko di Surabaya.

- **Pengurus PB:**
  - jumlah member aktif dan frekuensi main;
  - cara menagih iuran sekarang;
  - bagian paling merepotkan;
  - pernah membayar alat atau aplikasi apa;
  - siapa yang akan membayar (kas PB, pengurus, atau member);
  - kisaran harga dengan metode Van Westendorp (terlalu murah / murah / mulai mahal / terlalu mahal).
- **Pemilik toko:**
  - dari mana pembeli baru datang;
  - angka apa yang paling meyakinkan (tayangan, tekan, chat WhatsApp, atau nama peminat);
  - apakah angka total tanpa nama sudah cukup;
  - kisaran harga.
- **Uji di app setelah wawancara:**
  - berapa PB yang menekan "Coba PB Plus";
  - berapa toko Basic yang membuka Statistik Pengunjung setiap minggu (kalau jarang dibuka, fitur ini belum cukup kuat jadi alasan naik paket);
  - berapa toko yang lanjut berlangganan setelah masa coba.

## 6. Risiko dan penahannya

| Risiko | Tanda awal | Penahan |
|---|---|---|
| PB merasa dipaksa bayar lalu pindah ke WhatsApp | Sedikit yang mencoba Plus, PB berhenti membuat sesi | Fitur inti tetap gratis, batas 35 dengan masa tenggang 30 hari, PB tidak pernah dihapus dari Cari PB |
| PB pendiri pergi setelah 6 bulan | Banyak yang turun ke Gratis di bulan ke-7 | Pengingat sejak bulan ke-5, diskon 50% terus berlaku |
| Toko tidak melihat hasil | Statistik jarang dibuka, paket tidak diperpanjang | Laporan kontak WhatsApp bulanan di semua paket |
| Pengguna merasa diawasi toko | Sedikit yang menyalakan persetujuan, ada keluhan | Persetujuan mati secara bawaan, tidak ada data kontak yang dibagikan |
