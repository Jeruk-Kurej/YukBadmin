# YukBadmin: panduan lengkap aplikasi

Dokumen ini menjelaskan seluruh aplikasi YukBadmin dalam satu file: masalah yang diselesaikan, siapa penggunanya, setiap fitur (layar, isian, alur, aturan), desain, data, server, dan batasannya. Ditulis supaya mudah dibaca.

Keadaan per 31 Desember 2026. Kalau ada yang bertentangan, urutan acuannya: kode di `lib/`, lalu dokumen ini, lalu `docs/PROGRESS.md` (catatan harian, sebagian sudah usang), lalu `docs/DESIGN.md` untuk tampilan.

**Cara membaca cepat:**
- Bagian 1–3: apa dan untuk siapa.
- Bagian 4: cara aplikasi disusun dan dinavigasi.
- Bagian 5–10: fitur per peran, masing-masing dengan masalah, layar, isian, alur, dan aturan.
- Bagian 11–13: uang, server, notifikasi.
- Bagian 14–16: desain, aturan kerja, dan batasan.

---

## 1. Ringkasan satu paragraf

YukBadmin adalah aplikasi Flutter (Android dan iOS) yang menghubungkan orang yang baru mau main badminton dengan PB (perkumpulan bulu tangkis, klub komunitas), membantu pengurus PB mengelola member, jadwal, kehadiran, dan iuran, serta menampilkan perlengkapan dari toko partner. Di atas itu ada lapisan komunitas (Tips Legenda, Tahukah Kamu?, Info lomba) dan dua sumber pemasukan: langganan toko partner dan promosi lomba berbayar. Slogan: "Your badminton buddy, from your first game to your home club."

Proyek mata kuliah DEPD, Universitas Ciputra, Tim OHEB: Hanzelius (PM), Bryan Carlie L. S. (Software Engineer), Mario Ruby A. (QA), Filemon Jose H. (Backend), Jason Christopher (UI/UX).

## 2. Masalah yang diselesaikan

| Masalah di lapangan | Siapa yang merasakan | Jawaban YukBadmin |
|---|---|---|
| Pemain baru tidak tahu PB mana yang cocok dengan level, lokasi, dan harinya. Info PB tersebar di grup WhatsApp dan dari mulut ke mulut. | Pemain | Cari PB urut dari yang terdekat, dengan filter level F–S, jarak, hari, dan jenis member; peta; kartu "Cocok untukmu?"; penjelasan arti level. |
| Pemain baru sungkan menghubungi pengurus yang tidak dikenal. | Pemain | Tombol "Tanya" dengan pesan WhatsApp yang sudah disiapkan dan kalimat penenang; atau "Gabung" lewat permintaan di app. |
| Pengurus mencatat member, kehadiran, dan iuran di buku, chat, atau Sheets, sehingga mudah salah dan sulit menagih. | Pengurus PB | Kelola PB: member, jadwal, kehadiran, iuran per sesi, bukti transfer, pengingat WhatsApp, impor catatan lama (teks atau foto dengan AI). |
| Member tidak tahu jadwal, siapa yang ikut, dan status iurannya sendiri. | Member PB | PB-ku: jadwal, konfirmasi ikut, daftar tunggu, Iuranku, kirim bukti transfer, ajukan pengembalian. |
| Pemain baru bingung memilih raket, sepatu, senar, dan grip. | Pemain | Saran perlengkapan berbasis aturan dengan alasan yang ditampilkan, lalu produk dari toko partner. |
| Toko perlengkapan lokal sulit menjangkau pemain baru. | Toko partner | Etalase di tab Perlengkapan dan di hasil Saran; pembeli menghubungi toko lewat WhatsApp. |
| Penyelenggara lomba lokal sulit menjangkau pemain. | Penyelenggara | Info lomba di Beranda, promosi berbayar Rp25.000 per lomba. |
| Aplikasi butuh pemasukan dan terasa seperti komunitas (masukan dosen). | Tim | Langganan toko, promosi lomba, konten komunitas, mode Admin. |

**Yang sengaja tidak dikerjakan:** booking lapangan, pembayaran iuran di dalam app (iuran tetap transfer di luar app, app hanya mencatat), chatbot AI untuk saran, dan peran moderator per PB.

## 3. Pengguna dan peran

Satu akun bisa memegang beberapa peran. Semua orang masuk sebagai pemain; peran lain dibuka lewat tombol mode di bagian atas Akun. Yang belum punya PB melihat kartu "Punya PB sendiri?", dan yang belum punya toko melihat "Punya toko perlengkapan?".

| Peran | Cara mendapatkannya | Yang bisa dilakukan |
|---|---|---|
| Pemain | Otomatis setelah masuk | Cari dan simpan PB, tanya atau gabung PB, lihat perlengkapan dan saran, baca konten, lihat dan promosikan lomba |
| Member PB | Diterima pengurus (permintaan gabung) atau ditambahkan pengurus | PB-ku: jadwal, ikut/batal, daftar tunggu, iuran, bukti transfer, pengembalian |
| Pengurus PB | Mendaftarkan PB, atau menerima undangan pemilik PB di Beranda, Akun, atau Notifikasi | Mode Kelola PB |
| Toko partner | Mengajukan kerja sama dari Akun ("Punya toko perlengkapan?"), lalu disetujui lewat penawaran admin | Mode Toko: produk, pelanggan dan servis raket, profil toko, paket toko |
| Admin YukBadmin | Email terdaftar di tabel `admins` (server) atau `--dart-define=ADMIN_EMAILS=...` (mode lokal) | Mode Admin: konten, lomba, toko, ringkasan pemasukan |

Peran aktif dipilih lewat dropdown mode di Akun. Setiap mode punya tab bar sendiri.

## 4. Susunan aplikasi

### 4.1 Teknologi

- **Flutter** (pakai 3.47.x), **Riverpod 3** untuk state, **go_router** untuk rute.
- **Supabase**: Auth (Google dan email), Postgres dengan Row Level Security, Storage untuk foto, Realtime, dan Edge Functions.
- **Midtrans Snap Sandbox** untuk pembayaran promosi lomba dan paket toko.
- **Gemini** (`gemini-3.5-flash-lite`) lewat Edge Function `baca-catatan` untuk membaca foto catatan.
- **OpenStreetMap**, tanpa kunci API: gambar peta lewat `flutter_map`, alamat lewat Nominatim, dan saran tempat selagi mengetik lewat Photon.
- **`geolocator`** untuk lokasi HP, hanya saat pemain memintanya.
- Font dibundel: Bricolage Grotesque (judul), Plus Jakarta Sans (isi), Barlow Condensed (angka papan skor).
- Paket penting lain: `image_picker` + `image_cropper` (foto dengan pilihan rasio), `flutter_local_notifications` (notifikasi HP), `shared_preferences` (cache).

### 4.2 Dua mode data

| Mode | Cara menjalankan | Perilaku |
|---|---|---|
| Supabase | `flutter run --dart-define-from-file=env/dev.json` | Data di server, tersinkron antar-HP, pembayaran Midtrans Sandbox |
| Lokal | `flutter run` tanpa env | Data di HP saja, akun lokal (hash SHA-256 + salt), data contoh, pembayaran "Mode demo" tanpa uang, login Google hanya pesan |

Layar tidak tahu sedang di mode mana. Layar hanya membaca provider Riverpod dan antarmuka repository (`PbRepository`, `GearRepository`, `ShopBackend`, `NoteParser`, `PaymentGateway`). Menyambungkan server berarti mengganti implementasi repository, bukan layar.

### 4.3 Struktur folder

```
lib/
  main.dart              Titik masuk: cache, tema, notifikasi HP, router
  app/                   theme.dart (warna, teks, radius), router.dart, tours.dart,
                         smash_splash.dart (splash), realtime_sync.dart
  core/data/             local_store.dart (cache + kunci), supabase_config.dart, foto,
                         spreadsheet.dart (berkas Excel), file_share.dart (lembar bagikan)
  core/notifications/    notifikasi HP
  core/widgets/          komponen bersama (yb_widgets.dart, yb_brand.dart, bar_chart.dart, photo.dart, tour.dart, ...)
  features/
    auth/                pengenalan, masuk, preferensi
    home/                Beranda pemain
    account/             Akun, Bantuan, Notifikasi, Riwayat transaksi, notifikasi HP
    location/            lokasi pemain, pencarian tempat, dan peta pilih lokasi
    pb/                  Cari PB, peta, filter, detail PB, gabung, tersimpan
    club/                PB-ku (sisi member), tiket sesi
    manage/              semua fitur pengurus
    pb_plus/             paket PB, Laporan kas, dan Rekap kehadiran
    gear/                Perlengkapan, produk, detail toko, saran
    shop/                toko partner: daftar, produk, profil, paket
    content/             Tips Legenda dan Tahukah Kamu?
    competition/         Info lomba dan promosi
    payment/             gerbang bayar, aturan cara bayar per platform, catatan pembayaran
    admin/               mode Admin
supabase/
  migrations/            skema, RLS, fungsi (dijalankan berurutan di SQL Editor)
  functions/             baca-catatan, buat-pembayaran, cek-pembayaran, kirim-notifikasi, notifikasi-midtrans
test/                    tes unit dan widget (2.027 tes per 2 Januari 2027)
```

Tiap fitur dibagi `data/` (model, repository, logika murni), `state/` (provider), dan `pages/` (layar).

### 4.4 Navigasi dan tab per mode

| Mode | Tab bar | Rute utama |
|---|---|---|
| Pemain | Beranda, Cari PB, Perlengkapan, Akun | `/beranda`, `/cari`, `/perlengkapan`, `/akun` |
| Pengurus | Beranda, Member, Jadwal, Iuran, Akun | `/kelola/beranda`, `/kelola/member`, `/kelola/jadwal`, `/kelola/iuran`, `/kelola/akun` |
| Toko | Produk, Pelanggan, Akun | `/toko-saya/produk`, `/toko-saya/pelanggan`, `/toko-saya/akun` |
| Admin | Konten, PB, Lomba, Toko, Akun | `/admin/konten`, `/admin/pb`, `/admin/lomba`, `/admin/toko`, `/admin/akun` |

Aturan navigasi (Apple HIG): hanya layar di tab bar yang jadi halaman utama; semua subhalaman punya tombol kembali di kiri atas. Rute pengurus, toko, dan admin dijaga di `router.dart`: tanpa PB atau toko, pengguna diarahkan ke pendaftaran; rute `/admin/...` ditolak untuk non-admin.

---

## 5. Masuk dan awal pemakaian

### 5.1 Splash

Animasi pembuka 2,4 detik (`lib/app/smash_splash.dart`): kok di tengah (sama dengan layar bawaan HP), lalu seorang anak berikat kepala biru melompat naik dari bawah layar, melayang pelan ke tengah, dan men-smash kok tanpa sempat mendarat. Kok menghantam "kaca" layar di kanan bawah, retakan menjalar seperti sarang laba-laba dari titik itu, lalu kepingan kaca rontok satu per satu mulai dari titik hantam sampai seluruh layar terbuka dan menampakkan aplikasi. Latarnya biru malam polos, tanpa bidang bulat di belakang pemain. Karakter adalah 12 bingkai gerakan smash tampak samping (`assets/splash/smash/`, dipotong oleh `tool/split_frames.py` dari lembar `pemain-gerakan-smash.webp`) yang diputar berurutan: siap, langkah, muat, lepas landas, pukul, lanjutan, mendarat (`lib/app/splash/`). Kalau pengaturan "kurangi gerak" aktif, atau gambar karakter gagal dibaca dalam 1,5 detik, splash hanya memudarkan logo atau dilewati.

### 5.2 Pengenalan (`/kenalan`)

Tiga poster saat app pertama kali dibuka di HP itu: "Cari" (cari PB), "Main" (jadwal, konfirmasi ikut, dan iuran), dan "Rapi" (urus PB). Contoh di tiap poster adalah kartu yang sama dengan di halamannya: kartu PB di Peta, tiket sesi di Beranda, dan angka ringkas di Beranda pengurus. Bergeser sendiri tiap 6 detik sampai poster terakhir, dan bisa juga digeser atau lewat "Lanjut" dan tombol kembali. Selama layar disentuh, ia menunggu; setelah orang mundur, ia berhenti bergeser sendiri. Dengan "kurangi gerakan" atau pembaca layar, tidak bergeser sendiri. Ada tiga garis penanda langkah. Setelahnya layar sambutan berisi semua yang bisa dilakukan di YukBadmin, dipandu maskot. Hanya tampil sekali per HP, bukan per akun.

### 5.3 Masuk (`/masuk`, `/masuk/email`)

- Layar Masuk menjelaskan tujuan app, termasuk "bukan untuk booking lapangan".
- **Masuk dengan email** (tombol utama) lalu **Lanjut dengan Google** (mengikuti pedoman merek Google). Tidak ada Apple atau nomor HP.
- Formulir email punya segmen Masuk/Daftar. Isian: nama (saat daftar), email, kata sandi minimal 8 karakter.
- Galat yang dijelaskan: "Email atau kata sandi salah", "Email ini sudah terdaftar", dan email yang terdaftar lewat Google diarahkan ke "Lanjut dengan Google".
- Verifikasi email tidak menahan pengguna: setelah daftar langsung bisa memakai app; pengingat "Email belum diverifikasi" ada di Akun.

### 5.4 Preferensi main (`/preferensi`)

- Muncul sekali per akun setelah masuk pertama kali (bisa "Lewati"), dan bisa diubah dari Akun.
- Isian: **level** dipilih per huruf F sampai S dalam tiga kelompok (Baru mulai F–E, Menengah D–C, Mahir B–S) dengan keterangan arti huruf yang dipilih; **lokasi** (membuka halaman Pilih lokasi, lihat 6.2); **hari main**.
- Yang tampil di profil hanya kecamatan dan kotanya. Lokasi baru dipakai setelah disimpan.
- Pemain yang melewati preferensi dianggap level F.
- Level dan hari main dipakai untuk menandai dan mengurutkan PB yang cocok.

### 5.5 Tur aplikasi

Tur memakai layar asli: layar digelapkan kecuali bagian yang disorot, dengan balon berisi langkah, judul, satu kalimat, dan tombol Lewati/Lanjut. Maskot berdiri di antara sorotan dan balon, menunjuk ke atas atau ke bawah (dicerminkan bila sasarannya di kiri), dan meluncur ke sorotan berikutnya; ia disembunyikan bila ruangnya sempit. Kotak ajakan "Mulai tur" disapa maskot yang melambai. Gambar pose ada di `assets/mascot/` (dipotong oleh `tool/cut_mascot.py`), widgetnya `lib/core/widgets/mascot.dart`; gerak diamnya hanya menyala di app sungguhan dan semua gerak mati bila "kurangi gerak" aktif.
- **Tur pemain** (Akun → "Tur aplikasi"): cari PB → filter → saran perlengkapan → PB-ku → kartu daftar PB atau tombol mode.
- **Tur pengurus** (ajakan di beranda pengurus baru, atau Akun → "Tur pengurus"): member → catat kehadiran → Iuran → Pengurus PB → lihat halaman.

---

## 6. Fitur pemain

### 6.1 Beranda (`/beranda`)

Masalah: pemain perlu tahu "hari ini ada apa" tanpa membuka banyak layar. Beranda punya tugas sendiri, bukan salinan Cari PB.

Isi dari atas ke bawah:
1. **Hero biru malam berbusur**: logo, sapaan "Halo, …", keadaan hari ini, lonceng notifikasi. Member juga mendapat papan skor (sesi 7 hari, belum dijawab, belum lunas). Tombol "Cari PB" hanya untuk yang belum punya PB.
2. **Ajakan jadi pengurus**, hanya kalau ada yang belum dijawab: kartu "Jadi pengurus …?" dengan tombol Terima dan Tolak. Kartu yang sama ada di Akun.
3. **Untuk member PB**: "Jadwalmu" (tautan "PB-ku" di judulnya) berisi tiket sesi besar (`SessionTicket`), lalu kalender mini tujuh hari (lingkaran tanggal gaya Kalender iOS, titik di hari yang ada sesi, tekan hari untuk melihat tiketnya). "Iuranku" hanya muncul kalau ada tagihan belum lunas, sebagai kartu stiker yang warnanya mengikuti batas bayar (limau, kuning, merah).
4. **Untuk yang belum punya PB**: langkah memulai (isi preferensi, simpan PB, minta gabung), status permintaan gabung, dan PB tersimpan.
5. **Komunitas**: Info lomba, lalu Tips Legenda, lalu Tahukah Kamu?. Info lomba selalu ada: kalau kosong tertulis "Belum ada lomba", dan tautan "Promosikan di sini" membuka Lombaku. Seksi artikel yang kosong tidak tampil.

Sejak 11 Desember 2026, Beranda dirampingkan: daftar PB-ku dan "Kas PB-mu" tidak lagi di Beranda. PB-ku dibuka dari tautan di judul Jadwalmu atau dari Akun, dan persentase iuran lunas untuk pengurus ada di dasbor Kelola.

Tiket sesi: potongan tanggal limau, garis sobekan, badan biru malam dengan foto PB sangat tipis; isi jenis sesi, PB, jam, tempat, jumlah yang ikut, dan status ("Kamu ikut", "Bayar Rp…", "Tidak ikut"). Seluruh tiket ditekan untuk menjawab ikut atau batal di PB-ku.

### 6.2 Cari PB (`/cari`, `/cari/peta`)

- Kolom cari, chip filter, dan daftar kartu PB (`PbPhotoCard`: foto dengan gradasi, label kuota, level besar di kanan atas, nama, jadwal, iuran, jumlah dan jenis member). Daftar dibagi 5 PB per halaman. Di bawahnya ada navigasi halaman: nomor halaman aktif bisa diketik, dan titik-titik (…) bisa ditekan untuk memilih halaman; mengganti filter kembali ke halaman 1. Daftar Member di mode Pengurus memakai pola yang sama, 10 member per halaman.
- **Urutan**: dari PB yang terdekat dengan lokasi pemain, di kota mana pun. Kartunya menulis "Kecamatan, Kota · 4,2 km". Yang sama jauhnya diurutkan menurut level dan hari main. Lokasi belum diisi: urut yang paling cocok dulu, dan ada ajakan "Cari yang terdekat" di atas daftar. PB tanpa titik di peta ada di akhir.
- **Pilih lokasi** (`/lokasi`, dibuka dari "Terdekat dari …"), ada tiga cara:
  1. **Lokasi saat ini**: memakai GPS HP. Izinnya baru diminta saat baris ini ditekan. Kalau ditolak atau GPS-nya mati, ada tautan ke pengaturan HP, dan dicoba lagi sendiri setelah kembali. Kalau yang ditolak hanya "Akurasi Lokasi" dari Google, GPS-nya tetap dipakai.
  2. **Mengetik nama tempat**, tidak harus nama jalan: kampus, GOR, mal, kecamatan, atau kota. Saran muncul mulai huruf ketiga. GOR tempat main PB yang terdaftar juga ketemu walau belum ada di OpenStreetMap. Link Google Maps bisa ditempel.
  3. **Pilih di peta**: geser dan cubit peta sampai pinnya pas, lalu "Pakai lokasi ini".

  Lima lokasi terakhir tersimpan dan bisa dihapus. Titik lokasinya hanya ada di HP, tidak dikirim ke server YukBadmin. Untuk membaca alamatnya, titik yang sudah dibulatkan sekitar 100 meter ditanyakan ke OpenStreetMap.
- **Filter** (lembar bawah): level F–S (kotak sama lebar), jarak (Semua, 5, 10, atau 25 km; yang belum ada PB-nya tidak ditawarkan), waktu dan hari, jenis member (tetap, insidental, semua). Reset berupa teks. Label "Level" punya ikon "?" yang membuka "Arti level" (half sheet).
- **Peta** adalah subhalaman: pin berikon kok, pin terpilih merah dengan nama, kartu PB di bawah, tombol "Cari di area ini" setelah peta digeser.

### 6.3 Detail PB (`/pb/:id`)

- Hero berfoto dengan label sorotan, level besar, nama, tombol simpan (bintang).
- Strip angka papan skor: tempat terisi, iuran per sesi, sesi per minggu.
- **Isi iuran** ditulis kalau pengurus mengisinya, misalnya "Sudah termasuk sewa lapangan dan shuttlecock.", lalu biaya pelatih dan jumlah lapangan per sesi. Yang belum diisi tidak disebut, jadi app tidak menebak.
- Kartu "Cocok untukmu?" berdasarkan preferensi.
- Jadwal latihan rutin, lokasi GOR, galeri foto, tahun berdiri, tanda "pakai tes level".
- **Daftar member opt-in**: hanya pemain yang menyalakan "Profilku terlihat member lain" yang tampil (nama, level, kecamatan dan kota, hari main, gaya main). Sisanya dihitung saja ("12 member lain memilih tidak menampilkan profilnya"). Jenis member dan kontak tidak pernah ditampilkan.
- Bar bawah: **Tanya** (tombol bergaris, membuka lembar dengan pesan WhatsApp siap kirim) dan **Gabung** (tombol utama, mengirim permintaan gabung di app).

### 6.4 Gabung PB dan status

- Dua jalur: permintaan di app (diterima atau ditolak pengurus) atau menghubungi lewat WhatsApp.
- Satu daftar "Status gabung" menyatukan keduanya. Permintaan di app jadi sumber utama dan menggantikan status WhatsApp untuk PB yang sama. Baris WhatsApp bisa ditandai sendiri statusnya.
- Yang diterima otomatis tercatat sebagai member dan PB itu muncul di PB-ku. Statusnya berubah saat itu juga, tanpa masuk ulang, dan pemain mendapat notifikasi HP baik diterima maupun belum.

### 6.5 PB tersimpan (`/tersimpan`)

PB yang diberi bintang, plus bagian "Sudah kamu hubungi" untuk PB yang dibuka lewat "Buka WhatsApp".

### 6.6 PB-ku (`/pb-ku`, `/pb-ku/:pbId`), sisi member

Masalah: member perlu tahu jadwal, menjawab ikut, dan membayar iuran tanpa bertanya di grup.

- **Jadwal**: sesi mendatang berupa tiket dengan sakelar "Ikut sesi ini".
- **Kuota dan daftar tunggu**: pengurus boleh mengisi kuota pemain per sesi. Kalau penuh, member yang menjawab ikut masuk daftar tunggu (tanpa tagihan). Begitu ada yang batal atau kuota ditambah, antrean terdepan otomatis jadi ikut, ditagih, dan mendapat pemberitahuan "Kamu masuk dari daftar tunggu".
- **Diikutkan pengurus**: pengurus bisa mendaftarkan member ke sesi. Yang punya akun mendapat notifikasi berisi hari, tanggal, jam, dan tempatnya, dan tetap bisa mengubah jawabannya.
- **Bayar dulu, baru ikut**: kalau PB-nya memilih "Harus bayar dulu", menekan ikut membuka lembar bayar. Member tercatat ikut begitu bukti transfernya terkirim. Kalau tempatnya keburu penuh, buktinya tidak dicatat dan ia bisa memilih masuk daftar tunggu. Yang mau membayar tunai diarahkan bertanya ke pengurus.
- **Iuranku**: status per sesi: belum bayar, menunggu dicek, ditolak (dengan alasan), lunas. Cara bayar diisi pengurus di Profil PB.
- **Batas bayar**: saat sesi mulai untuk PB yang dibayar sebelum main, atau 1, 3, atau 7 hari setelah sesi untuk PB yang dibayar setelah main. Tagihan yang baru dibuat setelah sesinya mulai dihitung sejak dibuat. Lewat batas, kartunya menulis "Telat 3 hari" dan berubah kuning, lalu merah setelah 7 hari. Tidak ada denda, dan member yang telat tetap bisa menjawab ikut sesi.
- **Kirim bukti transfer**: foto bukti dikirim, pengurus mengecek.
- **Batal ikut dan pengembalian**: di atas batas jam pembatalan, uang dikembalikan; lewat batas, member bisa mengajukan dengan alasan, lalu pengurus menyetujui, menolak, atau menandai sudah dikembalikan.
- Kartu PB berupa tiket: tanggal, jam, dan tempat sesi terdekat, atau "Jadwal belum keluar". Ajakannya (`clubActions`): "Bayar Rp30rb, telat 2 hari", lalu "Jawab n sesi", atau "n bukti menunggu dicek". Kalau tidak ada yang perlu dilakukan, tidak ada ajakan.
- Member tidak punya kontrol ubah; jadwal dan iuran diatur pengurus. Ada tombol "Tanya <pengurus>".

### 6.7 Perlengkapan (`/perlengkapan`, `/produk/:id`, `/toko/:id`)

- Kepala ringkas: judul, cari, pintasan saran satu baris, chip kategori berikon yang bisa digeser (raket, sepatu, senar, grip, kok, jasa, dan lainnya), lalu langsung produk. Produk pertama terlihat tanpa menggulir.
- **Urutan**: yang ada stoknya dulu, lalu dari toko yang terdekat, lalu nama produknya. Lokasinya sama dengan Cari PB, jadi cukup diisi sekali, dan bisa diganti dari "Terdekat dari …" di atas daftar. Lokasi belum diisi: urut nama, dan ada tautan "Urutkan dari yang terdekat". Toko tanpa titik di peta menyusul. Tidak ada filter jarak, supaya toko yang jauh tetap terlihat.
- Kartu produk menampilkan foto utama dan penanda "1/5", nama toko, lalu kota dan jaraknya ("Surabaya · 4,2 km"); tidak ada carousel otomatis.
- Pencarian mencocokkan nama produk, kategori, nama toko, kecamatan, dan kotanya.
- **Detail produk**: foto yang bisa digeser (1–5, tekan untuk layar penuh dan perbesar), label stok "Tersedia"/"Habis menurut toko" (stok diisi toko sendiri, jadi tidak diklaim pasti), harga, kartu toko (jam buka, kecamatan, kota, dan jaraknya), dan "Beli dan cek stok lewat WhatsApp toko".
- **Detail toko**: kepala biru malam dengan logo, nama, kecamatan, kota, dan jaraknya; alamat lengkap; "Tanya stok via WhatsApp"; Google Maps dan jam buka per hari.
- Hanya toko yang aktif (paket masih berlaku dan tidak diturunkan admin) yang tampil, dengan produk sebanyak batas paketnya (produk terlama dulu).

### 6.8 Saran perlengkapan (`/saran`)

Masalah: pemain baru tidak tahu spesifikasi yang cocok. Keputusan produk: **berbasis aturan, bukan AI**, dan alasan ditampilkan (hasil UAT: pemain percaya kalau alasannya jelas).
- Pertanyaan bernomor: level, gaya main, kategori yang dicari, ukuran sepatu, dengan pilihan "Belum tahu".
- Hasil: chip "Berdasarkan", kartu "Paling cocok" dengan skor "Cocok x dari y", lalu "Pilihan lain", saran senar dan tarikan, dan baris "Kenapa saran ini?" yang membuka penjelasan bernomor. Tiap saran menulis toko, kota, dan jaraknya, tetapi urutannya tetap dari yang paling cocok.
- Logika di `lib/features/gear/data/advisor.dart`; bisa diganti AI nanti tanpa mengubah layar.

### 6.9 Konten komunitas (`/artikel`, `/artikel/:id`)

Dua jenis artikel, ditulis admin:
- **Tips Legenda**: pesan atlet (misalnya Susy Susanti, Hendra Setiawan, Greysia Polii, Viktor Axelsen), nama atlet di judul, bisa berfoto.
- **Tahukah Kamu?**: fakta perlengkapan dan permainan, dengan gambar sampul dan daftar jenis bergambar (maksimal 8, bagian "Macam-macam"). Topik termasuk Aturan, Skor, Lapangan, dan topik perlengkapan.

Di Beranda berupa kartu yang digeser; "Lihat semua" membuka daftar dua kolom (satu kolom di layar sempit atau huruf besar). Halaman artikel punya kartu Sumber (dibuka di browser dalam app) dan kredit foto. Artikel perlengkapan punya tombol ke Perlengkapan. Semua isi ditulis dengan kata sendiri dan sumbernya dicek.

### 6.10 Info lomba (`/info-lomba`, `/info-lomba/:id`, `/info-lomba/promosi`, `/lombaku`)

- Daftar lomba yang tayang dan belum selesai, urut terdekat. Kartu: kotak tanggal limau, judul, kota · tempat, "Daftar sampai …" atau "Pendaftaran ditutup", teks kecil "Promosi" untuk lomba berbayar.
- Detail: tanggal, tempat, batas daftar, biaya, kategori, poster; tombol "Hubungi penyelenggara" (WhatsApp) dan "Daftar di situs penyelenggara" kalau ada tautan. Catatan bahwa YukBadmin tidak menerima pendaftaran.
- **Promosikan lomba** (siapa saja yang punya akun). Dari Beranda, Info lomba, dan Akun, semuanya lewat Lombaku:
  1. Isi formulir: nama lomba, penyelenggara, nama tempat, lokasi (cari tempat atau tempel link Google Maps), tanggal mulai, selesai, batas pendaftaran, kategori, biaya pendaftaran, WhatsApp penyelenggara, **poster wajib**.
  2. Status "Menunggu tinjauan" (belum ada tombol bayar).
  3. Admin menyetujui atau menolak dengan alasan. Yang ditolak bisa diperbaiki lalu diajukan ulang.
  4. Setelah disetujui, penyelenggara membayar **Rp25.000** dalam 7 hari, atau lewat batas dan kedaluwarsa.
  5. Setelah lunas, lomba tayang di Info lomba dan Beranda.
- **Kategori lomba** ditambah lewat lembar "Tambah kategori": pilih satu atau beberapa sekaligus (Tunggal putra sampai Ganda bebas, atau ketik sendiri di "Lainnya"), lalu isi rentang usia dan level kalau ada. Jadi satu lomba bisa punya "Ganda putra 17–35 tahun, level D–C" dan "Ganda bebas" tanpa batas. Usia dan levelnya tampil di bawah nama kategorinya di Info lomba.
- **Hapus lomba**: pembuatnya atau admin. Lomba yang selesai, batal, ditolak, atau diturunkan pindah ke "Riwayat" di Lombaku dan terhapus sendiri setelah 30 hari.
- Validasi contoh: "Isi nama lombanya.", "Pilih tanggal mulai.", "Tambahkan poster supaya tim bisa meninjau lombamu.", tanggal selesai tidak boleh sebelum mulai.
- **Lombaku** (Akun, mode Pemain dan Pengurus): status semua lomba yang pernah dipromosikan.
- Lomba yang belum dibayar atau diturunkan hanya bisa dibuka pembuatnya dan admin.

### 6.11 Akun (`/akun`)

- Hero dengan foto profil (tekan untuk kamera, galeri, atau hapus), nama, panel Level dan dropdown Mode.
- Aktivitas: PB-ku, Riwayat transaksi, Lombaku, PB tersimpan, Preferensi main, Tur aplikasi. Bantuan dibuka dari tombol tanya di kepala Akun.
- Privasi: "Profilku terlihat member lain".
- Tampilan: Sistem / Terang / Gelap.
- Cara masuk, pengingat verifikasi email.
- **Ganti mode**: tombol di panel atas Akun, hanya berisi peran yang sudah terdaftar. Setelah berganti, layarnya tetap di tab Akun milik mode itu. Kalau baru jadi pemain, tombolnya tidak tampil. Daftar PB atau toko lewat kartu "Punya PB sendiri?" dan "Punya toko perlengkapan?".
- **Notifikasi** (`/notifikasi`) dan **Riwayat transaksi** (`/riwayat`) dibuka dari lonceng dan Akun.
- **Hapus akun** (`/hapus-akun`), di bawah Keluar. Halamannya menulis dulu apa yang terjadi pada setiap PB:
  - PB miliknya pindah ke pengurus lain, lalu member tetap terlama, lalu member insidental terlama. Pemiliknya boleh memilih sendiri orangnya. Hanya yang punya akun yang bisa menerima.
  - Kalau tidak ada yang bisa menerima, PB itu ikut terhapus, dan itu ditulis di halamannya.
  - Di PB lain ia keluar sebagai member. Uang yang sudah masuk tetap di kas PB, tanpa namanya.
  - Profil, toko, lomba, PB tersimpan, dan fotonya terhapus.

---

## 7. Fitur pengurus PB (mode Kelola PB)

### 7.1 Daftarkan PB (`/daftar-pb`)

Tiga langkah dengan bilah progres, dan tombol "Buat sekarang" di langkah pertama untuk membuat PB dengan nilai awal lalu melengkapinya nanti.
- Isian: nama PB, logo, tahun berdiri, **Tempat main** (satu kolom: cari nama tempat atau tempel link Google Maps; nama, kecamatan, dan kota terisi otomatis), rentang level, pakai tes level, iuran per sesi dan isinya, pelatih (opsional), jumlah lapangan per sesi, kuota member, jadwal mingguan, WhatsApp, deskripsi, foto.
- **Kuota tiap sesi** terisi sendiri dari jumlah lapangan: 8 orang per lapangan. Keduanya bisa diganti di tiap sesi.
- **Kuota member di atas batas PB Gratis (35)** memunculkan "Pilih paket" di langkah terakhir. PB Gratis: kuotanya 35 dulu. PB Plus: kuotanya sesuai isian, dan halaman Paket PB langsung terbuka untuk membayarnya sesudah PB terdaftar.
- Langkah 3 menampilkan pratinjau kartu seperti di Cari PB, lalu ringkasan yang bisa ditekan untuk mengubah.
- Galat isian hilang sendiri saat diperbaiki.

### 7.2 Beranda pengurus (`/kelola/beranda`)

**Banyak PB (13 Desember 2026):** satu akun bisa mengurus beberapa PB, sebagai Pemilik atau Pengurus. Ketuk "Mode Pengurus · …" di kepala halaman (atau Akun → "Ganti PB") untuk berpindah atau "Daftarkan PB baru". Pilihan terakhir diingat, dan PB Plus berlaku per PB.

**Letak menu:** beranda hanya berisi ringkasan, sesi berikutnya, dan peringatan. Rekap kehadiran dan impor ada di tab Member; Laporan kas, Pembatalan, dan Sistem iuran di tab Iuran; Ganti PB, Profil PB, Pengurus PB, Paket PB, dan Lihat sebagai member di Akun.

Hero berbusur dengan nama PB dan panel angka; sorotan yang perlu ditindak (bukti transfer menunggu dicek, permintaan gabung, pengembalian, sesi hari ini); daftar permintaan gabung dengan Terima/Tolak; lonceng di kanan atas.

**Notifikasi pengurus** (`/kelola/notifikasi`): permintaan gabung, bukti transfer, pembatalan setelah bayar, iuran yang belum lunas dan PB Plus yang hampir berakhir (PB Plus), dan jawaban undangan pengurus. Permintaan gabung bisa diterima langsung dari kartunya. Angka di lonceng menghitung yang masih menunggu pengurus. Isinya hanya untuk PB yang sedang dibuka.

### 7.3 Member (`/kelola/member`, `/member/baru`, `/member/:id`)

- Daftar member dengan avatar, level, jenis (tetap atau insidental).
- Tambah member: nama, nomor WhatsApp (ganda ditolak), level, jenis, foto. Pengurus yang ikut main bisa tercatat sebagai member.
- Detail member: riwayat hadir dan iuran, ubah, hapus dengan konfirmasi.
- **Impor catatan** (`/impor`): tempel teks dari chat atau Sheets, atau foto catatan (dibaca Gemini). PB Gratis dapat 5 foto percobaan, sekali saja; PB Plus bebas, dijaga 100 foto per bulan. Jatah yang sama dipakai Catat dari foto di Iuran sesi, dan foto yang gagal dibaca tidak dihitung. Hasil diperiksa pengurus dalam daftar berkelompok dengan ikon peringatan sebelum disimpan; ada "Ulangi dari awal". Yang diambil hanya nama, nomor, level, dan jenisnya. Nominal dan "lunas" di catatan dilewati dan tidak ditampilkan, karena iuran dicatat di menu Iuran.

### 7.4 Jadwal (`/kelola/jadwal`)

- Kartu sesi dengan kotak tanggal: hari, tanggal, bulan, dan tahunnya ("KAM 31 DES 2026"), jumlah lapangan, dan kuotanya; sesi hari ini bergaris biru dan judulnya diawali "Hari ini"; "Konfirmasi member: x ikut · y tidak ikut".
- **Buat sesi** (lembar bawah): jenis (Latihan rutin, Sparing, Main bareng), tanggal, jam, **Ulangi** (tidak berulang, harian, mingguan, bulanan, tahunan, hari kerja, atau khusus) dengan batas "Sampai" paling jauh 1 tahun dan paling banyak 100 sesi, tempat, jumlah lapangan, kuota pemain (opsional), dan pelatih (opsional). Jumlah lapangan, kuota, dan pelatihnya terisi dari Profil PB. Mengganti jumlah lapangan ikut mengganti kuotanya (8 orang per lapangan) selama kuotanya belum diketik sendiri.
- **Sesi berulang** dibuat sebagai sesi satu per satu (penanda seri ada di id, tanpa kolom baru). Saat menghapus bisa memilih "Sesi ini saja" atau "Ini dan berikutnya" (yang sudah punya kehadiran atau iuran tidak ikut). Daftar mendatang dikelompokkan: Minggu ini, Minggu depan, Setelahnya.
- **Atur yang ikut** (`/sesi/:id/kehadiran`, sebelum hari sesinya): pengurus menekan nama untuk mengikutkan atau membatalkan member, baik yang punya akun maupun tidak. Yang punya akun langsung dikabari. Kalau kuotanya penuh, sisanya masuk daftar tunggu. Yang sudah membayar ditanya dulu sebelum dibatalkan.
- **Catat kehadiran** (halaman yang sama, mulai hari sesinya): yang ikut sudah ditandai hadir, tekan nama yang tidak datang, lalu "Simpan N hadir". Seluruh baris yang hadir berwarna limau dengan label "Hadir", jadi terlihat tanpa mencari centang kecil. Papan skor di atasnya menghitung hadir dan member.
- **Catat pemakaian** (`/sesi/:id/pemakaian`) dan **kirim tagihan** (`/sesi/:id/tagihan`) untuk sistem iuran per orang (per pemain atau per match 4 pemain, plus kok).

### 7.5 Iuran (`/kelola/iuran`, `/sesi/:id/iuran`, `/sesi/:id/pengingat`)

Keputusan produk: **iuran dicatat per sesi per orang**, nominal diisi pengurus. App hanya mencatat status dan membantu menagih; uang tetap ditransfer di luar app.
- **Sistem iuran** (`/kelola/sistem-iuran`): bayar sebelum main, setelah main dengan harga tetap, atau dihitung per orang (match + kok); batas bayar 1, 3, atau 7 hari untuk yang dibayar setelah main; batas jam pembatalan; dan sakelar **Harus bayar dulu** untuk yang dibayar sebelum main: member baru tercatat ikut setelah mengirim bukti.
- **Biaya pelatih** opsional per sesi. Nominalnya ditambahkan ke iuran tiap pemain sesi itu, atau "sudah termasuk iuran" kalau dikosongkan.
- **Catat dari foto** (`/sesi/:id/catat-iuran`): foto buku catatan (dibaca Gemini) atau teks dari grup dicocokkan dengan member, diperiksa pengurus, lalu dicatat lunas tunai, lunas transfer, atau belum bayar. Yang sudah lunas tidak diubah.
- **Iuran sesi**: tandai lunas (bisa dibatalkan lewat pesan "Batalkan"), "Bayar di muka" sebelum kehadiran dicatat, **Cek bukti** (Setujui jadi lunas, atau Tolak dengan alasan dan member bisa kirim ulang).
- **Pengeluaran** (`/sesi/:id/pengeluaran`): sewa lapangan, shuttlecock, pelatih, konsumsi, dan lainnya, masing-masing dengan nominal dan catatan. Di atasnya papan skor sisa kas sesi itu: iuran masuk dikurangi pengeluaran. Hanya pengurus yang melihatnya.
- **Ingatkan yang belum bayar**: PB Gratis lewat WhatsApp, satu per satu atau "Salin pesan", lengkap dengan nominal dan batas bayarnya. PB Plus lewat notifikasi app, langsung atau terjadwal; yang tidak punya akun tetap lewat WhatsApp. Ikon app yang berubah saat iuran telat juga hanya untuk PB Plus. Yang sudah mengirim bukti tidak ikut diingatkan.
- **Pembatalan** (`/kelola/pembatalan`): permintaan pengembalian dari member.

### 7.6 Pengaturan PB (dari Akun mode pengurus)

- **Profil PB** (`/kelola/profil`): semua isian pendaftaran, foto sampai 6 (foto pertama jadi sampul), cara bayar iuran, jumlah lapangan per sesi, isi iuran, dan pelatih. Kuota member di PB Gratis paling banyak 35. Juga bisa diubah langsung dari Detail PB.
- **Pengurus PB** (`/kelola/pengurus`): pemilik dan pengurus lain. Pemilik mengundang member yang punya akun lewat notifikasi app; orangnya menjawab Terima atau Tolak di Beranda, Akun, atau Notifikasi, dan pemilik mendapat kabar jawabannya. Undangan bisa dibatalkan, pengurus bisa dikeluarkan, dan pengurus undangan bisa berhenti sendiri. Pemilik bisa **menyerahkan PB** ke pengurus atau member lain tanpa menghapus akunnya. Pemilik barunya diminta mengisi nomor WhatsApp dan cara bayar sendiri.
- **Hapus PB**: hanya pemilik. PB langsung hilang dari Cari PB, lalu terhapus permanen setelah 7 hari. Selama itu bisa dibatalkan.
- **PB dinonaktifkan admin**: pengurus melihat alasannya dan bisa meminta tinjau ulang dari dalam app. Datanya tetap utuh.
- **Lihat sebagai member** (`/kelola/lihat-member`): mencoba sisi member PB sendiri.

### 7.7 Sinkron

Setiap perubahan dikirim per langkah ke server dengan status "Mengirim", "Tersimpan", atau "Tertunda" (offline), lalu diambil ulang saat app dibuka. Realtime membuat status gabung, kehadiran, iuran, dan pengeluaran berubah di HP lain tanpa membuka ulang halaman. Kalau sambungannya ditolak server, app menyambung lagi sendiri dan membaca ulang yang terlewat.

Supaya ringan di HP lama dan hemat kuota:
- App yang ditinggal kurang dari semenit hanya memuat ulang data PB dan permintaan gabung, bukan semuanya.
- Perubahan pengurus yang beruntun digabung: data PB dimuat ulang dan ditulis ke HP sekali saja setelah berhenti mengetuk.
- Yang dimuat ulang hanya sesi yang berubah, bukan seluruh riwayat PB. Perubahan di PB lain tidak memuat apa pun.
- Perubahan sejenis dikirim sekaligus: kehadiran 27 orang berikut tagihannya cukup tiga kiriman. Kalau satu baris ditolak, sisanya dikirim satu per satu supaya tetap masuk.
- Foto PB, produk, dan profil disimpan di HP selama 30 hari (paling banyak 50 MB). Bukti transfer tidak disimpan.
- Daftar PB terakhir disimpan di HP. Saat app dibuka lagi, Jadwalmu dan Cari PB langsung terisi selagi yang baru diunduh.

### 7.8 Laporan PB Plus

- **Laporan kas** (`/kelola/laporan-kas`): papan skor paling atas berisi sisa kas bulan yang dipilih, uang masuk, uang keluar, yang belum masuk, dan perkiraan akhir bulannya. Di bawahnya grafik masuk dan keluar per bulan. Batang bergaris putus-putus adalah perkiraan sampai dua bulan ke depan. Menekan satu bulan membuka rinciannya: pengeluaran per jenis, siapa yang belum bayar, dan tiap sesi.
- **Rekap kehadiran** (`/kelola/rekap-kehadiran`): rata-rata yang hadir, sesi paling ramai, grafik tiap sesi beserta perkiraan sesi berikutnya, siapa yang mulai jarang datang, dan persentase tiap member dalam 90 hari terakhir.
- **Cara menghitung perkiraan**: rata-rata per sesi dalam 90 hari terakhir dikali jumlah sesi yang sudah dijadwalkan. Baru muncul setelah 3 sesi tercatat, dan cara hitungnya ditulis di halamannya.
- **Salin** membuat tabel yang bisa ditempel di Google Sheets atau Excel. **Ekspor Excel** membuat berkas `.xlsx` berisi beberapa lembar, lalu membuka lembar bagikan HP. Laporan kas: per bulan, per sesi, iuran tiap member, yang belum bayar, pengeluaran, dan perkiraannya. Rekap kehadiran: per member, per sesi, dan daftar hadirnya.

---

## 8. Fitur toko partner (mode Toko)

### 8.1 Mengajukan kerja sama (`/daftar-toko`)

- Akun → "Punya toko perlengkapan?" membuka formulir dengan tombol "Ajukan kerja sama". Tidak ada kode undangan lagi.
- Isian: nama toko, alamat lengkap, lokasi di peta (dari sini jarak yang dilihat pemain dihitung), WhatsApp, jam buka per hari, deskripsi, logo, sampul.
- Status awal "Menunggu tinjauan". Pemilik sudah bisa mengisi produk, tetapi produk belum tampil ke pemain.

### 8.2 Produk (`/toko-saya/produk`, `/toko-saya/produk/baru`, `/toko-saya/produk/:id`)

- Daftar produk dengan kolom cari, sakelar Tersedia atau Habis di tiap baris, dan 10 produk per halaman. Di atasnya jumlah produk yang tampil dan batas paketnya, dengan tautan "Lihat paket".
- Produk habis yang ditunggu orang menulis jumlahnya, misalnya "2 orang menunggu".
- Pengingat masa coba muncul di sini saat sisa 7 hari atau kurang.
- Formulir produk: nama, kategori, harga (titik ribuan otomatis), stok, deskripsi, 1–5 foto (`PhotoStrip`, tekan foto lain untuk menjadikannya "Utama"), spesifikasi raket (berat, keseimbangan, kelenturan) atau senar. Hapus produk dengan konfirmasi.
- Kalau batas paket sudah tercapai, "Tambah" menampilkan pesan, dan server juga menolak.
- Status sinkron "Mengirim…/Tertunda" tampil di bawah.

### 8.3 Profil toko (`/toko-saya/profil`)

Sama dengan isian pendaftaran, tombol "Lihat" membuka tampilan toko seperti dilihat pemain.

### 8.4 Paket toko (`/toko-saya/paket`)

Masalah: toko perlu satu tempat untuk melihat paketnya, membayar penawaran, dan meminta paket lain, tanpa memilih harga sendiri (harga disepakati lewat penawaran admin).

**Harga paket** (per bulan, server menentukan harga di `admin_send_offer`):

| Paket | Harga | Produk tampil | Statistik pengunjung |
|---|---|---|---|
| Basic | Rp29.000 | 5 | Dilihat, dibuka, tekan WhatsApp |
| Plus | Rp49.000 | 25 | Ditambah produk teratas, grafik per minggu, asal pengunjung |
| Pro | Rp99.000 | 50 | Ditambah nama peminat yang mengizinkan |
| Kesepakatan khusus | diisi admin | diisi admin |

Catatan servis raket: 10 per bulan di Basic dan Plus, tanpa batas di Pro. Riwayat pelanggan, catatan pembelian, dan Tunggu stok hanya di Pro.

Lama 1, 3, atau 6 bulan; potongan dan catatan opsional; total = harga × lama − potongan. Total Rp0 langsung mengaktifkan toko.

**Masa coba 30 hari**: penawaran Plus 1 bulan dengan potongan penuh. Masa coba hanya sampai Plus. Penawaran Rp0 kesepakatan khusus bukan masa coba.

**Isi halaman:**
1. Pengingat masa coba (kalau sisa ≤ 7 hari).
2. Nama paket yang berlaku, dengan tanda "Masa coba" kalau berlaku.
3. Kartu status (`ShopSubscriptionCard`), salah satu dari:
   - Pengajuan sedang ditinjau. Kalau belum ada penawaran sama sekali, tampil keadaan kosong "Belum ada penawaran. Tim YukBadmin akan menghubungimu lewat WhatsApp."
   - Penawaran kerja sama: rincian (paket, harga, lama, potongan, batas produk, total, catatan tim), "Bayar sebelum …", tombol **Bayar Rp…** dan **Tolak penawaran** (dengan konfirmasi; pengajuan kembali ke admin).
   - Setelah membuka Midtrans: "Cek status" dan "Buka lagi halaman bayar".
   - Kerja sama aktif: "Berlaku sampai … · x dari N produk tampil di Perlengkapan". Produk di atas batas tetap tersimpan tetapi tidak tampil.
   - Masa kerja sama berakhir, penawaran kedaluwarsa (lewat 7 hari), pengajuan ditolak (dengan alasan dan "Ajukan ulang"), atau toko diturunkan (dengan tombol ke Bantuan).
4. **Minta ganti paket** (lihat 8.5).
5. Kalau data toko belum termuat: "Data toko belum termuat" dengan "Coba lagi".

Baris "Paket toko" di Akun dan tab Produk memakai ringkasan yang sama: "Belum aktif", "Penawaran menunggu dibayar", "Pengajuan ditolak, ajukan ulang", "Masa kerja sama berakhir", "Plus · Masa coba", atau "Plus · sampai 2 Jan".

**Pengingat masa coba**: "Masa coba Plus berakhir 2 Jan" dengan penjelasan dan tautan "Lihat paket" (tidak tampil di halaman Paket sendiri). Bisa ditutup; tetap tertutup setelah app dibuka ulang dalam masa coba yang sama, dan muncul lagi di masa coba berikutnya (tanggal berakhir lain). Disimpan per akun.

### 8.5 Minta ganti paket

1. Toko menekan **"Minta ganti paket"** (tertulis "Minta paket" kalau belum punya paket) di halaman Paket (tersedia untuk semua toko kecuali yang ditolak atau diturunkan).
2. Lembar berisi pilihan Basic, Plus, Pro dengan harga dan batas produk (paket yang sedang berlaku tidak bisa dipilih) dan kolom "Catatan untuk tim (opsional)", maksimal 300 karakter.
3. "Kirim permintaan" tanpa memilih paket menampilkan "Pilih paket yang kamu inginkan."
4. Setelah terkirim: kartu "Permintaan ganti ke Plus terkirim. Tim YukBadmin akan menghubungimu." dengan catatan dan tombol "Batalkan permintaan" (dengan konfirmasi). Satu toko hanya punya satu permintaan pada satu waktu.
5. Admin mendapat notifikasi HP "Toko minta ganti paket" ("<nama toko> ingin ganti ke <paket>."), melihat tanda "Minta ganti paket" di daftar toko, dan kotak "Minta ganti ke <paket>" beserta tanggal dan catatan di detail toko.
6. Admin menekan Kirim penawaran; paket yang diminta sudah terpilih. Begitu penawaran terkirim, permintaan otomatis selesai. Permintaan juga dikosongkan kalau pengajuan ditolak.

### 8.6 Statistik toko (`/toko-saya/statistik`)

- **Semua paket**: berapa kali produk tampil, dibuka, dan WhatsApp-nya ditekan dalam 30 hari terakhir.
- **Paket Plus dan Pro**: grafik per minggu dengan perkiraan akhir minggu ini dan minggu depan, tabel semua minggu, produk yang paling sering dibuka, dan dari halaman mana produknya dibuka. Menekan satu minggu menampilkan angkanya dan bandingannya dengan minggu sebelumnya.
- **Perkiraannya** rata-rata sampai empat minggu penuh terakhir, dan baru muncul setelah ada dua minggu penuh.

### 8.7 Pelanggan (`/toko-saya/pelanggan`)

Masalah: toko mencatat raket yang dipasangi senar di buku, lalu lupa mengabari atau lupa siapa yang sudah waktunya ganti.

- **Servis**: catat raket masuk (nama, WhatsApp, raket, senar, tarikan, harga, catatan, janji jadi). Tahapnya Dikerjakan, Jadi, Dikabari, Diambil. "Kabari lewat WhatsApp" membuka pesan yang sudah terisi dan bisa diubah dulu.
- **Waktunya ganti**: senar yang sudah 3 bulan, atau sesuai setelan pelanggannya. Yang tinggal 14 hari tampil sebagai "sebentar lagi". Hanya untuk pelanggan yang mengizinkan tawaran.
- **Tunggu stok** (Pro): siapa yang menunggu barang dan ukuran apa. Saat produknya dinyalakan lagi, orangnya tinggal dikabari. Yang sudah dikabari hilang dari daftar setelah 7 hari.
- **Halaman pelanggan** (Pro): senar yang biasa dipakai, riwayat, pembelian, dan setelan pengingat. Toko yang turun dari Pro tetap bisa membaca catatan lamanya.
- **Izin dipisah**: kabar raket jadi dan kabar stok selalu boleh dikirim, tawaran hanya untuk yang mengizinkan.
- **Jatah** dihitung saat dicatat. Menghapus catatan tidak mengembalikannya.
- **Privasi**: nama dan nomor pelanggan hanya bisa dibaca pemilik tokonya, admin pun tidak. Semuanya ikut terhapus saat tokonya dihapus.
- Angka merah di tab menghitung raket yang sudah jadi dan orang yang barangnya sudah ada, selama belum dikabari.

---

## 9. Fitur admin (mode Admin)

### 9.1 Konten (`/admin/konten`)

Tulis, ubah, turunkan (dengan konfirmasi), tayangkan lagi, dan hapus artikel Tips Legenda dan Tahukah Kamu?. Isian: jenis, topik, judul, ringkasan, isi, foto atau sampul, daftar poin atau jenis (maksimal 8; jenis di Tahukah Kamu? wajib bergambar dari galeri atau foto sendiri, poin Tips Legenda boleh kosong), sumber (nama dan tautan https wajib berpasangan), kredit foto. **Pratinjau** menampilkan kartu di Beranda dan halaman bacanya sebelum ditayangkan.

### 9.2 Lomba (`/admin/lomba`)

Segmen Tinjau, Tayang, Bayar, dan Lainnya. Tinjau berisi antrean pengajuan: Setujui atau Tolak dengan alasan. "Tambah" untuk lomba gratis yang langsung tayang (tanpa label Promosi). Ubah, turunkan, tayangkan lagi.

### 9.3 Toko (`/admin/toko`, `/admin/toko/:id`)

- Segmen Pengajuan / Aktif / Lainnya. Subjudul tiap baris menunjukkan status ("Perlu ditinjau", "Penawaran terkirim", "Aktif sampai … · N produk", "Masa kerja sama berakhir", "Ditolak") dan "Minta ganti paket" kalau ada permintaan. Toko yang paketnya hampir habis atau minta ditinjau ulang naik ke atas, dan ikut dihitung di angka tab.
- Detail toko: data toko, produk, kotak permintaan ganti paket, **Chat via WhatsApp**, **Kirim penawaran** (atau "Kirim penawaran perpanjangan" untuk toko aktif), **Tolak pengajuan** dengan alasan, riwayat penawaran.
- **Lembar Kirim penawaran**: pintasan "Masa coba 30 hari", pilihan paket, harga dan batas untuk Khusus (wajib diisi), lama, potongan (tidak boleh lebih dari total), catatan, pratinjau total ("Gratis" kalau 0).

### 9.4 PB (`/admin/pb`, `/admin/pb/:id`)

Daftar semua PB dengan laporan dari pemain. Titik biru menandai yang belum pernah dilihat. Admin bisa menonaktifkan PB dengan alasan, mengaktifkannya lagi, dan menjawab permintaan tinjau ulang. Admin tidak bisa menghapus PB.

### 9.5 Ringkasan dan Riwayat pembayaran (Akun admin, `/admin/pembayaran`)

Kartu "Ringkasan <bulan>": pemasukan bulan ini (promosi lomba dan paket toko), rincian per jenis, jumlah toko tampil, lomba tayang, dan lomba menunggu bayar. Riwayat pembayaran berisi semua pembayaran dengan nominal dan status (Lunas, Menunggu, Gagal, Kedaluwarsa). Pembayaran mode lokal diberi label "demo".

---

## 10. Notifikasi

- **Di app (pengurus)**: halaman Notifikasi sendiri di mode Pengurus, lihat 7.2.
- **Di app (pemain)**: halaman Notifikasi dan lonceng di Beranda (status gabung, ajakan jadi pengurus, iuran, bukti, pengembalian, masuk dari daftar tunggu, dan lainnya). Nama PB jadi kepala kartunya, dan notifikasi beruntun dari PB yang sama digabung dalam satu kartu yang bisa dibuka.
- **Notifikasi HP** (`flutter_local_notifications`): dibuat di HP dari data yang tersinkron. Setiap notifikasi punya kunci supaya tidak dikirim dua kali; saat pertama dicek, yang sudah ada tidak dikirim sekaligus. Menekan notifikasi membuka halaman Notifikasi. Iuran sesi mendatang yang belum dibayar hanya tampil di halaman Notifikasi; HP baru diberi tahu setelah sesinya mulai.
- **Untuk admin**: notifikasi permintaan ganti paket toko.
- **Dari server** (Android, Firebase Cloud Messaging): untuk pemain, pengingat iuran (PB Plus), uang yang kurang, jawaban permintaan gabung, dan diikutkan ke sesi. Untuk pengurus, permintaan gabung, bukti transfer, dan pembatalan setelah bayar. Juga ajakan jadi pengurus dan jawabannya, dan kabar untuk pemilik baru sebuah PB. Masuk ke HP walau app tertutup. HP didaftarkan setelah masuk dan diputus saat keluar; izin diminta begitu akun punya PB. Cara memasang dan mengecek ada di `docs/SUPABASE.md`.
- **Batasan**: selain yang dari server, notifikasi HP hanya muncul saat app terbuka, dan yang terlewat muncul begitu app dibuka lagi. Di iPhone semuanya masih begitu. App yang dihentikan paksa lewat Setelan, atau HP dengan penghemat baterai ketat, bisa tidak menerima.

---

## 11. Model bisnis dan pembayaran

Rincian lengkap ada di dokumen model bisnis ("Model Bisnis YukBadmin: Freemium PB dan Paket Toko"). Yang sudah ada di app:

| Sumber | Harga | Status di app |
|---|---|---|
| Paket toko | Basic Rp29.000, Plus Rp49.000, Pro Rp99.000 per bulan; masa coba 30 hari sampai Plus | Sudah |
| Promosi lomba | Rp25.000 per lomba | Sudah |
| PB Plus (PB Gratis: 35 member aktif, 1 pengurus, dan 5 foto catatan percobaan) | Rp49.000 per bulan atau Rp490.000 per tahun | Sudah |

**Alur bayar (Midtrans Snap Sandbox):**
1. App memanggil Edge Function `buat-pembayaran` (jenis `promosi_lomba`, `penawaran_toko`, atau `langganan_toko` versi lama). Server menghitung harga, bukan app.
2. App membuka halaman Midtrans.
3. Midtrans memanggil `notifikasi-midtrans`, yang menandai lunas lewat `mark_payment_paid` lalu mengaktifkan lomba atau toko.
4. Di app, "Cek status" memanggil `cek-pembayaran` untuk memastikan.

**Aturan cara bayar per platform** (`lib/features/payment/purchase_channel.dart`):
- Selama tugas kuliah, Android dan iOS sama-sama bayar lewat Midtrans di app.
- Sakelar `--dart-define=APP_STORE_RELEASE=true` (untuk build App Store) membuat iOS hanya menampilkan status untuk barang digital: tombol Bayar, "Buka lagi halaman bayar", dan "Bayar sebelum …" hilang, tanpa teks yang mengarahkan ke tempat bayar lain (App Review Guidelines 3.1.1). Cek status dan Tolak tetap ada.
- Iuran sesi main (kalau nanti dibayar di app) termasuk layanan dunia nyata dan boleh memakai Midtrans di iOS (3.1.5).
- Layar tidak memeriksa platform sendiri; selalu lewat `purchaseChannelProvider`.
- Di Indonesia, putusan KPPU mewajibkan Google membuka pilihan penagihan di luar Play Billing, jadi Android aman memakai Midtrans.

---

## 12. Server (Supabase)

- **Tabel utama**: `profiles`, `pbs` beserta jadwal, member, sesi (`session_events`), `rsvps` (termasuk status tunggu dan kuota), `attendance`, `dues`, `session_expenses`, bukti transfer, `join_requests`, pengurus, `shops`, `products`, `shop_offers`, `articles`, `competitions`, `payments`, `admins`.
- **Keamanan**: Row Level Security per peran di semua tabel. Pemilik toko tidak bisa mengubah status, batas produk, masa langganan, atau kolom permintaan ganti paket sendiri (trigger `shops_guard_update`); penyelenggara tidak bisa menayangkan lombanya sendiri. Fungsi penting memakai `security definer` dengan `search_path` kosong.
- **Fungsi penting**: `delete_my_account`, `transfer_pb`, `is_admin`, `apply_partner`, `admin_send_offer`, `admin_reject_shop`, `decline_offer`, `activate_offer`, `request_plan_change`, `mark_payment_paid`.
- **Storage**: `pb-media`, `toko-media`, `profil-media`, `lomba-media`, `artikel-media`.
- **Edge Functions**: `baca-catatan` (Gemini), `buat-pembayaran`, `cek-pembayaran`, `notifikasi-midtrans`, `kirim-notifikasi` (Firebase). Secret `GEMINI_API_KEY`, `MIDTRANS_SERVER_KEY`, dan `FIREBASE_SERVICE_ACCOUNT` hanya di Supabase.
- **Realtime**: `lib/app/realtime_sync.dart` mendengarkan `join_requests`, `members`, `session_events`, `rsvps`, `attendance`, `dues`, `competitions`, `shops`, `payments`, `articles`. Perubahan beruntun digabung dengan jeda 400 ms, lalu hanya sesi yang disebut kabarnya yang dibaca ulang. Kabar baris yang dihapus sampai ke semua HP, jadi yang bukan urusan akun itu diabaikan.
- **Migrasi** di `supabase/migrations/`, dijalankan berurutan di SQL Editor oleh Hanzelius. Terakhir: lima file revisi UAT, `20261230100000_kabar_pengurus.sql` sampai `20261230140000_kategori_lomba.sql`, dijalankan sebelum membagikan APK yang memuatnya. Yang sebelumnya sudah dijalankan di server.
- **Pop up akun Google (Android)**: isi `GOOGLE_WEB_CLIENT_ID` di `env/dev.json` dengan client ID jenis Web, lalu buat OAuth client jenis Android di Google Cloud (package `com.oheb.yukbadmin` dan SHA-1 kunci di laptop yang membuat APK). Tanpa itu, login Google tetap lewat browser. iOS masih lewat browser.
- **Auth**: Google (OAuth consent masih "Testing", test user ditambahkan manual) dan email. Redirect `com.oheb.yukbadmin://login-callback`.
- Detail setup: `docs/SUPABASE.md`.

---

## 13. Data contoh dan mode lokal

- Akun contoh `bryan@contoh.id` (kata sandi di `local_accounts.dart`), jadi member PB contoh "PB Smash Surabaya".
- PB, toko, produk, artikel, dan lomba contoh ada di repository seed. Jangan jalankan `seed.sql` ke server (data contoh di server sudah dihapus).
- Cache lokal per akun memakai `shared_preferences`, dengan kunci di `CacheKeys` (`lib/core/data/local_store.dart`). Cache rusak diabaikan supaya app tetap terbuka.

---

## 14. Desain

Acuan lengkap di `docs/DESIGN.md`, terutama §0 (desain 2 Januari 2027).

- **Arah**: sporty dan hidup, tetap jelas. iPhone mengikuti Apple HIG, Android mengikuti Material 3.
- **Warna** hanya dari `lib/app/theme.dart`, terang dan gelap:
  - latar hampir putih `#FCFCFA`, kartu putih bertepi tipis;
  - biru malam untuk kepala layar, limau `#D5E88A` untuk satu tombol utama;
  - biru `#1C4570` untuk tindakan di dalam isi;
  - kuning untuk iuran, jatah, dan pengingat; merah untuk galat dan hapus; hijau untuk yang beres.

  Dilarang: ungu, gradasi warna-warni, kode warna langsung di layar.
- **Huruf**: Bricolage Grotesque (judul), Plus Jakarta Sans (isi), Barlow Condensed (angka papan skor); semua tegak.
- **Bentuk**: radius 8, 12, 16, dan 22 untuk lembar; area tekan minimal 44 di iPhone dan 48 di Android; tepi gelap hanya untuk yang perlu ditindak.
- **Pola per jenis layar** dan komponennya ada di `docs/DESIGN.md` §0.
- **Komponen bersama** di `lib/core/widgets/yb_widgets.dart`, `yb_brand.dart`, dan `lib/features/manage/pages/manage_widgets.dart` (`LabeledField`, `FieldLabel`, `BottomActionBar`, `confirmDestructive`, `openWhatsApp`, dan lainnya). Nilai dulu apakah cocok dengan isi halamannya; kalau tidak, buat bentuk baru (`docs/DESIGN.md` §5c).
- **Teks**: Bahasa Indonesia yang wajar, sapaan "kamu", kata "tekan" untuk interaksi, tombol kata kerja + benda, pesan galat menyebut cara memperbaiki. Tidak mengarang nomor, ulasan, atau jumlah.
- **Aksesibilitas**: tombol ikon punya tooltip, judul seksi ditandai header, hormati "kurangi gerak", lolos layar 320 × 640 dengan skala teks 1,3 (`test/small_screen_test.dart`), dan tidak ada isi di balik tombol HP (`test/nav_area_test.dart`).

## 15. Aturan kerja untuk pengembang

- Baca dokumen ini sebelum mengubah apa pun.
- Setiap layar baru butuh keadaan kosong, keadaan galat, validasi isian dengan pesan yang menjelaskan cara memperbaiki, konfirmasi untuk tindakan yang menghapus data, dan tes layar kecil (320 × 640, teks 1,3).
- App harus lancar di HP lama. Aturannya di `docs/DESIGN.md` §6a, dijaga `test/light_phone_test.dart` dan `test/data_loading_test.dart`.
- Tambah tes untuk logika dan alur baru. Dalam tes widget, panggil `pumpAndSettle()` setelah setiap `tap` atau `ensureVisible` sebelum `enterText`, dan gulir dulu sebelum mencari teks di `ListView`.
- Selesai berarti `flutter analyze` "No issues found!" dan `flutter test` lolos semua.
- SQL ditulis sebagai file migrasi dan dijalankan Hanzelius; Edge Function di-deploy Hanzelius (lewat dashboard atau `npx supabase functions deploy <nama>`).
- Jangan commit atau push tanpa diminta.
- Jangan commit `env/dev.json`.
- Gambar harus berlisensi bebas dan diberi kredit.

## 16. Batasan dan pekerjaan berikutnya

**Batasan yang diketahui:**
- Notifikasi dari server baru ada di Android.
- Perkiraan di laporan dan statistik memakai rata-rata sederhana, jadi tidak membaca musim atau hari libur.
- Pemilih tanggal masih bawaan Material berbahasa Inggris.
- Ubin peta OpenStreetMap punya batas pemakaian; untuk rilis publik perlu penyedia dengan kunci sendiri.
- OAuth Google masih "Testing"; untuk rilis App Store perlu dicek apakah "Sign in with Apple" wajib (aturan 4.8).
- Gemini tingkat gratis memakai isi foto untuk meningkatkan produknya; aktifkan billing sebelum dipakai pengguna sungguhan.
- Lupa kata sandi belum jalan penuh.

**Belum dikerjakan:**
- Kerja sama toko dan PB ("Toko mitra PB"): aturannya masih menunggu keputusan tim.
- Uji Midtrans Sandbox untuk penawaran toko dari HP, dan uji alur Paket toko di simulator iOS dan Android (termasuk sakelar rilis App Store).
- Temuan kecil Paket toko:
  - semua penawaran Rp0 Basic/Plus/Pro dianggap masa coba;
  - teks pengingat masih "Pilih paket";
  - pesan admin setelah mengirim masa coba masih "bisa membayarnya dalam 7 hari";
  - tanggal permintaan dari server belum diubah ke waktu lokal;
  - halaman Paket belum punya keadaan memuat;
  - tes layar kecil untuk pengingat dan kartu permintaan belum ada.
- Pembaruan Figma "Final Design V5" untuk komponen dan layar terbaru.
