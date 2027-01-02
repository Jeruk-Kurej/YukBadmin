# YukBadmin: status dan konteks project

Terakhir diperbarui: 2 Januari 2027, oleh Hanzelius. Sebelumnya oleh Bryan.

## Pembaruan 2 Januari 2027: desain baru di semua layar

Semua layar pemain, pengurus, toko, dan admin mengikuti desain terkunci. Aturannya di `docs/DESIGN.md` §0.

**Yang baru, bukan cuma tampilan**

- **Siapa yang ikut** terlihat di sesi: foto dan nama member yang profilnya terbuka.
- **Satu halaman Sesi** untuk pengurus: yang ikut, kehadiran, iuran, pengeluaran, dan hapus sesi.
- **Tab Pelanggan di mode Toko**: catatan servis raket (Dikerjakan, Jadi, Dikabari, Diambil), Waktunya ganti, dan Tunggu stok. Kabarnya dikirim lewat WhatsApp dengan pesan yang sudah terisi dan bisa diubah.
- **Batas paket toko**: produk tampil 5, 25, dan 50. Catatan servis 10 per bulan di Basic dan Plus, bebas di Pro. Riwayat pelanggan, pembelian, dan Tunggu stok hanya di Pro.
- **Admin**: titik biru untuk yang belum dilihat, toko yang paketnya hampir habis atau minta ditinjau ulang masuk antrean, dan pratinjau artikel sebelum tayang (kartu dan halaman baca).

**Belum dijalankan di server**

- `20270102090000_siapa_yang_ikut.sql`. Sebelum itu app hanya menampilkan jumlah yang ikut.
- `20270102100000_pelanggan_toko.sql`. Sebelum itu tab Pelanggan belum bisa menyimpan, dan batas produk di server masih yang lama.

Cara dan isinya di `docs/SUPABASE.md`.

**Hasil:** 2.027 tes lolos dan `flutter analyze` bersih. Semua layar sudah dibandingkan dengan desainnya, termasuk mode gelap dan HP kecil berhuruf besar. Di simulator iPhone 17 (mode demo) baru dicoba Beranda, Akun, mode Pengurus, dan tab Pelanggan. Belum dicoba di HP sungguhan.

## Pembaruan 31 Desember 2026: revisi dari UAT pengurus PB

Dari hasil UAT seorang pengurus PB dan catatan Hanzelius. Kebanyakan di mode Pengurus.

**Gabung, notifikasi, dan lokasi**

- **Status gabung langsung berubah** begitu dijawab pengurus. Dulu bisa tetap "menunggu" sampai pemain masuk ulang, karena sambungan realtime yang ditolak server tidak pernah dicoba lagi.
- **Pengurus punya lonceng dan halaman Notifikasi**, sama seperti pemain: permintaan gabung, bukti transfer, pembatalan setelah bayar, dan lainnya. Dulu tempatnya berisi tanda tanya untuk tur, yang sekarang dibuka dari Akun.
- **Notifikasi HP** untuk pengurus saat ada yang minta gabung, mengirim bukti, atau batal setelah bayar. Pemain dikabari saat permintaannya dijawab dan saat diikutkan ke sesi.
- **Mencari tempat main** lebih mudah ketemu. "GOR Amerta" dulu kosong karena di OpenStreetMap namanya "Gedung Amerta".

**Sesi dan kehadiran**

- **Jumlah lapangan** bawaan diisi di Profil PB, muncul di tiap sesi baru, dan bisa diganti per sesi. Kuotanya ikut terisi, 8 orang per lapangan, dan tetap bisa diubah.
- **Pengurus bisa mengikutkan member** ke sesi, termasuk yang tidak punya akun.
- **Tanda ikut dan hadir** lebih jelas: seluruh barisnya berwarna.
- **Kotak tanggal** di Jadwal menulis bulan dan tahunnya. Kalimat lain yang menyebut tanggal sesi juga menulis tahun.

**Uang**

- **Isi iuran** (sewa lapangan, shuttlecock) dan **biaya pelatih** per sesi bisa diisi, dan tampil di halaman PB. Keduanya opsional.
- **Pengeluaran per sesi**, dengan sisa kasnya paling atas.
- **Harus bayar dulu** jadi pilihan di Sistem iuran: member baru tercatat ikut setelah mengirim bukti.
- **Laporan kas dan Rekap kehadiran** punya angka besar di atas, grafik, perkiraan, dan rincian. Bisa disalin atau diekspor ke Excel.
- **Pengingat lewat app dan ikon yang berubah** hanya untuk PB Plus. PB Gratis mengingatkan lewat WhatsApp.
- **Daftarkan PB** menawarkan paket kalau kuotanya di atas 35.

**Lainnya**

- **Statistik toko** punya grafik mingguan, perkiraan, dan tabelnya.
- **Kategori lomba** bisa punya rentang usia dan level sendiri.
- **Impor catatan** tidak lagi menampilkan nominal dan status lunas yang memang tidak dicatat.
- **Dibetulkan juga:** halaman PB Plus sekarang ikut diperiksa tes layar kecil, beberapa nama panjang yang patah di sana sudah rapi, dan ekor huruf "p" dan "g" di angka besar tidak terpotong lagi.

**Server:** jalankan lima file di `supabase/migrations/`, dari `20261230100000_kabar_pengurus.sql` sampai `20261230140000_kategori_lomba.sql`, sebelum membagikan APK yang baru. Urutan dan isinya di `docs/SUPABASE.md`.

**Hasil:** 1.940 tes lolos dan `flutter analyze` bersih. SQL-nya sudah diuji di Postgres sementara, juga dengan dijalankan dua kali. Tampilannya sudah dilihat di mode terang, gelap, dan HP kecil dengan huruf besar. Di emulator Android sudah dicoba:

- sebagai pengurus dengan data contoh: Notifikasi, buat sesi dengan lapangan dan pelatih, mengikutkan member, catat pengeluaran, Laporan kas, Rekap kehadiran, Ekspor Excel, dan kategori lomba;
- sebagai tamu dengan data server yang belum menjalankan SQL ini: mencari "GOR Amerta", Cari PB, dan Perlengkapan beserta jaraknya.

Belum dicoba: notifikasi HP pengurus dan status gabung langsung dengan dua akun di server, HP sungguhan, dan iPhone.

## Pembaruan 30 Desember 2026: toko terdekat dulu

Dari pertanyaan Hanzelius: urutan terdekat di Cari PB dipakai juga untuk toko.

- **Perlengkapan urut dari toko yang terdekat.** Yang stoknya habis tetap di belakang. Dulu urut nama produk. Kartunya menulis kota dan jaraknya, misalnya "Surabaya · 4,2 km".
- **Lokasinya cukup diisi sekali**, sama dengan Cari PB. Kalau belum diisi, ada tautan "Urutkan dari yang terdekat".
- **Halaman toko, detail produk, dan hasil saran** juga menulis kota dan jaraknya. Di detail produk, alamat yang panjang diganti kecamatan dan kotanya. Alamat lengkapnya tetap ada di halaman toko.
- **Toko yang jauh tidak disembunyikan**, dan belum ada filter jarak karena tokonya masih sedikit.
- **Titik toko disimpan di server.** Dulu yang tersimpan hanya link Google Maps, dan link pendek tidak memuat titiknya. Toko tanpa titik tetap tampil, tanpa jarak.
- **Dibetulkan juga:** Statistik Pengunjung toko tidak menghitung produk yang baru terlihat setelah pemain mencari, memilih kategori, atau urutannya berubah. Jadi angka "dilihat" sebelumnya terlalu rendah.
- **Huruf HP yang sangat besar:** nama kota di kartu produk turun baris per kata, tidak patah di tengah. Tes jelajah semua halaman kini memakai lokasi pemain, jadi jaraknya ikut diperiksa di semua ukuran layar.
- **Server:** jalankan `supabase/migrations/20261230090000_titik_toko.sql` sebelum membagikan APK yang baru. Penjelasannya di `docs/SUPABASE.md`.
- **Hasil:** 1.725 tes lolos dan `flutter analyze` bersih. Tampilannya sudah dilihat di mode terang, gelap, dan HP kecil dengan huruf besar. SQL-nya sudah diuji di Postgres sementara, juga dengan dijalankan dua kali. APK-nya sudah dicoba di emulator Android sebagai tamu dengan data server yang belum menjalankan SQL ini: toko tetap tampil, tanpa jarak. Belum dicoba: jarak toko dengan data server, HP sungguhan, dan iPhone.

## Pembaruan 30 Desember 2026 (malam): untuk semua kota, PB terdekat dulu

Dari permintaan Hanzelius: app tidak boleh khusus Surabaya, termasuk urutannya, dan lokasi dipilih seperti di Google Maps.

- **Cari PB urut dari yang terdekat**, di kota mana pun, dan kartunya menulis jaraknya. Dulu ada daftar tetap lima wilayah Surabaya, dan pemain di luar itu tidak punya pilihan.
- **Pilih lokasi** punya tiga cara: lokasi HP sekarang, mengetik nama tempat (tidak harus nama jalan), atau memilih di peta. Lima lokasi terakhir tersimpan.
- **Filter jarak** 5, 10, dan 25 km. Yang belum ada PB-nya tidak ditawarkan.
- **Preferensi** memakai halaman yang sama. Yang tampil di profil hanya kecamatan dan kotanya.
- **Kecamatan dan kota dibaca lebih tepat di luar Surabaya**, misalnya kabupaten, kota administrasi Jakarta, dan kota besar yang alamatnya ditulis berbeda di OpenStreetMap.
- **Tombol Google Maps di detail PB** dulu selalu mencari di Surabaya. Sekarang memakai kota PB-nya.
- **Formulir PB, toko, dan lomba** juga memberi saran untuk nama tempat yang belum lengkap.
- **Tulisan OpenStreetMap** dihapus dari hasil pencarian. Di peta tinggal "© OpenStreetMap" kecil tanpa kotak, karena itu syarat memakai gambar petanya.
- **Data lama tetap terbaca.** "Surabaya Timur" dan sejenisnya tampil sebagai "Surabaya". Tidak ada SQL baru.
- **Batasnya:** jaraknya garis lurus, nama tempat bergantung pada OpenStreetMap, lokasi HP tidak diperbarui sendiri kalau pemain berpindah, dan jam pengingat dari server masih WIB.
- **Hasil:** 1.708 tes lolos dan `flutter analyze` bersih. APK-nya sudah dicoba di emulator Android sebagai tamu dengan data server: izin lokasi ditolak, diizinkan, dan perkiraan saja, lokasi HP mati, pencarian tempat, peta, tanpa internet, mode terang dan gelap, dan HP kecil dengan huruf besar. Belum dicoba di HP sungguhan dan iPhone.

## Pembaruan 30 Desember 2026: Info lomba selalu ada di Beranda

Dari masukan Hanzelius: orang bingung mencari lomba karena yang terlihat hanya Lombaku di Akun. Seksi Info lomba sebenarnya sudah ada di Beranda, tetapi hilang selama belum ada lomba yang tayang.

- **Info lomba** selalu tampil di atas Tips Legenda. Kalau kosong, tertulis "Belum ada lomba" dan "Lomba baru muncul di sini."
- **Tautan "Punya lomba? Promosikan di sini"** ada di bawahnya, baik kosong maupun berisi, dan membuka Lombaku. Baris "Promosikan lombamu" di halaman Info lomba juga ke sana, jadi promosi selalu dimulai dari satu tempat dan statusnya langsung terlihat.
- **Gagal dimuat** tidak lagi terlihat seperti tidak ada lomba. Ada tulisan sendiri dan "Coba lagi".
- **Akun dan Lombaku tidak berubah**, begitu juga server. Skenario UAT lomba tetap sama.
- **Dibetulkan juga:** satu tes pengurus gagal setiap hari Rabu karena memakai jam sungguhan. Sekarang jamnya tetap. Appnya sendiri tidak salah.
- **Hasil:** 1.590 tes lolos dan `flutter analyze` bersih. Tampilannya sudah dilihat di mode terang, gelap, dan HP kecil. APK-nya sudah dipasang menimpa versi lama di emulator Android dan dibuka sebagai tamu dengan data server: kosong, tanpa internet, dan pulih sendiri begitu internet kembali. Belum dicoba di HP sungguhan.

## Pembaruan 29 Desember 2026: ajakan pengurus di Beranda, dan ganti mode tetap di Akun

Dari masukan Hanzelius: temannya sudah diundang jadi pengurus tetapi belum bisa mengurus PB, dan ganti mode melempar ke beranda.

- **Ajakan jadi pengurus** kini tampil sebagai kartu di Beranda dan Akun, dengan "Terima" dan "Tolak". Undangannya memang sudah sampai, tetapi tombolnya hanya ada di balik lonceng, bercampur dengan kabar lain. Undangan yang sudah terkirim ikut tampil, jadi tidak perlu diundang ulang.
- **Pengurus PB** menulis di mana ajakannya dijawab selama masih ada yang menunggu.
- **Ganti mode** tetap di tab Akun, dari mode mana pun ke mode mana pun. "Kembali ke mode pemain" di Profil PB juga begitu.
- **Server tidak berubah.** Yang diundang perlu memasang APK terbaru supaya kartunya tampil. App dari sebelum 25 Desember belum punya cara menerima ajakan sama sekali.
- **Hasil:** 1.587 tes lolos dan `flutter analyze` bersih. APK-nya sudah dipasang menimpa versi lama di emulator Android dan terbuka tanpa galat. Menerima ajakan dengan akun sungguhan di HP belum dicoba.

## Pembaruan 26 Desember 2026: lebih ringan untuk data besar

Dari pertanyaan Hanzelius: appnya sudah optimal atau belum. Gambarnya sudah ringan sejak 24 Desember. Yang berat adalah datanya, dan makin berat kalau riwayat PB makin panjang. Diukur dengan PB contoh berisi 80 member, 165 sesi, dan sekitar 4.300 iuran. Aturannya ada di `docs/DESIGN.md` §6a.

| Yang dikerjakan | Dulu | Sekarang |
| --- | --- | --- |
| Server membaca data PB-ku (pemain) | 1,7 detik | 0,02 detik |
| Server membaca data PB (pengurus) | 0,8 detik | 0,04 detik |
| Buka app sebagai pemain dengan 39 sesi | 52 permintaan | 13 permintaan |
| Satu sesi berubah, di HP pemain | 44 permintaan | 1 permintaan |
| Satu sesi berubah, di HP pengurus | 2,9 MB data | 18 KB data |
| Menyimpan kehadiran 27 orang | 55 kiriman | 3 kiriman |
| Membuat jadwal 36 sesi | 36 kiriman | 1 kiriman |
| Satu bukti transfer untuk tiga sesi | 3 kali unggah | sekali unggah |
| Foto | diunduh tiap app dibuka | sekali, lalu disimpan 30 hari |
| Ukuran APK | 53 MB | 26 MB |

- **Kabar hapus dari PB lain** dulu membuat semua HP memuat ulang datanya. Sekarang diabaikan.
- **Halaman promosi PB Plus dan toko** berganti adegan satu putaran, lalu berhenti. Dulu bergerak terus selama dibuka.
- **Riwayat transaksi** hanya membangun bulan yang terlihat, dan menyimpan data ke HP tidak lagi merangkai ulang seluruh riwayat.
- **Dibetulkan juga:** jumlah yang ikut di PB-ku salah kalau orangnya juga pengurus PB itu, dan PB yang baru ditinggalkan bisa muncul lagi kalau datanya sedang dimuat.
- **Server:** `supabase/migrations/20261226110000_lebih_ringan.sql` sudah dijalankan pada 26 Desember 2026. Penjelasannya di `docs/SUPABASE.md`.
- **Hasil:** 1.579 tes lolos, `flutter analyze` bersih, dan semua tes SQL lolos di Postgres sementara. APK-nya sudah dipasang menimpa versi lama di emulator Android dan terbuka secepat sebelumnya. Belum dicoba di HP sungguhan.

## Pembaruan 25 Desember 2026 (malam): hapus dan nonaktif, ubah sesi, dan isi langganan

Dari permintaan Hanzelius: PB, toko, lomba, dan sesi bisa diubah serta dihapus dengan aturan yang jelas, admin bisa menangani PB yang bermasalah, dan isi tiap paket dibedakan. Aturannya ada di `docs/DESIGN.md` dan `docs/SUPABASE.md`.

- **Hapus PB dan toko** hanya oleh pemiliknya, dan bisa dibatalkan selama 7 hari. Semua member dikabari.
- **Admin menonaktifkan, tidak menghapus.** Wajib dengan alasan. Pemiliknya melihat alasan itu dan bisa mengajukan tinjau ulang dari app. Admin punya tab PB untuk laporan dan PB baru.
- **Keluar dari PB** dan **Laporkan PB** untuk pemain.
- **Ubah sesi** mencakup jenis, nama, tanggal, jam, tempat, dan kuota. Member dikabari kalau jadwalnya berubah.
- **Lomba** bisa dihapus penyelenggaranya. Yang selesai atau batal masuk riwayat, lalu terhapus sendiri setelah 30 hari.
- **Paket toko** bisa diperpanjang langsung, dan pemiliknya diingatkan sebelum habis.
- **Foto catatan dibaca AI:** PB Gratis 5 foto sekali saja, PB Plus sampai 100 foto per bulan. Foto yang gagal dibaca tidak dihitung.
- **Statistik toko per paket:** Basic dasar, Plus lengkap, Pro lengkap dan nama peminat.
- **Server, sudah dipasang:** `20261226090000_hapus_dan_nonaktif.sql`, `20261226100000_isi_langganan.sql`, dan `baca-catatan` yang baru.
- **Dokumen UAT** ikut diperbarui: skenario K2, K4, K6, dan T4.
- **Hasil:** 1.540 tes lolos, `flutter analyze` bersih, tes SQL lolos di Postgres sementara, dan 19 layar baru sudah dilihat di simulator iPhone (mode demo). Belum dicoba dari HP dengan akun sungguhan.

## Pembaruan 25 Desember 2026 (siang): gambar artikel pindah ke server

Dari masukan Hanzelius: gambar artikel jangan ditaruh di folder app.

- **Tips Legenda** tidak punya gambar bawaan lagi. Poinnya kosong sampai admin mengunggah gambarnya sendiri.
- **Tahukah Kamu?** wajib bergambar di tiap jenisnya. Admin memilih dari galeri seperti memilih wallpaper, atau memakai foto sendiri.
- **Galerinya di server**, folder `galeri` di bucket `artikel-media`. Gambar baru cukup diunggah ke folder itu, tanpa versi app baru. Folder `assets/artikel` dihapus.
- **Server:** unggah 18 gambarnya ke folder itu, lalu jalankan `supabase/isi_artikel.sql` lagi untuk melepas gambar bawaan di Tips Legenda.
- **Hasil:** 1.477 tes lolos, `dart analyze` bersih, dan semua tes SQL lolos di Postgres sementara.

## Pembaruan 25 Desember 2026 (pagi): undangan pengurus lewat app, dan semua halaman setema

Dari masukan Hanzelius: undangan pengurus lewat notifikasi app saja, tanpa WhatsApp, kalimatnya dipendekkan, dan semua halaman sesuai tema kecuali formulir. Aturannya ada di `docs/DESIGN.md` §5c "Undangan pengurus" dan "Hapus akun dan pemilik baru".

- **Undangan pengurus** ada di Pengurus PB → "Undang pengurus". Pemilik memilih member yang punya akun, orangnya mendapat notifikasi di HP dan menjawab Terima atau Tolak di Notifikasi, lalu pemilik mendapat kabar jawabannya. Pengurus undangan bisa berhenti sendiri. PB Gratis tetap satu pengurus, dan PB Plus sampai lima.
- **Undangan lama** yang hanya berisi nama dan nomor tampil sebagai "Belum punya akun" dan bisa dihapus dari daftar.
- **Hapus akun dirancang ulang.** Tiap PB punya satu papan strategi: pemilik lama, kok yang sedang melintas, dan pemilik barunya. Kalimatnya jauh lebih pendek. PB yang tidak punya member berakun tetap boleh ikut terhapus, dengan peringatan yang jelas.
- **Semua kartu dan daftar bertepi tegas**, kecuali di formulir. Peta PB dan hasil saran perlengkapan kini berkepala biru malam, dan angka di Kehadiran memakai papan skor.
- **Sumber artikel** menempel di bawah isinya, lebih besar, dan tautannya bergaris bawah.
- **Pesan "Kamu ikut …" di Notifikasi** kini hilang sendiri. Dulu menetap di layar sampai "Ubah" ditekan.
- **Server:** jalankan `supabase/migrations/20261225100000_undangan_pengurus.sql` setelah `20261225090000_hapus_akun.sql`. Penjelasannya di `docs/SUPABASE.md`.
- **Hasil:** 1.470 tes lolos, `dart analyze` bersih, dan semua tes SQL lolos di Postgres sementara. Belum dicoba di HP dan server sungguhan.

## Pembaruan 25 Desember 2026: hapus akun, dan PB yang berpindah pemilik

Dari permintaan Hanzelius: akun bisa dihapus dari dalam app beserta semua datanya, PB-nya diteruskan seperti klan di Clash of Clans, dan app tidak boleh ikut kacau.

- **Hapus akun** (`/hapus-akun`) ada di Akun, di bawah Keluar. Sebelum tombolnya, tertulis siapa yang meneruskan setiap PB, PB lain yang ditinggalkan beserta yang perlu dibereskan dulu, apa yang ikut terhapus, dan apa yang tetap tercatat.
- **Urutan pemilik berikutnya:** pengurus lain, lalu member tetap terlama, lalu member insidental terlama. Pemilik lama boleh memilih sendiri. Hanya yang punya akun yang bisa menerima; kalau tidak ada, PB-nya ikut terhapus setelah disetujui.
- **PB, member, jadwal, iuran, kas, dan PB Plus tidak berubah.** Yang dikosongkan hanya nama, nomor, foto, dan rekening pemilik lama. Pemilik baru mendapat kabar di HP, di Notifikasi, dan paling atas di beranda pengurus. "Isi sekarang" langsung membuka bagian kontak di Profil PB, tempat ia mengisi miliknya sendiri.
- **Serahkan PB** di Pengurus PB: menyerahkan PB tanpa menghapus akun.
- **Uang yang sudah masuk tetap di kas** atas nama "Akun dihapus". Iuran yang belum dibayar, jawaban ikut, dan kehadirannya hilang, dan daftar tunggu maju.
- **Data di HP ikut dibuang.** Email yang sama boleh didaftarkan lagi dan mulai dari kosong. Data baru yang disimpan per akun harus masuk `CacheKeys.perAccount`, kalau tidak tesnya gagal.
- **PB yang dilepas dari HP lain** kini juga hilang dari HP ini. Dulu PB yang sudah bukan miliknya tetap terbuka.
- **Server:** jalankan `supabase/migrations/20261225090000_hapus_akun.sql`. Aturannya dipasang di tabel akun, jadi berlaku juga kalau akunnya dihapus dari dashboard Supabase. Penjelasannya di `docs/SUPABASE.md`.
- **Belum ada:** alamat web untuk meminta akunnya dihapus, ditunda atas permintaan Hanzelius. [Google Play](https://support.google.com/googleplay/android-developer/answer/13327111) memintanya kalau app dirilis.
- **Hasil:** 1.407 tes lolos, `dart analyze` bersih, dan semua tes SQL lolos di Postgres sementara. Belum dicoba di HP dan server sungguhan.

## Pembaruan 24 Desember 2026 (malam): dicek dengan panduan iPhone dan Android

Dari masukan Hanzelius: tulisan merah "Hapus gambar" tidak seperti app lain, dan semua bagian diminta dicek dengan panduannya. Semua halaman kelima peran dan lembar serta kotak tanyanya dilihat di kedua gaya HP. Aturannya ada di `docs/DESIGN.md` §1a, §5c "Menghapus", dan §9.

- **Menghapus memakai tong sampah** di semua formulir, dengan "Batalkan" untuk yang belum disimpan. Sebelumnya ada yang tulisan merah dan ada yang tanda X.
- **Kotak ucapan legenda** kini kartu biasa tanpa ekor balon, dan di dalamnya hanya ada ucapan dan namanya. Tidak ada lagi bagian seperti profil di bawahnya. Media dan tanggalnya tidak tampil; tautan sumbernya tetap di bawah artikel.
- **Pesan singkat tidak menutupi tombol bawah lagi.** Dulu pesan "Gambar dihapus" menutupi tombol "Simpan".
- **Kotak hari dan level lebih mudah ditekan** di layar sempit, karena celah di antaranya ikut bisa ditekan.
- **Nama kolom selalu di atas kolomnya**, dan dibacakan pembaca layar. Dulu beberapa kolom hanya menulis namanya di dalam kotak, jadi hilang begitu diisi.
- **Lembar pilihan mengikuti HP-nya:** di iPhone pilihan yang menghapus paling atas dan merah, di Android berikon.
- **Huruf HP yang dibesarkan sampai dua kali** tetap terbaca di semua halaman: tidak ada kata yang patah, dan judul, tombol, serta nama tab tidak terpotong. Dulu beberapa tulisan keluar dari kotaknya. Alatnya ada di `DESIGN.md` §5c "Layar kecil dan huruf besar".
- **Dirapikan juga:** satu gaya ikon di seluruh app, satu bentuk tanda pilihan, satu bentuk nomor bagian formulir, titik tiga yang sesuai HP, menu produk yang tidak lagi menempel di tepi layar, dan formulir yang tidak melompat setelah fotonya dihapus.
- **Belum sesuai panduan, perlu keputusan tim.** Baru wajib kalau app dirilis:
  - Halaman Kebijakan Privasi di dalam app (App Store 5.1.1). Layar Masuk juga menyebut Syarat dan Ketentuan, tetapi belum ada halamannya.
  - Pilihan masuk yang setara di samping Google, misalnya Masuk dengan Apple (App Store 4.8).
- **Tes baru:** `test/tap_target_test.dart` memeriksa ukuran tombol, nama untuk pembaca layar, dan letak pesan di setiap halaman, dan `test/small_screen_test.dart` kini juga membuka semuanya dengan huruf dua kali lebih besar. Halaman baru yang tidak sesuai langsung gagal.
- **Hasil:** 1.372 tes lolos, `dart analyze` bersih. Belum dicoba di HP sungguhan.

## Pembaruan 24 Desember 2026 (malam): isi Tips Legenda dan Tahukah Kamu?

- **Tips Legenda** memakai nomor, dan setiap kotak biru berjudul. Di akhir ada ucapan asli atletnya di kartu limau (`LegendQuote`), dengan namanya. Kotak "Ingat ini" dihapus.
- **Tulisannya ditulis ulang dari sumbernya.** Poinnya diringkas dari yang dikatakan atletnya. Yang berasal dari tim hanya tiga langkah di "komunikasi nomor satu" dan contoh cara melatih di "kuasai yang sederhana dulu". Sumber tiga tips Viktor Axelsen diganti ke video YouTube-nya, dan ucapannya diterjemahkan.
- **Tahukah Kamu?** langsung menampilkan jawaban, gambar perbandingan, lalu kotak Keliru dan Benar. Penjelasannya dipendekkan dan kata pentingnya disorot.
- **Gambar tiap poin dan jenis dipilih admin** di Ubah artikel. Aturannya diperbarui 25 Desember 2026, lihat di atas.
- **Poin Tips Legenda** kini diisi satu per satu di halaman admin (judul, penjelasan, gambar) dan disimpan di kolom `items`, sama seperti jenis di Tahukah Kamu?. Kolom Isi tinggal pembuka dan ucapannya, dengan contoh susunan selama masih kosong. Gambar galeri ditulis `gambar:nama`, dan yang sengaja dikosongkan ditulis `''`.
- **Server:** jalankan `supabase/isi_artikel.sql` di SQL Editor. Aman dijalankan lagi: artikel yang tulisannya pernah diubah lewat halaman admin dilewati, dan gambar yang diganti atau dihapus di sana tetap begitu. Hasil tiap artikel tampil di tabel.
- **Hasil:** 1.338 tes lolos, `dart analyze` bersih. SQL-nya diuji di Postgres sementara, juga untuk server yang sudah menjalankan versi sebelumnya. Semua artikel sudah dilihat dari app di lebar 360, 320 dengan huruf besar dan mode gelap, serta tablet. Belum dicoba di HP sungguhan.

## Pembaruan 24 Desember 2026 (malam): kartu Tahukah Kamu? dan gerakan perpindahan

- **Kartu Tahukah Kamu? satu bentuk di semua tempat:** foto asli, tombol "Lihat jawaban" di setiap kartu, tepi tegas dengan bayangan padat, dan tinggi yang sama. Maskotnya tidak dipakai lagi di sini.
- **Kartu membesar menjadi halamannya** di Profil PB, PB-ku, Tahukah Kamu?, Tips Legenda, produk, saran raket, toko, info lomba, dan penampil foto. Tiap bentuk punya geraknya sendiri. Tabelnya ada di `DESIGN.md` §6.
- **Ganti kategori, filter, dan hari** kini memudar halus. Formulir dan layar pengurus sengaja tidak diberi gerakan.
- Semuanya berhenti kalau HP memakai "kurangi gerakan".
- **Notifikasi di layar sempit:** waktunya pindah ke bawah nama PB, supaya nama yang panjang tidak terpotong.
- **Hasil:** 1.316 tes lolos, `dart analyze` bersih. Geraknya sudah dilihat gambar per gambar dari app, tetapi belum dicoba di HP sungguhan.

## Pembaruan 24 Desember 2026 (malam): batas bayar iuran

- **Tiap iuran punya batas bayar.** PB yang dibayar sebelum main: saat sesinya mulai. PB yang dibayar setelah main: 3 hari setelah sesi, dan pengurus bisa memilih 1, 3, atau 7 hari di Sistem iuran. Member membacanya di Aturan iuran.
- **Kartu tagihan berubah warna** di halaman PB, Beranda, dan PB-ku: limau selama belum telat, kuning setelah lewat batas, merah setelah telat 7 hari. Tulisannya "Telat 3 hari" dengan jumlah hari yang sebenarnya, dan ukuran kartunya sama di semua warna. Iuran yang buktinya sedang dicek tidak pernah ditulis telat.
- **Tagihan yang baru dibuat setelah sesinya mulai** dihitung sejak dibuat, supaya orang tidak langsung telat saat pertama melihatnya.
- **Tanggal di kartu iuran ditulis lengkap** dengan tahun dan jam ("Selasa, 8 Desember 2026, 19.00–21.00"), tetap satu baris di HP selebar 360 (`YbOneLine`).
- **Pengurus** melihat "Telat 3 hari" di Iuran sesi, dan pesan pengingatnya menyebut batas bayar.
- **Notifikasi dan ikon app** memakai hitungan yang sama setelah migrasi `20261224100000_batas_bayar.sql` dijalankan. Sebelum dijalankan, app tetap jalan, tetapi pengingat dari server masih menghitung sejak sesinya selesai, dan tagihan yang dibuat belakangan masih dihitung dari sesinya.
- **Hasil:** 1.296 tes lolos, `flutter analyze` bersih. Migrasinya diuji di Postgres sementara. Ikon dan notifikasi di HP sungguhan belum dicoba.

## Pembaruan 24 Desember 2026 (malam): catat iuran dari foto

- **Catat dari foto** di Iuran sesi (`/sesi/:id/catat-iuran`): foto buku catatan atau teks dari grup dibaca, namanya dicocokkan dengan member, lalu pengurus memeriksa sebelum menyimpan. Nama yang belum dikenal bisa sekalian jadi member baru.
- **Yang tidak disentuh:** iuran yang sudah lunas, buktinya menunggu dicek, atau membernya batal ikut. Kehadiran juga tidak berubah.
- **Yang harus dicek dulu:** nama yang mirip lebih dari satu member, beda satu huruf, orang yang sama dua kali, dan nominal yang beda dengan tagihannya.
- **Tunai atau transfer** dibaca dari catatannya ("TF", "tunai"). Kalau tidak tertulis, ikut pilihan pengurus. Lunas transfer tanpa foto bukti disimpan di kolom baru `dues.transferred`: jalankan migrasi `20261224090000_cara_bayar.sql`. Sebelum dijalankan, lunasnya tetap tersimpan tapi tercatat tunai.
- Pembaca fotonya sama dengan Impor catatan (`baca-catatan`), jadi tidak perlu deploy ulang. Tulisan soal Google di bawah foto dipendekkan.
- **Hasil:** 1.265 tes lolos, `flutter analyze` bersih. Membaca foto catatan iuran sungguhan lewat Gemini belum dicoba.

## Pembaruan 24 Desember 2026 (malam): ringan di HP lama, pengenalan baru

Dari masukan Hanzelius dan temannya, yang HP lamanya tersendat. Aturannya ada di `docs/DESIGN.md` §6a.

- **Yang didiamkan tidak digambar ulang lagi.** Dulu maskot dan kok yang bergerak terus membuat seluruh layar digambar ulang tanpa henti. Sekarang geraknya jalan sekitar 13 detik, berhenti saat digulir, lalu istirahat.
- **Menggulir lebih ringan:** hero, kepala halaman, dan kelompok baris cukup digeser, tidak digambar ulang. Pola garis dan titik digambar sekali jalan. Foto dibaca sebesar yang tampil, dan daftar panjang hanya membangun yang terlihat.
- **Pindah halaman di Android 13 ke bawah** memakai gerak yang lebih ringan (`YbLightPageTurn`).
- **Pembuka smash:** kok dari layar pembuka HP langsung disambung oleh app, tidak lagi memudar dulu (`AppActivity.kt`, Android 12 ke atas). App yang tertutup pembuka tidak digambar, dan animasinya baru mulai setelah layar pertama tampil.
- **Data lebih hemat:** daftar PB terakhir disimpan di HP dan langsung tampil, kembali ke app dalam semenit tidak memuat ulang semuanya, dan perubahan pengurus yang beruntun digabung.
- **Iuran:** "Per sesi" sepuluh sesi per halaman. Angka Terkumpul dan Belum masuk tetap sama besar walau sudah belasan juta.
- **Pengenalan diganti** jadi tiga poster: "Cari", "Main", dan "Rapi", masing-masing dengan contoh isi app. Contohnya memakai kartu aslinya (kartu PB di Peta, tiket sesi di Beranda, angka ringkas di Beranda pengurus), jadi selalu sama dengan halamannya.
- **Level di Akun dan lembar "Arti level"** memakai urutan F sampai S yang hurufnya makin besar (`LevelScale`), tanpa kotak, supaya tidak dikira tombol. Lembarnya terbuka lebih tinggi, dan tepi bawahnya menipis selama levelnya belum habis.
- **Kartu "Punya PB sendiri?" dan "Punya toko perlengkapan?"** kembali ke bentuk sebelumnya.
- **Hasil:** 1.247 tes lolos, `flutter analyze` bersih. Diukur di emulator tanpa kartu grafis: Beranda yang didiamkan 4 detik dulu digambar ulang 108 kali, sekarang tidak sama sekali. Animasi pembuka dulu rata-rata 78 ms per gambar, sekarang 43 ms. HP lama sungguhan belum dicoba.

## Pembaruan 24 Desember 2026: semua halaman dicek ulang

Dari masukan Hanzelius: halaman Notifikasi tidak setema dan bagian bawah halaman tertutup tombol HP. Aturannya ada di `docs/DESIGN.md` §5c.

- **Halaman yang disusun ulang:** Notifikasi, PB-ku, Info lomba dan detailnya, Halaman toko, Tahukah Kamu?, Tips Legenda, isi artikel, Akun, Paket PB, dan Kirim pengingat. Masing-masing punya bentuk sendiri, tidak memakai ulang daftar yang sama.
- **Notifikasi:** nama PB jadi kepala kartu. Notifikasi beruntun dari PB yang sama dilipat jadi satu kartu yang bisa dibuka.
- **Tombol HP tidak menutupi isi lagi.** Tombol navigasi Android tampil terus, dan semua halaman berhenti di atasnya (`YbNavArea`). Sudah dilihat di emulator Android 16 dengan tiga tombol, terang dan gelap.
- **Layar kecil, huruf besar, dan nama panjang:** tidak ada tulisan yang terpotong atau patah di tengah kata. `test/small_screen_test.dart` dan `test/nav_area_test.dart` membuka semua halaman kelima peran, jadi halaman baru yang bermasalah langsung gagal.
- **Pengingat iuran:** ikon nota dan kalimat baru per tahap, dan setelah 30 hari pengingatnya seminggu sekali. Jalankan migrasi `20261223120000_kalimat_pengingat.sql` di SQL Editor.
- **Transfer yang kurang:** pengurus memilih "Uangnya kurang" dan mengisi uang yang masuk, member cukup menambah satu bukti untuk sisanya. Butuh migrasi yang sama, `20261223120000_kalimat_pengingat.sql`; sebelum dijalankan, server menolak catatan uangnya dan buktinya kembali menunggu dicek.
- **Sakelar "Ingatkan yang belum bayar" di Sistem iuran dihapus**, karena tidak tersambung ke apa pun. Pengingat otomatis diatur dari Iuran sesi.
- **Hasil:** 1.209 tes lolos, `flutter analyze` bersih. Notifikasi dari server ke HP sungguhan belum dicoba.

## Pembaruan 23 Desember 2026: gaya tiket dan komik

Dari masukan Hanzelius setelah mencoba di HP. Aturan desainnya ada di `docs/DESIGN.md`, "Gaya tiket dan komik".

- **Tampilan baru:** hero Masuk, Selamat datang, kartu PB-ku, cap Lunas, lembar "Bukti terkirim", Iuran di Profil PB, Tips Legenda, dan Tahukah Kamu?.
- **Dibuang:** catatan biru di Notifikasi, "Semua beres", dan garis miring hijau di judul seksi dan hero.
- **Tempat main** (`venue_field.dart`): nama GOR dan lokasi jadi satu kolom di Daftarkan PB dan Profil PB. Nama terisi dari hasil pencarian. Kalau link Google Maps tidak punya nama, kolom nama muncul dan wajib diisi.
- **Tempat lomba** di formulir lomba memakai kolom yang sama (`VenueField`).
- **Toko, pengurus, dan admin disamakan temanya:** kepala tab Produk, tiket sesi berikutnya di Beranda pengurus, kotak level limau, kartu Iuran sesi, papan ringkasan di Riwayat transaksi, gambar contoh produk, dan kerangka saat daftar dimuat.
- **Android tidak mencadangkan data app** (`allowBackup=false`), supaya perkenalan muncul lagi setelah app dipasang ulang.
- **Server:** jalankan `supabase/judul_tahukah_kamu.sql` sekali supaya judul Tahukah Kamu? di server ikut jadi pertanyaan.
- **Tagihan dan iuran dirapikan:** cara bayar dipecah per cara ("Transfer BCA", "Tunai") dan Salin hanya menyalin nomor rekening, tagihan berbentuk tiket, status jadi teks berwarna tanpa pil, dua kartu iuran memakai biru malam dan limau, dan baris Iuran sesi punya susunan dan ukuran tombol yang sama ("Chat WhatsApp", "Tandai lunas", "Batalkan lunas").
- **Bug pesan bertombol diperbaiki:** pesan dengan tombol "Batalkan" tidak pernah hilang sendiri dan menutupi baris terakhir (`persist: false` di Iuran sesi dan Pembatalan).
- **Hasil:** 908 tes lolos, `flutter analyze` bersih. Di emulator Android, intro muncul lagi setelah app dihapus lalu dipasang ulang. Tampilan baru belum dicoba di iPhone.

## Pembaruan 22 Desember 2026: pengingat iuran masuk walau app tertutup

- **Android saja**, lewat Firebase Cloud Messaging. Supabase tetap satu-satunya database. Alur, cara memasang, dan cara mengecek ada di `docs/SUPABASE.md`, bagian "Notifikasi HP dari server".
- **Baru:** `push_notifications.dart` (Firebase), `push_registration.dart` (mendaftarkan HP per akun), Edge Function `kirim-notifikasi`, migrasi `20261222090000_notifikasi_hp.sql`.
- **Tidak dobel:** kalau HP terdaftar di server, app tidak lagi membuat sendiri notifikasi pengingat iuran. Kalau pendaftarannya gagal, cara lama tetap jadi cadangan.
- **Hasil:** 884 tes app lolos, 30 pemeriksaan database lolos. Pendaftaran HP dicoba dengan Firebase sungguhan di emulator.
- **Sudah terpasang di Supabase:** migrasi, secret, dan fungsi `kirim-notifikasi` (Verify JWT mati). Panggilan percobaan dengan id acak dijawab benar. **Pengiriman sampai ke HP belum dicoba:** perlu dua HP dengan akun sungguhan.
- **Tagihan baru tidak langsung masuk ke HP.** Menekan Ikut membuat tagihan, jadi dulu HP langsung menampilkan "belum dibayar". Sekarang cukup di halaman Notifikasi; HP baru diberi tahu setelah sesinya mulai.
- **Iuran Rp0 tidak lagi dianggap belum bayar** (`Due.free`). Di Iuran sesi, member-nya masuk kelompok "Tanpa iuran" dan nominalnya tetap bisa diisi.
- **iPhone:** dicoba di simulator iPhone 17 (iOS 27.2) pada 23 Desember: alur tamu, masuk, jawab sesi, kirim bukti dari galeri, dan keluar jalan. Mode pengurus dan iPhone sungguhan belum dicoba. Build iOS pertama mengunduh sekitar 2 GB, jadi siapkan ruang disk.
- **Tes database lama yang ketinggalan** (bukan akibat perubahan ini): satu pemeriksaan di `rls_test.sql`, `gabung_test.sql`, dan `tinjau_test.sql` belum mengikuti perubahan pengurus-jadi-member dan harga paket.

## Pembaruan 22 Desember 2026: satu app, dua gaya platform

Aturannya ada di `docs/DESIGN.md` §1a.

- **iPhone mengikuti HIG, Android mengikuti Material 3**, dari satu kode. Hero, tiket, papan skor, kartu, warna, font, dan maskot sama di keduanya. Percabangan lewat `lib/app/platform.dart`.
- **Tamu tidak bisa membuka detail PB.** Daftar PB dan peta tetap terlihat; menekan PB memunculkan "Masuk untuk melihat detail PB" (`openPb` di `pb_card.dart`). Setelah masuk, PB yang tadi ditekan langsung terbuka (`afterLoginProvider`).
- **Tamu tidak bisa membuka detail produk.** Daftar Perlengkapan dan hasil saran tetap terlihat; menekan produk memunculkan "Masuk untuk melihat detail produk" (`openProduct` di `gear_feed_page.dart`). Rute `/produk/` dan `/toko/` juga ditutup untuk tamu.
- **Judul bilah atas di tengah di Android juga**, sama seperti iPhone.
- **Admin bisa memilih gaya app** (Akun, bagian "Gaya app": Sistem, iOS, Android). Saat diganti, pembuka smash diputar lagi dan app mulai dari Beranda. Tersimpan per akun di HP itu; saat keluar, app kembali mengikuti HP.
- **Tombol navigasi Android** sempat disembunyikan. Sejak 24 Desember tampil lagi, lihat bagian di atas.
- **Tombol kembali Android:** ke tab pertama dulu, lalu keluar app. Tur dan pengenalan juga mengikuti tombol kembali.
- **Isian tidak hilang diam-diam:** formulir, lembar isian, impor, dan kehadiran bertanya "Buang perubahan?" (`DiscardGuard`).
- **Gagal memuat bukan berarti kosong atau dihapus:** ada pesan dan "Coba lagi" di PB, PB-ku, produk, toko, lomba, artikel, dan layar pengurus.
- **Keterbacaan:** level PB di atas foto diberi alas biru malam, tombol Filter aktif berwarna limau, dan beberapa warna mode gelap diperbaiki (`test/contrast_test.dart`).
- **Aset Android:** ikon adaptif dan bertema, logo layar pembuka Android 12+, dan ikon notifikasi putih. HP dikunci tegak di kedua platform; tablet bebas diputar.
- **Bug lama yang diperbaiki:** menyimpan artikel atau lomba setelah "Turunkan" menayangkannya lagi.
- **Pengingat iuran yang terlewat.** Sambungan realtime putus begitu app diminimalkan dan perubahan selama itu tidak dikirim ulang. Sekarang semua data dimuat ulang saat app dibuka lagi (`realtime_sync.dart`), jadi pengingat tetap muncul. Kolom `dues.reminded_at` sudah ada di server. Saat app tertutup, lihat bagian di atas.
- **Galat langsung tampil:** pakai `.orFailed` (`core/data/load_state.dart`) sebelum `when` atau `whenData`. Tanpa itu, percobaan ulang otomatis Riverpod menahan pesan galat sekitar 39 detik.
- **Hasil:** 869 tes lolos, `flutter analyze` bersih. Android dicoba di emulator (Android 16); iPhone baru dibangun dan dilihat lewat gambar dari kode, **belum dicoba di simulator atau HP asli**.
- **Belum dikerjakan:** atur ulang kata sandi (butuh server), tata letak khusus tablet, dan Figma. Hapus akun sudah ada sejak 25 Desember.

## Pembaruan 20 Desember 2026: pengingat iuran dari pengurus dan foto member (belum di-commit)

- **Ingatkan dari pengurus.** Di Iuran sesi, tiap member belum bayar punya tombol "Ingatkan" (lewat app kalau punya akun, "Ingatkan lewat WhatsApp" kalau tidak), dan bar bawah jadi "Ingatkan semua (N)". Setelah diingatkan, tombol mati 24 jam (`Due.remindCooldown`). Halaman `/sesi/:id/pengingat` sekarang hanya memuat member tanpa akun.
- **Sisi member.** Waktu pengingat disimpan di `dues.reminded_at`. `playerNotices` mengubahnya jadi notifikasi "Pengurus … mengingatkan iuran" dengan waktu pengingat, jadi tiap pengingat baru juga jadi notifikasi HP baru lewat `phoneAlertsProvider`. **Belum ada push dari server:** notifikasi HP hanya muncul saat app berjalan.
- **Migrasi yang harus dijalankan di SQL Editor:** `20261214090000_foto_member_publik.sql` (foto profil ikut di `pb_public_members`) dan `20261214100000_pengingat_iuran.sql` (kolom `reminded_at`). Sebelum dijalankan, app tetap jalan (foto jadi inisial, pengingat belum sampai ke member).
- **Mode tamu.** Teks "Masuk tanpa akun" di bawah tombol "Masuk dengan Google" (sebelumnya "Lanjut dengan Google") pada layar Masuk; catatan syarat di paling bawah, dan lencana "PB aktif di ..." dihapus (`guestProvider`, tidak disimpan: buka app lagi, layar Masuk muncul lagi). Tamu bisa melihat Beranda, Cari PB (daftar saja; detail PB butuh akun sejak 22 Desember 2026), Perlengkapan, info lomba, Bantuan, dan Tur. Yang butuh akun memunculkan lembar "Masuk untuk …" (`requireLogin` di `auth/guest_gate.dart`): simpan PB, tanya atau gabung PB, hubungi toko, daftar atau tanya lomba, notifikasi. Rute `_guestBlocked` di `router.dart` mengarahkan tamu ke Masuk (PB-ku, riwayat, tersimpan, daftar PB atau toko, Kelola, toko, admin, promosi lomba). Tab Akun tamu hanya berisi ajakan masuk, Bantuan, dan Tur. Kalimat layar sambutan diganti jadi "YukBadmin tidak menyediakan pemesanan lapangan."
- Beranda: kartu hari kosong (`EmptyDayCard`), tanggal di atas. Titik di peta kecil lokasi memakai logo PB atau toko.

## Pembaruan 13 Desember 2026: banyak PB dan perapian tampilan (belum di-commit)

- Pengurus bisa mengelola lebih dari satu PB: `myPbsProvider`, `ManageNotifier.switchPb`, lembar `pb_picker.dart`. Data PB yang tidak dibuka disimpan di `v1.manageStash`. Pindah PB ditolak selama masih ada perubahan yang belum terkirim.
- Menu "Kelola PB" di beranda pengurus dibongkar ke tab Member, tab Iuran, dan Akun. Bagian "Peran lain" di Akun dihapus.
- Lembar "Minta ganti paket" jadi kartu perbandingan; Statistik pengunjung jadi satu papan angka; ubah nama lewat lembar bawah; produk toko punya tombol ⋮.
- Server tidak diubah. **Belum diuji dengan Supabase asli:** daftar PB kedua, undangan pengurus di PB lain, dan pindah PB.

## Pembaruan 5 Desember 2026 (malam): ditinjau dulu, bayar belakangan (belum di-commit)

- **Promosi lomba:**
  - Penyelenggara mengisi formulir dan wajib menambah **poster** (bucket `lomba-media`), lalu status menjadi "Menunggu tinjauan". Belum ada tombol bayar.
  - Admin menyetujui atau menolak (wajib dengan alasan) dari detail lomba; segmen "Tinjau" di tab Lomba admin berisi antrean pengajuan.
  - Setelah disetujui, penyelenggara membayar **Rp25.000** atau membatalkan. Lewat 7 hari tanpa bayar, pengajuan kedaluwarsa dan bisa diajukan lagi. Lomba yang ditolak bisa diperbaiki lalu diajukan ulang.
- **Toko partner (tanpa kode undangan):**
  - Akun → "Punya toko perlengkapan?" langsung membuka formulir, tombolnya "Ajukan kerja sama". Pemilik bisa mengisi produk, tetapi produk belum tampil ke pemain.
  - Admin → Toko: segmen Pengajuan / Aktif / Lainnya. Detail toko berisi data, produk, **Chat via WhatsApp**, **Kirim penawaran**, dan Tolak pengajuan (dengan alasan), plus riwayat penawaran.
  - Penawaran: Basic Rp49.000/5 produk, Plus Rp99.000/10, Pro Rp149.000/25, atau Khusus (harga dan batas diisi admin). Lama 1, 3, atau 6 bulan, potongan dan catatan opsional. Total dihitung server; total 0 langsung mengaktifkan toko.
  - Pemilik melihat penawaran di tab Produk, lalu **Bayar** (Midtrans, `penawaran_toko`) atau **Tolak penawaran**. Penawaran kedaluwarsa setelah 7 hari.
  - Setelah lunas, toko aktif dan produk tampil sebanyak batas paket (produk terlama dulu); tidak ada produk yang dihapus. Tambah produk ditolak server kalau batas tercapai. Toko lama tetap aktif dengan batas 25.
- **Revisi lain hari ini:**
  - Daftarkan PB dan Profil PB memakai satu kolom "Lokasi GOR" (cari nama tempat atau tempel link Google Maps, lewat OpenStreetMap Nominatim). Kecamatan dan wilayah terisi otomatis dan tidak ditampilkan.
  - Email yang sudah terdaftar lewat Google mendapat pesan jelas untuk "Lanjut dengan Google", dan Akun punya baris "Cara masuk".
- **Server (sudah diterapkan 5 Desember):** migrasi `20261205090000_tinjau_dulu_bayar.sql`, `20261205100000_hapus_kode_undangan.sql` (fungsi `redeem_partner_invite` dan tabel `partner_invites` dihapus), dan `buat-pembayaran` versi 3. Uji SQL: `supabase/tests/tinjau_test.sql` (30 lolos).
- **Data contoh di server dihapus** (6 PB, 2 toko, 9 produk); PB dan toko akan diisi manual. Jangan jalankan `seed.sql` ke server.
- **Hasil:** `flutter analyze` bersih, 326 tes lolos. Belum dicek di emulator.
- **Belum:**
  - uji Midtrans Sandbox untuk penawaran toko dari HP;
  - pengurus di lebih dari satu PB (usulan menunggu keputusan).

## Pembaruan 5 Desember 2026 (lanjutan): desain lebih konsisten, font baru, dan isi artikel

Masukan tim: sebagian layar masih polos, dan aksen biru malam serta limau di Beranda tidak terbawa ke layar lain. Aturannya ditulis di DESIGN.md §5a dan diterapkan lewat komponen bersama.

- **Judul seksi** (`YbSectionTitle`): polos tanpa penanda batang (dihapus 5 Des 2026, gaya HIG).
- **Baris daftar** (`YbListRow`): ikon di lingkaran `primarySoft` dengan ikon `primary` (sebelumnya krem dengan ikon hitam). `iconTone` dipakai untuk ikon status, dengan warna yang sama dengan `YbTag`. Contohnya "Iuranku" di Beranda: lunas hijau, belum lunas kuning.
- **Tujuh layar tujuan pindah ke kepala biru malam** (`YbNightLayout`): Bantuan, PB tersimpan, PB-ku, Tips/Edukasi, Info lomba, Lombaku, dan Riwayat pembayaran admin. Masing-masing punya satu kalimat keterangan di kepala.
- **Kepala formulir baru** (`YbFormHeader` di `manage_widgets.dart`) dipasang di sembilan formulir: Preferensi, Daftarkan PB, Tambah member, Buat sesi, Tulis tips/edukasi, Promosi/Tambah lomba, Daftarkan toko, Tambah/ubah produk, dan Saran perlengkapan. Daftarkan toko memakai `accent: false` karena sampul bawaannya sudah limau.
- **Tes:** tambahan di `hig_test.dart` (penanda seksi dan ikon baris, terang dan gelap), `night_header_test.dart` (ketujuh layar tujuan), dan `manage_v5_test.dart` (komponen kepala formulir dan delapan formulir di layar kecil).
- **Font baru, dibundel** (`google_fonts` dihapus): judul Bricolage Grotesque, isi Plus Jakarta Sans, dan angka besar Barlow Condensed. Berkasnya di `assets/fonts` dengan lisensi OFL. Nama font diatur di `YbFonts` (`lib/app/theme.dart`), dan ketebalan dipilih lewat sumbu `wght`.
- **Isi artikel:** 7 Tips berisi pesan atlet (Susy Susanti, Hendra Setiawan, Greysia Polii, Viktor Axelsen), dengan nama atlet di judul. Ada juga 8 Edukasi berisi fakta raket, senar, grip, kok, dan sepatu. Semuanya ditulis dengan kata sendiri dan sumbernya sudah dicek. Untuk mode lokal ada di `seedArticles`. Untuk server, jalankan `supabase/isi_artikel.sql` di SQL Editor; berkas ini aman dijalankan ulang.
- **Hasil:** `flutter analyze` bersih, 309 tes lolos, dan font sudah dicek di emulator.
- **Belum:**
  - menjalankan `supabase/isi_artikel.sql` di server;
  - cek mode gelap di emulator;
  - persetujuan aturan §5a dari tim;
  - pembaruan Figma "Final Design V5" oleh Jason untuk `YbSectionTitle`, `YbListRow`, `YbFormHeader`, ketujuh layar tujuan, dan font baru.

## Pembaruan 5 Desember 2026: bilah kaca gaya iOS di semua layar

Masukan Hanzelius: tab bar belum sesuai HIG, dan semua bilah yang melayang harus kaca seperti bilah judul "Cari PB".

- **Tab bar** (`YbTabBar`): shell memakai `Scaffold(extendBody: true)` sehingga isi lewat di balik kaca; ikon diganti `CupertinoIcons` gaya SF Symbols (garis saat tidak aktif, isi saat aktif). Padding bawah halaman tab memakai `ybScrollBottom(context)`.
- **Kaca seragam:** nilai kaca dipusatkan di `YbGlass` (`theme.dart`): buram 24, latar `bg` 72 %, garis tipis. Dipakai tab bar, bilah judul ringkas, dan `BottomActionBar`.
- **Bilah judul ringkas di semua layar:** `YbCollapsingTitle` sekarang punya `back` untuk layar dorongan. `YbNightLayout` memakai `NestedScrollView`: kepala biru malam ikut tergulir lalu bilah kaca muncul. Layar terang (Bantuan, PB-ku, Info lomba, artikel, formulir, dan lainnya) dibungkus `YbCollapsingTitle(back: true)`.
- **Bar tombol bawah kaca:** `YbGlassBottomLayout(body:, bar:)` di `manage_widgets.dart`, atau `extendBody` untuk `bottomNavigationBar`.
- **Jebakan NestedScrollView:** gulir beranimasi di daftar dalam tidak jalan selama kepala terbuka. Karena itu `YbNightLayout` menutup kepala saat kolom teks aktif, dan tur melompat ke sasaran kalau animasinya gagal.
- **Hasil:** `flutter analyze` bersih, 282 tes lolos (tambahan `tab_bar_test.dart` dan `glass_bars_test.dart`). Perubahan dibagi per anggota tim untuk di-commit (zip di folder `YukBadmin-commit-5des`).

## Pemeriksaan server 5 Desember 2026

Dicek langsung di dashboard Supabase, Midtrans Sandbox, dan Google Cloud:

- **Semua migrasi sudah diterapkan**, termasuk `20261204110000_realtime.sql`: kesepuluh tabel sudah ada di publikasi `supabase_realtime`.
- **Admin:** `blukitosetiawan@gmail.com` dan `kwanhanzelius@gmail.com`. `pius.marioruby@gmail.com` ditambahkan setelah Mario masuk sekali ke app (belum punya akun per 5 Desember). Akun admin harus sudah ada di Supabase Auth sebelum dimasukkan ke `admins`.
- **App jalan di emulator Android** (Windows, Flutter 3.47.9) dengan `env/dev.json`, dan masuk dengan Google berhasil.
- **Edge Function** `baca-catatan`, `buat-pembayaran`, dan `notifikasi-midtrans` sudah ter-deploy. Kode `buat-pembayaran` yang ter-deploy sudah memuat `langganan_toko`.
- **Secret** `GEMINI_API_KEY` dan `MIDTRANS_SERVER_KEY` sudah diisi. `notifikasi-midtrans` menjawab 400 "Data kurang." untuk permintaan kosong, artinya kunci terbaca.
- **Notification URL Midtrans** sudah mengarah ke `.../functions/v1/notifikasi-midtrans`.
- **Auth:**
  - Site URL dan Redirect URL sudah `com.oheb.yukbadmin://login-callback`;
  - provider Google aktif;
  - OAuth consent masih "Testing" dengan tiga test user (Bryan, Hanzelius, Mario). Anggota lain perlu ditambahkan di Google Auth Platform → Audience → Test users supaya bisa masuk dengan Google.
- **Kode undangan toko** `MITRA-YB-2026` ternyata **belum terpakai** di server (catatan 4 Desember keliru). Sejak 5 Desember malam kode undangan tidak dipakai lagi; toko mengajukan kerja sama.
- **Isi server:** artikel 0 dan lomba 0, jadi Beranda belum menampilkan Tips, Edukasi, atau Info lomba sampai admin menulisnya.
- **Tes di Windows:** `flutter analyze` bersih dan 269 tes lolos dengan Flutter 3.47.9. `photo_test.dart` sebelumnya gagal di Windows karena pemisah folder `\`; tesnya sekarang memakai `p.join`.
- **Versi Flutter:** pakai 3.47.x. Di Flutter 3.50, impor `material.dart` dianggap usang (98 info di `flutter analyze`) dan `pubspec.lock` ikut berubah.

## Pembaruan 4 Desember 2026: foto ke Supabase, toko tersinkron, foto profil (belum di-commit)

- **Foto PB dan member sudah lama terunggah** ke `pb-media` di mode Supabase (`ManageNotifier._uploadPhotos`). Yang belum: toko dan foto profil. Keduanya sekarang ditangani.
- **Toko partner tersinkron ke Supabase:**
  - daftar lewat `redeem_partner_invite` (kode diperiksa server, galatnya tampil di halaman Daftarkan toko);
  - profil, produk, stok, dan hapus produk dikirim ke tabel `shops`/`products`;
  - logo, sampul, dan foto produk diunggah ke `toko-media/<id toko>/`;
  - status "Mengirim…/Tertunda" tampil di tab Produk.
  - Mode lokal tidak berubah.
  - **Catatan:** toko yang dulu dibuat di HP dalam mode Supabase tidak ada di server, jadi harus didaftarkan ulang. Kode `MITRA-YB-2026` di server hanya sekali pakai; buat kode baru di tabel `partner_invites` lewat SQL Editor.
- **Langganan toko memakai Midtrans** kalau toko ada di server; ada tombol "Cek status" setelah membayar. Mode lokal tetap demo.
- **Beberapa foto per produk (1–5), seperti toko online:**
  - formulir memakai `PhotoStrip` (tekan foto lain untuk menjadikannya "Utama");
  - halaman produk memakai `PhotoCarousel` yang digeser sendiri, dengan penanda "2/5" dan layar penuh yang bisa diperbesar;
  - kartu Perlengkapan menampilkan foto utama dan "1/5", tanpa bergeser otomatis (sesuai DESIGN.md dan HIG).
  - Data lama dengan satu foto tetap terbaca.
- **Foto profil untuk semua akun:** ditekan di hero Akun (kamera, galeri, hapus). Mode Supabase mengunggah ke bucket baru `profil-media/<id akun>/` dan menyimpan `profiles.avatar_url`.
- **Migrasi baru** `20261204090000_foto_produk_dan_profil.sql` (**belum diterapkan**):
  - `products.photo_urls` (maks. 5);
  - `profiles.avatar_url`;
  - bucket `profil-media` dengan policy folder per akun.
- **Hasil:** `flutter analyze` bersih, 264 tes (saat itu) lolos (tambahan `test/photo_sync_test.dart`, termasuk sinkron toko dengan server tiruan).
- **Migrasi `20261204090000` sudah diterapkan** (dijalankan Hanzelius di SQL Editor). Pemeriksaan sesudahnya menemukan galat dari `20261202110000`: pengunjung tanpa akun tidak bisa membaca produk (`permission denied for function is_shop_owner`). Diperbaiki dengan `20261204100000_perbaikan_produk_anon.sql` (sudah diterapkan, dicek: produk, toko, artikel, dan lomba terbaca tanpa akun).
- **Realtime:** `lib/app/realtime_sync.dart` mendengarkan perubahan pada `join_requests`, `members`, `session_events`, `rsvps`, `attendance`, `dues`, `competitions`, `shops`, `payments`, dan `articles`. Hasilnya, status gabung, kehadiran, iuran, lomba yang baru dibayar, dan langganan toko berubah tanpa membuka ulang halaman.
  - Perubahan beruntun digabung (jeda 400 ms).
  - Mode lokal dan tes tidak membuka koneksi.
  - Migrasi `20261204110000_realtime.sql` (mendaftarkan tabel ke publikasi `supabase_realtime`) **belum diterapkan**.
  - Hasil: 269 tes lolos (tambahan `test/realtime_test.dart`).

## Pembaruan 2 Desember 2026: komunitas dan pendapatan, fase 1–4 (belum di-commit)

**Status server (2 Desember 2026, dicek):**
- **Sudah diterapkan** di project Supabase lewat SQL Editor: ketiga migrasi (`20261202090000`, `20261202100000`, `20261202110000`). Kedua toko yang ada mendapat masa aktif 30 hari.
- **Sudah di-deploy** lewat Dashboard: Edge Function `buat-pembayaran` dan `notifikasi-midtrans` (Verify JWT dimatikan untuk `notifikasi-midtrans`). Uji kosong: `notifikasi-midtrans` menjawab 503 "Belum siap" (secret belum ada), `buat-pembayaran` menolak tanpa login (401).
- **Belum:**
  - secret `MIDTRANS_SERVER_KEY` (diisi Hanzelius sendiri);
  - Notification URL di Midtrans;
  - baris admin: akun admin belum ada di Supabase Auth, jadi masuk dulu sekali ke app dengan `env/dev.json`, lalu jalankan baris di kepala migrasi `20261202090000`;
  - uji bayar Sandbox.

Masukan dosen: YukBadmin harus terasa seperti komunitas dan punya pemasukan. Arah yang disepakati PM:
- **Tidak ada tab baru.** Tips, Edukasi, dan Info Lomba masuk Beranda.
- **Pemasukan:**
  - langganan bulanan toko partner (produk hanya tampil selama langganan aktif);
  - promosi lomba, bayar sekali per lomba lewat formulir.
- **Pembayaran:** Midtrans Sandbox lewat Edge Function. Server key hanya sebagai secret Supabase.
- **Satu mode Admin di app** untuk mengelola semuanya.

**Fase 1 sudah di app:**
- **Peran admin.**
  - Mode Supabase: tabel `admins` dan fungsi `is_admin()`.
  - Mode lokal: `--dart-define=ADMIN_EMAILS=email@kamu`.
  - Admin melihat baris "Admin" di Akun → Peran lain. Rute `/admin/...` ditolak untuk akun lain.
- **Mode Admin:** tab Konten dan Akun.
  - Tulis, ubah, turunkan, tayangkan lagi, dan hapus Tips/Edukasi.
  - Sumber opsional, tetapi nama dan tautan https wajib berpasangan.
- **Pemain:**
  - seksi Tips dan Edukasi di bawah bagian pribadi Beranda, berupa kartu yang digeser dan "Lihat semua";
  - `/artikel?jenis=...` dengan chip topik, dan `/artikel/:id` dengan kartu Sumber (dibuka di browser dalam app);
  - edukasi raket, sepatu, senar, dan grip punya tombol ke Perlengkapan.
- **Isi awal mode lokal:** 10 artikel tulisan tim, tanpa kutipan atau tautan karangan.
- **Migrasi** `20261202090000_admin_dan_artikel.sql` **belum diterapkan**. Setelah diterapkan, tabel `articles` di Supabase masih kosong sampai admin menulis. Akun admin ditambahkan manual lewat SQL Editor (contoh di kepala file migrasi); email admin tidak ditulis di repo.
- **Hasil fase 1:** `flutter analyze` bersih, 223 tes lolos (tambahan `test/content_test.dart` dan `test/admin_test.dart`).

**Fase 2 (Info Lomba + Midtrans) sudah di app:**
- **Pemain:**
  - seksi "Info lomba" paling atas di bagian komunitas Beranda, berupa kartu dengan kotak tanggal;
  - `/info-lomba` daftar lomba yang tayang dan belum selesai, urut terdekat;
  - `/info-lomba/:id` detail dengan tombol "Hubungi penyelenggara" (WhatsApp) dan "Daftar di situs penyelenggara" kalau ada tautan.
  - Lomba yang belum dibayar atau diturunkan hanya bisa dibuka pembuatnya dan admin.
- **Penyelenggara:**
  - "Promosikan lombamu" (di daftar lomba) atau Akun → Lombaku membuka `/info-lomba/promosi`;
  - setelah formulir diisi, detail lomba menampilkan kartu "Menunggu pembayaran" dan "Bayar Rp150.000";
  - mode lokal langsung lunas ("Mode demo"); mode Supabase membuka halaman Midtrans Snap lalu "Cek status".
- **Admin:**
  - tab Lomba (Tayang · Menunggu · Turun · Selesai);
  - "Tambah" untuk lomba gratis yang langsung tayang (tanpa label Promosi);
  - ubah, turunkan (dengan konfirmasi), tayangkan lagi.
- **Server (belum diterapkan dan belum di-deploy):**
  - migrasi `20261202100000_lomba_dan_pembayaran.sql`:
    - tabel `competitions` dan `payments`;
    - trigger yang mencegah penyelenggara menayangkan lombanya sendiri;
    - fungsi `mark_payment_paid`.
  - Edge Function `buat-pembayaran` dan `notifikasi-midtrans`.
  - Langkah pasangnya di `docs/SUPABASE.md`. Kode TypeScript belum dicek dengan Deno (Deno tidak terpasang di laptop ini).
- **Data contoh mode lokal:** 4 lomba fiktif; satu sudah lewat untuk contoh "Selesai".
- **Ditemukan saat tes:** pesan mengambang setelah simpan menutupi tombol bawah halaman berikutnya. Untuk formulir admin (artikel dan lomba), pesan itu dihapus karena hasilnya terlihat di daftar.
- **Sudah (13 Des 2026):** app memakai `flutter_localizations` dengan lokal `id`, dan di iOS tanggal dipilih lewat kalender bawaan sistem (`pickYbDate`, `UIDatePicker` inline di `ios/Runner/AppDelegate.swift`); di Android tetap pemilih Material.
- **Hasil fase 2:** `flutter analyze` bersih, 236 tes lolos (tambahan `test/competition_test.dart`).

**Fase 3 (langganan toko) sudah di app:**
- **Pemain:**
  - Perlengkapan, Saran, Detail toko, dan Detail produk hanya menampilkan toko yang langganannya aktif dan tidak diturunkan.
  - Toko contoh selalu aktif.
- **Toko:**
  - kartu status di tab Produk: "Langganan aktif", "Belum berlangganan", "Langganan berakhir", atau "Toko diturunkan". Tanpa tanggal, sesuai keputusan PM;
  - tombol "Berlangganan/Perpanjang Rp99.000/bulan" menambah 30 hari (dari akhir langganan kalau masih aktif);
  - pemilik tetap bisa melihat pratinjau tokonya walau belum aktif;
  - mengubah profil toko tidak menghapus langganan.
- **Admin:** tab Toko berisi semua toko dengan "Aktif sampai …" / "Langganan berakhir" / "Belum berlangganan", serta tombol Turunkan (dengan konfirmasi) dan Tayangkan.
- **Server (belum diterapkan):**
  - migrasi `20261202110000_langganan_toko.sql`:
    - kolom `subscribed_until` dan `hidden`;
    - RLS toko/produk hanya untuk yang aktif;
    - pemilik tidak bisa mengubah langganannya sendiri;
    - `mark_payment_paid` memperpanjang 30 hari;
    - toko yang sudah ada diberi masa aktif 30 hari supaya tidak langsung hilang.
  - `buat-pembayaran` menerima `langganan_toko`.
  - `seed.sql` mengaktifkan toko contoh.
- **Penting:** toko partner (profil, produk, kode undangan) masih tersimpan di HP, juga dalam mode Supabase. Karena itu langganan toko selalu memakai pembayaran demo (`shopPaymentGatewayProvider`). Midtrans untuk toko baru jalan setelah toko disinkronkan ke Supabase (memakai `redeem_partner_invite` dan tabel `products` yang sudah ada).
- **Hasil fase 3:** `flutter analyze` bersih, 245 tes lolos (tambahan `test/shop_subscription_test.dart`; tes alur toko di `gear_test.dart` sekarang berlangganan dulu sebelum produk muncul di feed).

**Fase 4 (Ringkasan) sudah di app:**
- Atas keputusan PM, Ringkasan **bukan tab sendiri**. Isinya ada di Akun mode Admin, supaya mode Admin tetap empat tab: Konten, Lomba, Toko, Akun.
- **Kartu "Ringkasan <bulan>":**
  - pemasukan bulan ini (promosi lomba dan langganan toko);
  - jumlah toko tampil, lomba tayang, dan lomba yang menunggu bayar.
- **Subhalaman "Riwayat pembayaran" (`/admin/pembayaran`):** semua pembayaran terbaru dulu, dengan nominal dan status (Lunas, Menunggu, Gagal, Kedaluwarsa).
- **Sumber data:**
  - mode Supabase: tabel `payments`;
  - mode lokal: catatan pembayaran demo di perangkat (`paymentLogProvider`), diberi label "demo" supaya tidak dikira uang sungguhan.
- **Hasil:** `flutter analyze` bersih, 251 tes lolos (tambahan `test/admin_summary_test.dart`).

**Fase berikutnya dan pembagian kerja:**

| Fase | Isi | Pemilik utama | Pendukung |
|---|---|---|---|
| 1. Admin + Konten (selesai di app) | lihat di atas | Bryan (review app), Filemon (terapkan migrasi + cek RLS) | Jason (Figma kartu dan mode Admin), Hanzelius (isi konten + sumber asli), Mario (uji) |
| 2. Info Lomba (selesai di app, server belum dipasang) | lomba di Beranda, tab Lomba admin, formulir promosi + bayar, tabel `payments`, Edge Function Midtrans | Filemon (Edge Function + migrasi) | Hanzelius (akun Midtrans Sandbox + secret), Mario (uji bayar Sandbox) |
| 3. Langganan toko (selesai di app; Midtrans toko menunggu sinkron toko ke Supabase) | status langganan + Perpanjang di Toko, produk toko tidak aktif disembunyikan, tab Toko admin | Filemon (RLS/view) | Bryan (review), Mario (uji) |
| 4. Ringkasan (selesai di app, di Akun admin) | pemasukan bulan ini dan riwayat pembayaran | Bryan (review) | Jason (tata letak angka di Figma) |

**Tugas tetap per orang:**
- **Jason:** layar baru di Figma "Final Design V5".
- **Mario:** daftar uji per fase (alur senang, galat jaringan, layar kecil, mode gelap).
- **Hanzelius:** harga (sementara Rp99.000/bulan untuk toko, Rp150.000/lomba), isi konten, dan SQL admin.

**Catatan App Store:** Apple meminta pembelian promosi di dalam app iOS memakai In-App Purchase. Untuk tugas kuliah dengan Sandbox ini aman; untuk rilis sungguhan, pembayaran dipindah ke situs web.

## Pembaruan 1 Desember 2026

- Dialog, sakelar, tombol "Lihat", nominal rupiah, tombol Google, dan bilah Detail PB diseragamkan (lihat `docs/DESIGN.md`).
- **Daftarkan PB:** tombol "Buat sekarang" di langkah pertama membuat PB dengan nilai awal (semua level, iuran 0, tanpa jadwal); sisanya dilengkapi nanti dari Kelola PB. Galat isian hilang sendiri saat diperbaiki.
- **Penting untuk tim:** app yang dijalankan tanpa `--dart-define-from-file=env/dev.json` memakai mode lokal. Akun, PB, dan data tersimpan di HP saja (hilang saat app dihapus), login Google hanya menampilkan pesan, dan tab Foto tertulis "segera". Selalu jalankan dengan `env/dev.json`.
- Hasil: `flutter analyze` bersih, 206 tes lolos.

## Pembaruan 30 November 2026, bagian 2 (rasa iOS, belum di-commit)

- **Pop up sebelum mode pengurus:** mengetuk "Pengurus" di Akun tanpa PB menampilkan alert "Belum punya PB" (Batal atau Daftarkan PB), bukan langsung membuka formulir.
- **Paket 1 rasa iOS:** transisi halaman Cupertino dan geser kembali di semua platform, kapsul tab bar yang bergeser, riak tinta dihapus (termasuk kotak abu-abu di kategori Perlengkapan), indikator memuat iOS, pesan singkat berupa kapsul mengambang.
- **Paket 2 Perlengkapan:** subjudul dihapus, banner saran jadi satu baris berikon, lima ubin kategori jadi chip berikon yang bisa digeser; produk pertama terlihat tanpa menggulir.
- **Paket 3 judul iOS:** semua judul dan angka besar tegak (tidak lagi miring), dan bilah judul ringkas muncul saat layar tab digulir.
- **Paket 4 satu jalur gabung:** `myJoinsProvider` menyatukan permintaan di app dan PB yang dihubungi lewat WhatsApp. Permintaan di app jadi sumber utama (statusnya dari pengurus, tidak ditandai sendiri) dan menggantikan status WhatsApp untuk PB yang sama. PB tersimpan, Beranda, dan Notifikasi memakai daftar yang sama ("Status gabung"). Detail PB menampilkan "Gabung" sebagai tombol utama dengan "Tanya" di sebelahnya.
- **Belum:** lupa kata sandi masih tombol mati; PB tersimpan dan riwayat dihubungi masih di HP; 76 SnackBar belum diganti alert atau status di layar.
- Hasil: `flutter analyze` bersih, 200 tes lolos.

## Pembaruan 30 November 2026 (masukan Apple HIG)

- **Dropdown jadi pull-down menu iOS** (`YbPullDown`) di Preferensi dan Daftarkan PB (area dan hari), bukan sheet dari bawah.
- **"Arti level" jadi half sheet** yang ditarik ke atas, tanpa tombol X. Label "Level" diberi ikon "?" persis di sebelahnya (`LevelHeading`) di Cari PB dan filter.
- **Chip terpilih tanpa centang**, cukup isi dan garis tepi.
- **Peta PB jadi subhalaman** (`/cari/peta`) dengan tombol kembali di kiri atas; tab Cari PB kembali ke daftar. Tombol kembali di kepala biru malam memakai chevron.
- **Beranda baru** (opsi A, tanpa tabel baru): keadaan hari ini, kalender mini satu minggu, pintasan PB-ku, Iuranku; yang belum punya PB melihat langkah memulai, status permintaan gabung, dan PB tersimpan; pengurus melihat Kas PB-mu. Area, pintasan filter, dan "PB dekat kamu" dihapus dari Beranda karena sudah ada di Cari PB.
- Hasil: `flutter analyze` bersih, 191 tes lolos (tambahan `test/home_test.dart`).

## Pembaruan 29 November 2026 (MVP akhir)

- **Data pengurus tersinkron ke Supabase.** Perubahan di Kelola PB dikirim per langkah (`manage_sync.dart`), dengan status "Mengirim", "Tersimpan", atau "Tertunda" kalau sedang offline. Data diambil ulang saat app dibuka.
- **PB-ku dari server.** `SupabaseMembership` menggantikan data contoh di mode Supabase: jadwal, konfirmasi ikut, pengembalian dana, dan bukti transfer.
- **Permintaan gabung di dalam app.** Pemain mengirim permintaan dari Detail PB, pengurus menekan Terima atau Tolak di dashboard. Yang diterima otomatis tercatat sebagai member. Migrasi `20261129090000_permintaan_gabung.sql` sudah diterapkan.
- **Daftar member opt-in (P8c, P8d) sudah di app.** Detail PB menampilkan member yang menyalakan "Tampilkan profilku". Migrasi `20261129100000_member_publik.sql` sudah diterapkan.
- **Titik lokasi PB** bisa dipilih di pendaftaran dan profil PB, jadi PB baru muncul di peta.
- **Layar pengurus bergaya V5.**
- **Impor catatan dari foto dengan AI** (29 November 2026): tab Foto di Impor catatan mengirim foto ke Edge Function `baca-catatan` (Gemini gratis dari Google AI Studio), hasilnya diperiksa pengurus sebelum disimpan. Cara memasang kunci dan deploy ada di `docs/SUPABASE.md`. Tanpa Supabase, tab Foto tetap "segera hadir".
- **Belum:** login Google (butuh OAuth client), deploy Edge Function `baca-catatan` beserta secret `GEMINI_API_KEY`, dan aktifkan billing Gemini sebelum dipakai pengguna sungguhan (di tingkat gratis Google memakai isi foto untuk meningkatkan produknya), Site URL Supabase masih localhost, akun uji untuk tim.
- Hasil terakhir: `flutter analyze` bersih, 171 tes lolos.

Dokumen ini untuk anggota tim yang melanjutkan pekerjaan. Isinya keputusan yang sudah diambil, apa yang sudah jadi, dan apa yang belum.

## 1. Produk

**YukBadmin**: "Your badminton buddy, from your first game to your home club." Tiga peran dalam satu aplikasi:

| Peran | Fungsi |
| --- | --- |
| Pemain | Cari PB yang cocok, tanya pengurus lewat WhatsApp, simpan PB, lihat perlengkapan dan saran |
| Pengurus PB | Daftarkan PB, kelola member, jadwal, kehadiran, iuran, kirim pengingat, impor catatan lama |
| Toko partner | Profil toko dan produk beserta stok, muncul di tab Perlengkapan |

Tim OHEB: Hanzelius (PM), Bryan Carlie L. S. (Software Engineer), Mario Ruby A. (QA), Filemon Jose H. (Backend), Jason Christopher (UI/UX).

## 2. Keputusan produk (sudah final, jangan diubah tanpa diskusi tim)

- **Tidak ada role admin.** PB hanya komunitas; konten bermasalah dibereskan lewat dashboard database.
- **Satu akun untuk pemain dan pengurus.** Semua masuk sebagai pemain; menu Kelola PB muncul setelah mendaftarkan PB. Toko masuk lewat pintu terpisah di Akun.
- **Gabung PB = menghubungi pengurus lewat WhatsApp, atau mengirim permintaan gabung di app** (ditambahkan 29 November 2026). Pengurus menerima atau menolak di dashboard.
- **Daftar member PB bersifat opt-in** (diubah Hanzelius, 26 November 2026; sebelumnya nama member tidak pernah ditampilkan). Detail PB tetap menampilkan jumlah dan rentang level. Pemain yang menyalakan "Tampilkan profilku ke sesama member" di Akun muncul di daftar member PB beserta profilnya: nama, level, area, hari main, dan gaya main. Jenis member (tetap atau insidental) dan kontak tidak pernah ditampilkan. Pemain yang tidak menyalakannya hanya dihitung ("12 member lain memilih tidak menampilkan profilnya"). Desainnya ada di Figma, halaman "Final Design v2", layar P8c dan P8d. Sudah diterapkan di app per 29 November 2026.
- **Level pemain F sampai S** (F baru mulai, S paling mahir).
- **Jenis member: tetap dan insidental.**
- **Iuran dicatat per sesi per orang**, nominal diisi pengurus. App hanya mencatat status bayar dan membantu mengirim pengingat; **tidak ada pembayaran di dalam app.** Sewa lapangan dan shuttlecock di luar app. **Booking lapangan bukan fokus.**
- **Impor catatan** untuk pengurus: teks dari chat atau Sheets diubah jadi daftar member, pengurus memeriksa dulu sebelum disimpan.
- **Saran perlengkapan memakai aturan, bukan AI.** Alasan tiap saran ditampilkan ke pemain (hasil UAT: pemain baru percaya kalau alasannya jelas). Logikanya ada di `lib/features/gear/data/advisor.dart` dan bisa diganti AI nanti tanpa mengubah layar.
- **Stack:** Flutter + Supabase. AI untuk membaca foto catatan: Gemini (`gemini-3.5-flash-lite`, tingkat gratis) lewat Edge Function (dipilih 29 November 2026).
- **Cara masuk: Google atau email + kata sandi** (diputuskan Hanzelius, 21 November 2026; sebelumnya hanya Google). Tidak ada Apple atau nomor WhatsApp. Verifikasi email **tidak menahan** pengguna: setelah daftar langsung bisa memakai app, pengingat "Email belum diverifikasi" ada di Akun. Login Google memakai OAuth client dari Google Cloud Console yang disambungkan ke Supabase Auth.
  - Catatan kalau app dirilis ke App Store: aturan 4.8 Apple meminta pilihan masuk yang setara privasinya kalau app memakai login pihak ketiga seperti Google. Untuk tugas kuliah ini tidak masalah; untuk rilis publik, cek lagi apakah perlu "Sign in with Apple".

## 3. Struktur kode

```
lib/
  main.dart                 Titik masuk, membuka cache, tema terang/gelap, router
  app/
    theme.dart              Palet terang dan gelap (YbPalette), warna aktif (YbColors), teks (YbText), radius, tema Material
    theme_mode.dart         Pilihan tampilan: ikuti sistem, terang, gelap
    router.dart             Semua rute (go_router) dan aturan redirect per peran
    tours.dart              Isi tur pemain dan tur pengurus, kunci bagian yang disorot (TourKeys), status tur pemain
  core/data/local_store.dart  Cache lokal (shared_preferences) dan kunci cache
  core/widgets/             Komponen umum: YbCard, YbTag, YbChoiceChip, YbEmptyState, CourtArt,
                            foto (photo.dart: PhotoPicker, YbPhoto, PhotoCircle, PhotoStrip, PhotoGallery),
                            sampul (covers.dart: PbCover, ProductImage),
                            tur (tour.dart: startTour, TourBanner, overlay sorotan)
  features/
    auth/                   Layar Masuk dan Preferensi
    home/                   Beranda pemain dan tab bar pemain
    account/                Halaman Akun (pintu ke Kelola PB dan Kelola toko)
    pb/                     Cari PB, filter, detail PB, tanya pengurus, PB tersimpan, penjelasan level
    club/                   PB-ku: sisi member (jadwal, konfirmasi ikut, Iuranku, bukti transfer)
    manage/                 Semua fitur pengurus PB
    gear/                   Tab Perlengkapan, detail produk, detail toko, saran perlengkapan
    shop/                   Semua fitur toko partner
test/                       widget_test (logika filter), player_flow_test, manage_test, gear_test,
                            map_test, cache_test, photo_test, theme_test, club_test (PB-ku, bukti transfer, pengurus PB),
                            tour_test (tur pemain dan pengurus)
```

Tiap fitur dibagi `data/` (model, repository, logika murni), `state/` (provider Riverpod), dan `pages/` (layar).

**Sumber data saat ini.** Data pengguna disimpan di cache lokal perangkat (`shared_preferences`, lihat `core/data/local_store.dart`), jadi tidak hilang saat app ditutup. Data contoh (PB dan toko seed) tetap di kode. Tiap notifier membaca cache di `build()` dan menyimpan otomatis lewat `listenSelf`. Cache rusak diabaikan supaya app tetap bisa dibuka. Saat Supabase masuk, cache ini bisa diganti tanpa mengubah layar. Tes memakai `MemoryLocalStore` (bawaan `localStoreProvider`).

| Data | Tempat |
| --- | --- |
| PB contoh | `SeedPbRepository` di `pb/data/pb_repository.dart` |
| Toko dan produk contoh | `SeedGearRepository` di `gear/data/gear_repository.dart` |
| PB milik pengguna, member, sesi, iuran, konfirmasi ikut, bukti transfer, pengurus lain | `ManageNotifier` di `manage/state/manage_providers.dart` |
| PB tempat pengguna jadi member (PB-ku) | `MembershipNotifier` di `club/state/club_providers.dart`; data awal dari `SeedMembershipRepository` (akun demo jadi member PB Smash Surabaya). Cache per akun (email) |
| Toko milik pengguna dan produknya | `OwnShopNotifier` di `gear/state/gear_providers.dart` |
| Akun masuk, preferensi, PB tersimpan | `SessionNotifier` (`signInDemo()`, akun contoh), `PreferencesNotifier`, `SavedNotifier` di `pb/state/providers.dart` |
| Pilihan tampilan | `ThemeModeNotifier` di `app/theme_mode.dart` |
| Status tur | `PlayerTourSeenNotifier` di `app/tours.dart`, `ManagerGuideSeenNotifier` (tur pengurus) di `manage/state/manage_providers.dart` |
| Foto | Berkas disalin ke folder dokumen app (`foto/`); model hanya menyimpan path-nya (`logoPath`, `photoPaths`, `photoPath`, `coverPath`) |

## 4. Layar yang sudah jadi

Kode layar Figma ditulis di komentar tiap kelas halaman (misalnya `/// K9 Iuran sesi.`).

| Bagian | Layar | Rute |
| --- | --- | --- |
| Member | PB-ku (P18), halaman PB untuk member: jadwal, konfirmasi ikut, Iuranku, cara bayar (P19, P20) | `/pb-ku`, `/pb-ku/:pbId` |
| Pemain | Masuk (P1), Preferensi (P2), Beranda (P3), Cari PB daftar (P4) dan peta (P5, tombol "Peta"/"Daftar" di tab yang sama), Filter (P6), PB tersimpan (P7), Detail PB (P8+P9 digabung), Tanya pengurus (P10), Akun (P14) | `/masuk`, `/preferensi`, `/beranda`, `/cari`, `/tersimpan`, `/pb/:id`, `/akun` |
| Perlengkapan | Feed (P16), Detail produk (P17), Detail toko (P13), Saran (P11), Hasil saran (P12) | `/perlengkapan`, `/produk/:id`, `/toko/:id`, `/saran` |
| Pengurus | Daftarkan PB 3 langkah (K1–K3), Dashboard (K4), Tur pengurus (baru, bukan dari Figma), Member (K5), Tambah/detail member (K6), Jadwal (K7), Buat sesi (K15), Kehadiran (K8), Iuran sesi (K9) dengan Cek bukti transfer (K19), Kirim pengingat (K10), Impor catatan (K11–K13), Profil PB (K14), Pengurus PB dan Undang pengurus (K17, K18), Lihat sebagai member (K20, K21) | `/daftar-pb`, `/kelola/...` (termasuk `/kelola/pengurus`, `/kelola/lihat-member`), `/member/...`, `/sesi/:id/...`, `/impor` |
| Toko | Daftarkan toko (T1), Profil toko (T2), Produk (T3), Tambah/ubah produk (T4) | `/daftar-toko`, `/toko-saya/...` |

Rute pengurus dan toko dilindungi di `router.dart`: kalau belum punya PB atau toko, pengguna diarahkan ke halaman pendaftarannya.

Semua layar dari Figma sudah dibangun.

### V5 untuk Detail PB dan layar pengurus (28 November 2026, belum di-commit)

- Komponen baru di `yb_brand.dart`: `YbNightHeader`, `YbNightLayout`, `YbNightPill`, `YbNightTextButton`. Kepala Riwayat transaksi dan Notifikasi ikut memakai `YbNightHeader`.
- Detail PB mengikuti Figma P8/P9 (lihat DESIGN.md §5). Tombol bagikan dari Figma belum dibuat karena belum ada paket berbagi.
- Beranda pengurus memakai hero berbusur; tab Member, Jadwal, Iuran dan semua layar tujuan pengurus memakai kepala biru malam. Form tetap terang.
- Bug lama yang ikut diperbaiki: menutup Kirim pengingat saat semua iuran lunas memicu galat `ref` setelah unmount; tombol "Isi dengan contoh" di Impor meluber 65 px di layar 320 dengan teks 1,3.
- Halaman PB-ku sisi member masih memakai `PageHeader` terang (di luar cakupan).
- Tes: 159 lolos (`night_header_test.dart` dan `manage_v5_test.dart` baru). Dicek di simulator iPhone 17 mode terang: Detail PB (atas dan tergulir), dashboard, Member, Jadwal, Kehadiran. Mode gelap belum dicek di simulator.

### Supabase tahap 1 (27 November 2026)

Project `nbmssaxkvrobuuvttjlf` sudah berisi skema, hak akses, dan data contoh. App memakai Supabase kalau dijalankan dengan `--dart-define-from-file=env/dev.json`; tanpa itu tetap memakai data lokal. Yang sudah lewat Supabase: daftar, masuk, keluar (Supabase Auth), preferensi di tabel `profiles`, daftar PB beserta jadwalnya, serta toko dan produk. Data pengurus dan member masih lokal (tahap 2). RLS per peran ditulis 28 November 2026 di `supabase/migrations/20261128090000_rls_per_peran.sql` lolos 42 uji lokal, dan sudah dijalankan di project pada 28 November 2026 (15 tabel ber-RLS, 40 policy tabel, 5 policy storage; pengunjung tetap bisa membaca PB, toko, dan produk). Cara setup dan tabel hak per peran ada di [docs/SUPABASE.md](SUPABASE.md).

### Revisi DEPD: Beranda, tiket, dan toko partner (27 November 2026)

- **Beranda**: sapaan "Halo, … / Siap *smash* minggu ini?" dengan garis lapangan samar, strip angka (sesi 7 hari ke depan, jumlah PB-ku, main bulan ini dari catatan hadir), lalu **Jadwalmu**: tiket semua sesi mendatang dari semua PB-ku, bisa digeser ke samping (`lib/features/club/pages/session_ticket.dart`). Kalau belum ada sesi, muncul keterangan dan tautan ke PB-ku.
- **Latihan rutin** adalah jadwal mingguan PB. Satu PB bisa punya 0, 1, atau lebih sesi per minggu; semuanya kini tampil sebagai tiket, tidak lagi hanya satu sesi dari PB pertama.
- **Tombol ikut disederhanakan**: pasangan besar Ikut/Tidak ikut di Beranda diganti satu tombol kecil "Ikut" atau label status. Batal ikut tetap dari halaman PB-ku (aturan pembatalan dan pengembalian tetap berlaku di sana).
- **Tiket dengan foto PB tipis** dipilih tim; PB tanpa foto memakai garis lapangan.
- **Aksen sporty** di komponen bersama: garis limau di judul seksi, tab aktif biru malam dengan ikon limau.
- **Toko partner dipisah dari pengguna biasa**: peran "Toko partner" di Akun hanya muncul untuk akun yang sudah punya toko. Pengguna lain melihat "Punya toko perlengkapan?" yang meminta **kode undangan** dari tim (`lib/features/shop/data/partner_invite.dart`, kode contoh `MITRA-YB-2026`). Kontak tim menyusul saat rilis.
- Belum dicek di simulator. Tes: 129 lolos, termasuk tiket semua sesi, tombol Ikut, dan kode undangan toko.

### Akun lokal (27 November 2026, revisi DEPD)

Masukan tim: Google selalu masuk sebagai Bryan, email apa pun bisa masuk, verifikasi tidak terkirim, dan preferensi muncul tiap kali masuk. Tim memilih **akun lokal dulu**, Supabase Auth menyusul.

- Akun disimpan di HP (`lib/features/auth/`): daftar menolak email yang sudah ada, masuk menolak email yang belum terdaftar dan kata sandi yang salah, dengan pesan yang menjelaskan. Kata sandi disimpan sebagai hash SHA-256 dengan salt (paket `crypto`), bukan teks asli.
- Akun contoh `bryan@contoh.id` (kata sandi ada di `local_accounts.dart`) tetap ada untuk demo, dan hanya akun ini yang punya data PB-ku contoh.
- "Atur preferensi mainmu" hanya muncul sekali per akun, setelah diisi atau dilewati.
- "Lanjut dengan Google" tidak lagi masuk ke akun contoh; tombolnya memberi tahu bahwa Google menunggu server. Banner "Email belum diverifikasi" di Akun tidak lagi punya tombol "Kirim ulang" yang tidak mengirim apa pun.
- **Bukan pengaman:** akun hanya ada di satu HP dan siapa pun yang memegang HP bisa membuat akun. Google, verifikasi email, dan lupa kata sandi baru bisa dibuat setelah Supabase Auth.
- Tes: `test/auth_test.dart` (9 tes) dan `test/test_helpers.dart`; tes lain masuk lewat form email. 129 tes lolos.

### Final Design v4 di app (27 November 2026, front end saja, belum di-commit)

Acuan tampilan sekarang halaman Figma **"Final Design v4"** (node `654:3932`). Arah desainnya ditulis ulang di [DESIGN.md](DESIGN.md). Data tetap di memori; belum ada Supabase.

- **Tema baru** (`theme.dart`): palet "YukBadmin Warna v3" terang dan gelap (biru malam `#244B76`, hijau limau `#D5E88A`), huruf Inter, radius 8/14/22/pil, token baru `onError`, `onNight`, `pending`, `warning`.
- **Komponen baru** (`yb_widgets.dart`): `YbPageTitle`, `YbSectionTitle`, `YbGroup` + `YbListRow`, `YbSegmented`, `YbTabBar` (pil mengambang), chip terpilih dengan centang, kotak level bulat. `PageHeader` jadi bilah navigasi iOS (kembali, judul tengah, satu aksi). `AmountTile` dihapus.
- **Layar yang dirombak:** Masuk (P1, "Lanjut dengan Google" + "Masuk dengan email"), Beranda (P3), Cari PB (P4), Detail PB (P8), Akun (P14, satu layar untuk pemain, pengurus, dan toko), Bantuan (P26, baru), PB-ku member (P19–P28), Perlengkapan (P16), Dashboard (K4), Member (K5), Jadwal (K7), Iuran (K9), Pembatalan (K24). Layar lain ikut berubah lewat tema.
- **Fitur baru dari v4:**
  - Sistem iuran (K22): bayar sebelum main, setelah main harga tetap, atau dihitung per orang (match + kok), dengan batas pembatalan dan pengingat. Rute `/kelola/sistem-iuran`.
  - Pembatalan dan pengembalian (K24, P23, P25): member batal ikut; kalau sudah bayar dan masih di atas batas jam, uang dikembalikan; kalau lewat batas, member bisa mengajukan dengan alasan; pengurus menyetujui, menolak, atau menandai sudah dikembalikan (dengan "Batalkan"). Rute `/kelola/pembatalan`.
  - Catat pemakaian dan kirim tagihan (K23, K23b, K23c) untuk sistem per orang: per pemain atau per match (4 pemain). Rute `/sesi/:id/pemakaian`, `/sesi/:id/tagihan`. Masuk dari Jadwal ("Pemakaian"), Iuran ("Perlu ditindak"), dan Iuran sesi.
  - Masuk dengan email (P1a): Masuk/Daftar, validasi nama, email, dan kata sandi minimal 8 karakter. Akun baru ditandai belum terverifikasi sampai Supabase Auth dipasang; "Lupa kata sandi" menunggu server. Rute `/masuk/email`.
  - Privasi profil (Akun), tombol "Tanya <pengurus>" di PB-ku.
- **Pindah rute:** Profil PB (`/kelola/profil`) dan Profil toko (`/toko-saya/profil`) sekarang layar dorongan dari Akun, bukan tab. Tab pengurus: Beranda, Member, Jadwal, Iuran, Akun. Tab toko: Produk, Akun.
- **Tur:** ajakan tur tetap di Beranda dan dashboard (gaya v4); tombol "?" di dashboard dan "Tur aplikasi" di Akun mengulang tur. Balon tur pindah ke bawah layar kalau bagian yang disorot terlalu besar.
- **Layar sekunder dicocokkan dengan frame v4** (27 November, lanjutan):
  - Preferensi (P2): tanpa titik progres, "Lewati" berupa teks, hari berupa kotak, label level memakai rentang ("Menengah · D–C"). Rentang mengikuti pembagian di Saran, bukan "D–B"/"A–S" di Figma, supaya sama di semua layar.
  - Filter (P6): kotak level F–S sama lebar, jenis member tiga tombol sama lebar, "Waktu dan hari" digabung, Reset berupa teks.
  - PB tersimpan (P7): bagian baru **"Sudah kamu hubungi"**. App mencatat PB yang dibuka lewat "Buka WhatsApp" (`contactedProvider`, tersimpan di HP). Status balasan pengurus tidak ditampilkan karena tidak bisa diketahui tanpa server.
  - Daftarkan PB (K1–K3): judul besar, bilah progres tiga bagian, langkah 3 menampilkan pratinjau kartu seperti di Cari PB lalu ringkasan yang bisa ditekan untuk mengubah.
  - Kehadiran (K8): ringkasan Dicek hadir / Bilang ikut / Member, daftar berkelompok dengan avatar, tombol "Simpan N hadir" (nonaktif kalau belum ada yang dicentang).
  - Impor catatan (K11, K13): pilihan Chat atau teks / Foto (segera), kartu tips, hasil dalam daftar berkelompok dengan ikon peringatan, "Ulangi dari awal". Pilihan "Poster" digabung ke "Foto (segera)".
  - Saran (P11, P12): pertanyaan bernomor, kotak info, kartu "Paling cocok" dengan skor 3/3, lalu "Pilihan lain". Pertanyaan anggaran dan tinggi/berat di Figma belum dibuat karena aturan saran belum memakainya.
  - Produk toko (T3): judul besar, cari berbentuk pil, daftar berkelompok. Label stok "Ready" diganti "Tersedia". Tombol "Beralih ke mode pemain" dihapus dari Produk dan Profil toko; beralih lewat Akun.
- **Bug yang ikut diperbaiki:** form Daftarkan PB, Masuk dengan email, Tambah member, dan Tambah produk memakai `ListView`, jadi kolom yang belum terlihat tidak ikut divalidasi (nomor WhatsApp kosong bisa lolos). Sekarang memakai `SingleChildScrollView` supaya semua kolom selalu dicek.
- **Tes:** 87 tes lolos, `flutter analyze lib test` bersih. Ditambah tes daftar dengan email dan tes "Sudah kamu hubungi". Belum dicek di simulator.
  - Detail toko (P13): header biru malam dengan logo, nama, dan kecamatan; tombol "Tanya stok via WhatsApp" langsung di bawahnya; Google Maps dan jam buka dalam daftar berkelompok.
  - Detail produk (P17): gambar penuh di atas dengan tombol kembali mengambang, label stok "Tersedia/Habis menurut toko" (stok diisi toko sendiri, jadi tidak diklaim pasti), harga besar, kartu toko, dan catatan "Beli dan cek stok lewat WhatsApp toko".
  - Daftarkan toko (T1) dan Tambah/ubah produk (T4): tombol kembali dan judul besar seperti layar lain; hapus produk memakai ikon merah.
- **Belum:** verifikasi email (M1–M5) dan atur ulang kata sandi menunggu Supabase Auth. Pertanyaan anggaran dan tinggi/berat di Saran belum dibuat. Semua perubahan v4 belum dicek di simulator.

### Pembaruan front end 20–21 November 2026 (menunggu persetujuan tim)

Fokusnya alur penuh tanpa backend, disesuaikan dengan Figma "Final Design" (`170:2`). Sudah dicoba di simulator iPhone 17 (21 November 2026): peta, pilih pin, "Cari di area ini", Akun, mode gelap, pilih foto dari galeri iOS, dan data tetap ada setelah app dibuka ulang. Layar pengurus dan toko dicek lewat render tes dalam mode terang dan gelap, belum ditekan satu per satu di simulator.

- **Peta PB (P5)**, `pb/pages/map_page.dart` (`PbMapView`). Mengikuti Figma: peta adalah tampilan di tab Cari PB (tombol "Peta" dan "Daftar"), dengan kolom cari dan chip filter yang sama. Pin berikon kok; pin terpilih merah dengan label nama, dan kartu PB muncul di bawah. Setelah peta digeser, tombol "Cari di area ini" menyaring PB di area yang terlihat. Ubin OpenStreetMap lewat `flutter_map`, tanpa kunci API. Tes mematikan ubin lewat `mapTilesEnabledProvider`.
  - Izin `INTERNET` ditambahkan ke manifest Android utama (sebelumnya hanya di debug, jadi build rilis tidak bisa memuat peta dan font Google).
  - Server ubin OpenStreetMap punya batas pemakaian. Aman untuk tugas kuliah; untuk rilis publik pindah ke penyedia ubin dengan kunci sendiri.
  - PB yang didaftarkan lewat app belum punya titik lokasi, jadi tidak muncul di peta (disebut di petunjuk bawah peta). Pin yang berdekatan bisa saling menutupi; belum ada cluster.
- **Tur pemain dan tur pengurus** (menggantikan halaman panduan 5 slide). Lihat "Revisi tampilan" di bawah.
- **Akun (P14)** mengikuti Figma: PB tersimpan, Preferensi main, bagian "Tampilan", dan "Peran lain" (Pemain "Sedang aktif", Pengurus PB "Beralih"/"Daftarkan PB", Toko partner "Masuk"/"Daftarkan toko").
- **Isian dari Figma**: tahun berdiri (K1, K14), pakai tes level (K2, K14; tampil sebagai tag di detail PB), jenis sesi Latihan rutin/Sparing/Main bareng (K15), kartu sesi hari ini bergaris merah (K7).
- **Cache lokal**: lihat "Sumber data saat ini" di atas.
- **Foto tanpa backend** (`image_picker`, disalin ke folder app): logo PB (K1, K14), foto PB sampai 6, foto pertama jadi sampul (K14), galeri di detail PB (P8), foto member (K6), logo dan sampul toko (T1, T2, tampil di P13 dan P17), foto produk (T4, tampil di feed, detail, dan saran). Menghapus foto selalu minta konfirmasi. Kalau akses kamera/galeri ditolak, muncul pesan cara memperbaikinya. Teks izin iOS sudah ada di `Info.plist`.
- **Dark theme**: palet gelap di `YbPalette.dark`. `YbColors` sekarang getter yang membaca palet aktif, jadi **tidak bisa dipakai di dalam `const`**. Saat tema berubah, `YukBadminApp` membangun ulang semua widget tanpa menghilangkan isian. Pilihan "Ikuti sistem / Terang / Gelap" ada di Akun dan tersimpan. Token baru: `night` (latar yang tetap gelap, misalnya hero dashboard), `onAccent` (teks di atas kuning), `warning`/`warningSoft` (pengganti kode warna oranye yang sebelumnya ditulis langsung).

### Revisi tampilan 21 November 2026 (masukan Hanzelius)

- **Kartu PB-ku di Beranda dan PB-ku** (`club/pages/club_pages.dart`). Judul "PB-ku" di luar kartu dengan tautan "Lihat"; di kartu ada kotak tanggal (RAB / 18 / Nov), judul sesi, jam dan nama PB, garis pemisah, lalu **satu ajakan saja** (`clubNextAction`): "Jawab n sesi mendatang", lalu "Bayar n iuran", lalu "n bukti menunggu dicek", lalu "Semua beres".
- **Hasil saran (P12)**. "Berdasarkan" jadi chip, tombol jadi "Ubah", dan kotak penjelasan panjang diganti satu baris "Kenapa saran ini?" yang membuka sheet berisi poin bernomor (judul + satu kalimat). Isi aturannya di `racketMethod`/`shoeMethod` (`gear/data/advisor.dart`), sekarang berbentuk judul dan isi. Keputusan "alasan saran ditampilkan" tetap dipegang.
- **Tur di halaman asli** (`core/widgets/tour.dart`, `app/tours.dart`). Layar digelapkan kecuali bagian yang disorot, balon berisi langkah, judul, satu kalimat, dan tombol Lewati/Lanjut. Tur pindah tab sendiri.
  - **Tur pemain**, dimulai dari kotak "Baru di YukBadmin?" di Beranda atau Akun → "Tur aplikasi": cari PB → filter → saran perlengkapan → PB-ku → berhenti di "Peran lain" dengan ajakan "Punya PB? Daftarkan PB" (atau "Kamu juga pengurus" kalau sudah punya PB).
  - **Tur pengurus**, hanya jalan kalau kotak "Baru jadi pengurus?" di dashboard (atau tombol tanda tanya) ditekan: member → catat kehadiran (atau Buat sesi kalau belum ada sesi) → tab Iuran (tandai lunas, cek bukti, pengingat) → Pengurus PB → Lihat halaman.
  - Status kedua tur disimpan terpisah di cache. Akun dan Profil PB memakai `SingleChildScrollView` (bukan `ListView`) supaya bagian bawahnya bisa disorot.
  - Halaman `ManagerGuidePage` dan rute `/kelola/panduan` dihapus.

### Fitur UAT "menunggu backend", versi tanpa backend (21 November 2026)

Empat revisi UAT yang tadinya menunggu backend sudah dibuat di front end dengan data lokal. Layar dan alurnya sudah final; yang belum hanya sinkron antar-HP (butuh Supabase). Keputusan produk tetap dipegang: gabung PB tetap lewat WhatsApp, nama member lain hanya tampil kalau pemain itu memilih menampilkan profilnya (opt-in, lihat Keputusan produk), dan pembayaran tetap di luar app.

- **Beberapa pengurus per PB** (`manage/pages/managers_page.dart`, K17/K18). Profil PB → "Pengurus PB": pemilik dan pengurus lain, undang lewat WhatsApp (nama + nomor, nomor ganda ditolak), kirim ulang, batalkan/keluarkan dengan konfirmasi. Status "Menunggu diterima" baru bisa jadi "Aktif" setelah ada server.
- **Hanya pengurus yang bisa mengedit.** Tampilan member (`club/pages/club_view.dart`) tidak punya kontrol ubah sama sekali, ada catatan bahwa jadwal dan iuran diatur pengurus. Aturan siapa bisa apa ditampilkan di halaman Pengurus PB; penegakannya nanti lewat Row Level Security.
- **Member melihat jadwal dan konfirmasi ikut.** Pemain: Beranda (kartu PB-ku) dan Akun → PB-ku → halaman PB (P18/P19). Pengurus melihat "Konfirmasi member: x ikut · y tidak ikut" di Jadwal dan dashboard, dan saat mencatat kehadiran yang konfirmasi ikut sudah dicentang (K7, K8).
- **Status iuran terlihat oleh member** (Iuranku): belum bayar, menunggu dicek, ditolak (dengan alasan), lunas. Cara bayar diisi pengurus di Profil PB (isian baru "Cara bayar iuran", `Pb.paymentInfo`).
- **Lunas dari bukti transfer.** Member mengirim foto bukti → pengurus melihat "x bukti transfer menunggu dicek" di dashboard dan tombol "Cek bukti" di Iuran sesi → Setujui (jadi lunas, bisa dibatalkan dari snackbar) Uangnya kurang (sisanya ditagih, member menambah bukti), atau Tolak dengan alasan (member bisa kirim ulang). Pengecekan manual oleh pengurus; otomatis penuh butuh integrasi bank/pembaca bukti. Yang sudah mengirim bukti tidak ikut dikirimi pengingat.
- **Satu HP, dua sisi.** Karena belum ada server, pengurus bisa membuka "Lihat sebagai member" (dashboard) untuk mencoba sisi member PB-nya sendiri; jawaban dan bukti dari pratinjau tercatat atas nama member itu. PB-ku milik akun demo memakai data contoh PB Smash Surabaya; pengurusnya ada di HP lain, jadi bukti di sana tetap "Menunggu dicek".
- `openWhatsApp` sekarang mengembalikan `false` (bukan melempar galat) kalau WhatsApp tidak bisa dibuka.

### Figma: halaman "Implementasi Nov 2026"

Di file Figma tim ada halaman baru "Implementasi Nov 2026" (node `430:4`) yang memuat semua layar seperti di app sekarang. Halaman "Final Design" tidak diubah.

- Semua 35 layar Final Design disalin dengan susunan baris yang sama. K4 Dashboard diberi kartu "Baru jadi pengurus?" dan tombol panduan, kartu impor memakai teks app. P14 Akun diberi bagian "Tampilan".
- Baris y=5000 (dulu K16 Panduan pengurus): sekarang frame tur, "Tur pemain 1–5" di kiri dan "Tur pengurus 1–5" di kanan. Tiap frame adalah salinan layar asli dengan lapisan gelap, sorotan, dan balon; tombol Lanjut/Lewati/Selesai tersambung.
- Semua layar bisa digulir di prototype. Layar yang punya tab bar atau bar tombol bawah dibagi dua: frame "Konten gulir" (isi, bisa digulir) dan bar di bawahnya dalam alur biasa, bukan melayang, jadi tab bar selalu terlihat. P19 atas/bawah dan K14 bawah sudah digabung ke satu layar.
- **Figma lebih dulu dari app (21 November 2026):** atas permintaan Hanzelius, kotak ajakan tur dihapus dari P3 (Beranda) dan K4 (dashboard), dan jarak antarblok di P3 dirapikan (24 px sebelum judul seksi). Tur pemain dimulai dari Akun → "Tur aplikasi"; tur pengurus dari tombol tanda tanya di dashboard atau menu baru "Tur pengurus" di Profil PB (K14). **App belum disamakan**: di app, `TourBanner` masih tampil di Beranda dan dashboard, dan menu "Tur pengurus" di Profil PB belum ada.
- Set lengkap mode gelap di sebelah kanan (awalan "Gelap ·"), memakai mode variabel "Gelap" yang ditambahkan ke koleksi "YukBadmin Color", beserta variabel baru `night` dan `on-accent`.
- Semua link prototype mengarah ke layar di halaman ini. Ada 14 flow (7 terang, 7 gelap). Chip Tampilan di Akun berpindah antara Akun terang dan gelap.
- Beberapa warna di Final Design masih ditulis langsung, tidak diikat ke variabel (misalnya hero Beranda dan chip filter Peta). Di set gelap sudah diikat; di Final Design belum.
- Isi layar disamakan dengan app per 21 November 2026: K9 iuran per sesi dan bagian "Bayar di muka"; K10 pengingat per penerima (WhatsApp / Salin pesan) tanpa jadwal kirim; K11 impor dari teks; K12 diganti keadaan "Baca foto catatan belum tersedia"; K13 "Periksa hasil"; P11 tanpa tinggi/berat; P12 "Cocok x dari y", alasan, cara saran dibuat, serta senar dan tarikan; K7 tombol Catat kehadiran dan Iuran; K15 isian Buat sesi seperti app; serta teks tombol di P8–P10, P13, P16, P17, K8, dan T2.
- Baris baru "Member dan pengurus" (y=6000), dibuat 21 November 2026 sesuai app: P18 PB-ku, P19 PB-ku atas dan bawah, P20 bukti terkirim, K17 Pengurus PB, K18 Undang pengurus (sheet), K19 Cek bukti transfer (sheet) dan versi menolak, K20 Lihat sebagai member, K21 Pratinjau, K14 Profil PB bagian bawah (cara bayar dan pintu ke Pengurus PB). Layar lama yang ikut berubah: P3 (kartu PB-ku), P14 (menu PB-ku), K4 (kartu bukti transfer, menu Pengurus dan Lihat sebagai member; kartu impor disembunyikan karena PB sudah punya member), K7 (jumlah konfirmasi), K8 (sudah dicentang), K9 (tombol Cek bukti). Set gelap dibuat ulang dari set terang setiap kali set terang berubah.
- Masuk dan daftar, dibuat 21 November 2026 di Figma saja (**app belum**). P1 Masuk punya "Lanjut dengan Google" (gaya resmi Google), "Masuk dengan email", dan tautan "Daftar".
  - **Google (G1–G4, y=8000):** pilih akun → izin (pertama kali saja) → "Masuk…" (pindah otomatis setelah 1,2 detik ke Preferensi) → atau "dibatalkan" kembali ke P1. Ini hanya gambaran alur: di app sungguhan layar pilih akun dan izin dibuat oleh Google, tidak perlu didesain tim (ada catatan di bawah tiap frame).
  - **Masuk dengan email per sentuhan (M1–M5, y=8000):** kosong → ketik email (dengan keyboard) → ketik kata sandi → terisi (tombol aktif) → memuat → Beranda. Prototype Figma tidak bisa menerima ketikan sungguhan, jadi mengetik disimulasikan dengan sentuhan.
  - **Daftar per sentuhan (D1–D8, y=9000):** kosong → nama → email → kata sandi → galat isian ("Format email belum benar", "Kata sandi minimal 8 karakter") → diperbaiki → centang syarat → memuat → Preferensi.
  - **Lainnya (y=7000):** galat "Email atau kata sandi salah", "Email ini sudah terdaftar", Lupa kata sandi, "Cek email kamu", Buat kata sandi baru, dan Akun dengan pengingat "Email belum diverifikasi".
  - Komponen **Keyboard** (properti teks "Aksi": Lanjut/Masuk/Selesai) dipakai di semua layar yang sedang mengetik.
- Catatan perawatan Figma: set gelap dibuat ulang dari set terang (salin, mode "Gelap", petakan warna, sambung ulang link). Setelah itu, lapisan "Latar redup" di set gelap harus diikat ke `night`, bukan `ink`, supaya sheet tetap menggelapkan layar.
- Revisi tampilan 21 November juga sudah di Figma: P3 (ajakan tur, kartu PB-ku baru), P18, P12 (chip, "Kenapa saran ini?", "Ubah"), P14 ("Tur aplikasi"), K4 (ajakan tur), K14 (tombol "Lihat halaman" sesuai app). Sekarang ada 488 link prototype dan 14 flow (7 terang, 7 gelap), termasuk "Pemain: masuk dan daftar", "Tur pemain", "Tur pengurus", dan "Member: PB-ku".
- Satu perbedaan yang tersisa: di app, Buat sesi (K15) adalah sheet di atas Jadwal, sedangkan di Figma tetap satu layar penuh.

### Arah desain baru (22 November 2026)

Tampilan lama dinilai terlalu polos. Arah baru ("sporty energik, tetap hangat") ditulis di [docs/DESIGN.md](DESIGN.md), dibaca sebelum mengubah tampilan. Sumbernya Web Interface Guidelines dari Vercel (diterjemahkan ke Flutter), dan pola dari DESIGN.md Nike, Airbnb, Spotify; tidak ada identitas merek yang disalin.

- Figma, langsung di halaman **"Implementasi Nov 2026"** (atas permintaan Hanzelius, tidak di halaman terpisah): P1 Masuk, P3 Beranda, P4 Cari PB, P8 Detail PB, K4 Dashboard, dan P14 Akun sudah memakai desain baru, menggantikan versi lamanya di posisi yang sama. Semua link ke layar itu dialihkan, tombol di layar baru disambung ke layar lain seperti sebelumnya, frame tur yang memakai layar itu dibangun ulang, dan set gelap dibuat ulang (518 link, 14 flow).
- Komponen desain baru ada di papan **"Komponen desain baru"** (y=10200, hanya mode terang): tombol pil utama/kedua/gelap, chip aktif/biasa, judul seksi berlabel kapital, papan skor, kartu PB berfoto kecil dan besar, tab bar pemain dan pengurus, gaya efek "Bayangan/Kartu" dan "Bayangan/Lembar".
- **Seluruh halaman Implementasi sudah memakai gaya baru** (22 November 2026): semua tombol jadi pil, chip aktif terbalik (gelap), kartu memakai radius besar dan efek "Bayangan/Kartu", kolom isian `radius/md`, dan semua tab bar lama diganti komponen tab bar baru dengan link yang sama. Isi, alur, dan link dari semua revisi tetap. Kesepuluh frame tur dan Akun "email belum diverifikasi" dibangun ulang dari layar baru. Set gelap dibuat ulang: 554 link, 14 flow, tidak ada link yang keluar halaman. Halaman Lo-Fi, Hi-Fi, dan Final Design tidak disentuh.
- Revisi lanjutan 22 November 2026: chip pilihan di semua layar memakai gaya "terpilih" baru (merah muda, garis merah, tanda centang) dan pasangan chip lama dengan salinan `~aktif` dari prototype UAT digabung jadi satu chip; pilihan 2–3 opsi sama lebar. Tampilan di Akun jadi segmented control (Sistem / Terang / Gelap); tombol di Peran lain sama ukuran. Urutan level di Saran (P11) dibetulkan jadi Baru mulai, Menengah, Mahir, dan ikon Sepatu diganti ikon sepatu. Kategori saran perlengkapan dan chatbot tidak diubah (chatbot menyalahi keputusan "saran memakai aturan, bukan AI"). Set gelap dibuat ulang: 546 link, 14 flow.
- Perbaikan tampilan 24 November 2026 (halaman Implementasi, terang, gelap, dan frame tur ikut diubah lewat nama layer): tombol "Catat kehadiran"/"Iuran" di kartu sesi K7 tidak lagi gepeng (tinggi 41); label "Ready" diganti "Tersedia" di semua layar; sampul toko P13 dan T2 yang masih kotak wireframe diganti sampul `night` berisi foto produk; komponen baru **Tab bar toko** (Profil, Produk, sesuai `ShopShell`) dipasang di T2 dan T3 menggantikan tab bar pemain; baris iuran K9 tidak lagi bergaris tebal dan "Cek bukti" jadi tombol kedua; "Impor dari catatan" di K5 jadi tombol kedua; teks banner saran di P16 dibungkus dua baris; pilihan level di P2 jadi grid 2×2 sama lebar; garis lapangan di hero P3 disamarkan. Sorotan dan balon Tur pengurus 2 dan Tur pemain 3 disesuaikan dengan ukuran baru.
- Catatan teknis Figma: beberapa node merender warna cadangan paint, bukan nilai variabelnya. Saat mengikat warna ke variabel, isi warna cadangan dengan nilai mode terang (bukan hitam) supaya tidak tampil hitam.
- Saat membuat ulang set gelap: lewati papan komponen, jangan ubah warna `ink` di dalam instance komponen (tombol gelap dan chip aktif memang terbalik), dan ikat "Latar redup" ke `night`.
- Arah 22 November ini sudah diganti Final Design v4 (lihat bagian di atas); app tidak memakainya.
- Foto yang dipakai hanya tiga foto GOR yang sudah ada di file. Foto orang bermain belum ada; sebaiknya tim memotret sesi PB sungguhan (dengan izin) daripada memakai foto stok.

## 5. Hasil UAT (9–15 November 2026)

10 penguji (9 pemain, 1 pengurus) di prototype Figma. Rating terendah: Saran AI 3,9, Lihat toko 4,0, Daftarkan PB 4,0.

**Sudah diterapkan di kode:**
- Penjelasan arti level F–S (tombol "Apa arti level?")
- Layar Masuk menjelaskan tujuan app, termasuk "bukan untuk booking lapangan"
- Tombol "Tanya pengurus" berwarna netral, dengan kalimat penenang di sheet-nya
- Kartu "Cocok untukmu?" di detail PB
- Tombol tutup di sheet filter
- Tombol beralih pemain/pengurus/toko yang selalu terlihat
- Petunjuk di tiap langkah pendaftaran PB
- Status lunas bisa dibatalkan (snackbar) dan ada konfirmasi
- Bayar di muka sebelum kehadiran dicatat
- Saran perlengkapan: cara kerja dijelaskan, alasan per kriteria, sepatu ditanya ukuran, pilihan "Belum tahu", saran senar dan tarikan
- Alamat toko lengkap dengan jam buka dan tombol peta

**Tadinya menunggu backend, sekarang sudah ada versi front end** (lihat bagian 4; sinkron antar-HP tetap menunggu Supabase):
- Beberapa owner per PB, dan hanya pengurus yang bisa mengedit
- Member bisa melihat jadwal dan konfirmasi ikut
- Status iuran terlihat oleh member
- Lunas dari bukti transfer (dicek pengurus; otomatis penuh butuh integrasi bank)

**Belum, lainnya:**
- ~~Dark theme~~ (sudah, lihat bagian 4)
- ~~Tutorial singkat untuk pengurus~~ (sudah, lihat bagian 4)
- ~~Unggah foto produk, logo toko, dan foto PB~~ (sudah di perangkat; ke Supabase Storage menunggu backend)

**Sengaja berbeda dari Figma karena keputusan produk:** impor catatan dari teks, bukan foto + AI (K11–K13); saran perlengkapan berbasis aturan dengan alasan, bukan "Cocok 94%" (P12) dan "Tanya AI" (P16); iuran per sesi, bukan baris bulanan (K9); pengingat dikirim langsung, belum bisa dijadwalkan "Besok pagi" (K10, butuh server).

## 6. Langkah berikutnya (urutan yang disarankan)

1. **Supabase.** Buat project (akun Supabase tim terhubung lewat GitHub Bryan, organisasi "Jeruk-Kurej's Org"), rancang tabel (pb, pb_session, pb_manager, member, session_event, attendance, rsvp, due, payment_proof, shop, product), aktifkan Row Level Security per peran, lalu ganti implementasi repository dan notifier supaya membaca dan menulis ke Supabase.
2. **Masuk dengan Google dan email** lewat Supabase Auth, menggantikan `signInDemo()`. Google: buat OAuth client di Google Cloud Console (Android, iOS, dan web client untuk Supabase), lalu isi di Supabase. Email: aktifkan provider email, matikan "Confirm email" supaya pengguna langsung masuk, dan siapkan tautan atur ulang kata sandi (deep link ke layar "Buat kata sandi baru"). Layar masuk dan daftar dengan email sudah ada di app (`/masuk/email`, tanpa server); verifikasi email dan atur ulang kata sandi belum.
3. **Pindahkan foto** dari folder app ke Supabase Storage. Ganti `DevicePhotoPicker` (`core/widgets/photo.dart`) supaya mengunggah dan mengembalikan URL; `YbPhoto` perlu bisa menampilkan URL.
4. **Sambungkan fitur member ke server.** Hubungkan member ke akun (lewat nomor WhatsApp atau undangan), ganti `SeedMembershipRepository` dengan data Supabase, simpan foto bukti transfer di Storage, dan aktifkan undangan pengurus (status "Aktif" saat diterima). Layar PB-ku, Pengurus PB, dan Cek bukti tidak perlu diubah.
5. ~~Penyedia AI untuk impor foto catatan~~ (sudah, Gemini lewat Edge Function `baca-catatan`; tinggal deploy dan isi secret).
6. **Lokasi PB** untuk peta: tambahkan isian titik lokasi di pendaftaran dan profil PB, supaya PB baru muncul di peta.

## 7. Cara kerja tim di GitHub

- Repo tim: `https://github.com/Jeruk-Kurej/YukBadmin`. Isinya baru scaffold Flutter (init commit).
- Folder project ini adalah build lengkap di laptop Bryan. Repo tim diisi bertahap per anggota sesuai jadwal di Google Docs tim.
- Branch per nama anggota.
