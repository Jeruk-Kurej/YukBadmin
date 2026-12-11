# Statistik Pengunjung toko: desain

Tanggal: 11 Desember 2026. Status: disetujui dan dibangun (11 Desember 2026).
Rujukan: [STATISTIK_TOKO_DAN_PB_PLUS.md](../../STATISTIK_TOKO_DAN_PB_PLUS.md) bagian 2.

## Maksud

Dosen mempertanyakan bahwa biaya naik mengikuti pemakaian, sementara pendapatan hanya naik mengikuti jumlah toko. Toko perlu bukti bahwa langganannya menghasilkan: berapa kali produknya dilihat, dibuka, dan berapa orang menghubungi lewat WhatsApp.

Putaran ini adalah **putaran uji**. Semua fitur terbuka untuk semua toko uji, tanpa pembagian per paket. Tujuannya melihat angka mana yang dianggap berharga oleh toko, bukan menguji harga. Harga dan pembagian per paket dibahas lewat wawancara sesudahnya.

## Tujuan

- Toko melihat angka 30 hari terakhir: tayangan, tekan produk, kontak WhatsApp.
- Toko melihat produk teratas, tren mingguan, dan sumber kunjungan.
- Toko melihat daftar peminat (nama pengguna dan jumlah tekan), hanya dari pengguna yang setuju.
- Toko menerima laporan ringkas bulanan lewat notifikasi.

## Bukan tujuan

- Pembagian fitur per paket (Basic/Plus/Pro) dan kunci berbayar.
- Fitur jangkauan: produk di artikel Tahukah Kamu? dan sorotan Beranda. Dikerjakan terpisah.
- Laporan bulanan yang bisa diunduh (versi Pro). Menyusul.
- Mengubah apa pun di sisi pemain selain pencatatan dan satu sakelar.

## Yang tidak boleh terjadi

- Email, nomor HP, dan PB pengguna terlihat oleh toko.
- Nama pengguna yang tidak menyalakan sakelar terlihat oleh toko.
- Toko membaca kejadian toko lain, atau pemain membaca kejadian siapa pun.
- Pencatatan membuat layar pemain lambat atau gagal. Kegagalan mencatat harus diam-diam.

## Pendekatan

1. **Satu tabel baris per kejadian untuk semua jenis.** Sederhana, tetapi tayangan akan membengkak (setiap kartu yang terlihat satu baris) dan menambah biaya server, yang justru jadi masalah awal.
2. **Tekan dan kontak per baris, tayangan sebagai penghitung harian. Dipilih.** Tekan dan kontak jarang dan butuh pengguna serta waktu tepat (untuk daftar peminat dan tren). Tayangan cukup dihitung per produk, per sumber, per hari, jadi pertumbuhannya terbatas.
3. **Semua sebagai penghitung harian.** Paling hemat, tetapi daftar peminat tidak mungkin dibuat tanpa baris per pengguna.

Dipilih pendekatan 2.

## Rancangan

### Server (satu migrasi)

- Tabel `product_events`: `id`, `product_id`, `shop_id`, `kind` (`tekan` / `kontak`), `source` (`beranda` / `perlengkapan` / `saran` / `artikel` / `toko`), `user_id` (boleh kosong, pengguna belum masuk), `created_at`.
- Tabel `product_impressions`: `product_id`, `shop_id`, `source`, `day`, `count`, kunci utama `(product_id, source, day)`.
- Kolom `profiles.share_interest` (boolean, bawaan false), mengikuti pola `profile_public`.
- RLS: pengguna hanya boleh menambah (lewat fungsi), tidak ada select langsung untuk pemain maupun toko pada kedua tabel.
- Fungsi `record_product_event(product, kind, source)`: `security definer`, memeriksa produk ada dan toko aktif, mengisi `shop_id` dan `user_id` sendiri dari server, membatasi kejadian identik dari pengguna yang sama dalam 10 detik (cegah dobel dan penyalahgunaan).
- Fungsi `record_impressions(rows jsonb)`: menaikkan penghitung harian secara sekaligus, maksimal 50 baris per panggilan.
- Fungsi `shop_stats(shop, days default 30)`: hanya untuk pemilik toko atau admin, mengembalikan total, produk teratas, tren mingguan, dan sumber kunjungan.
- Fungsi `shop_interested(shop)`: hanya pemilik toko atau admin, mengembalikan nama dan jumlah tekan **hanya** untuk pengguna dengan `share_interest = true`. Tidak mengembalikan email, nomor HP, atau PB.
- Laporan bulanan dihitung di app, bukan di server: notifikasi HP di proyek ini lokal, jadi app menghitungnya dari `shop_stats` saat dibuka (satu per toko per bulan).

### App, sisi pemain

- Satu `StatsRecorder` (Riverpod) yang membungkus pemanggilan fungsi dan menelan galat.
- **Tekan:** dicatat saat `/produk/:id` terbuka, dengan sumber dari parameter rute (bawaan `perlengkapan`).
- **Kontak:** dicatat saat tombol WhatsApp di produk dan "Tanya stok via WhatsApp" di detail toko ditekan.
- **Tayang:** dicatat sekali per produk per sumber per sesi layar, dikumpulkan lalu dikirim berkelompok.
- **Sakelar** "Izinkan toko melihat produk yang kamu minati" di Akun, mati secara bawaan, dengan satu kalimat penjelasan dan bukan bagian dari syarat dan ketentuan.
- Pengguna belum masuk: tayang dan tekan tetap terhitung tanpa nama.

### App, sisi toko

- Halaman **Statistik Pengunjung** dari mode Toko, dengan tema Lapangan dan komponen yang ada.
- Bagian: angka 30 hari, produk teratas, tren mingguan, sumber kunjungan, daftar peminat.
- Keadaan kosong ("Belum ada kunjungan"), keadaan memuat, keadaan galat dengan "Coba lagi".
- Daftar peminat memberi catatan: hanya pengguna yang setuju yang tampil, jadi jumlahnya bisa lebih kecil dari total tekan.

### Tes

- Logika: agregasi dan pembatasan kejadian di app (fake repository).
- Layar: statistik (kosong, galat, berisi) dan sakelar di Akun, termasuk tes layar kecil 320×640 dengan skala teks 1,3.
- SQL: tes RLS di `supabase/tests/` (toko hanya melihat tokonya sendiri, nama tanpa persetujuan tidak keluar).

## Urutan pembangunan

1. Migrasi dan tes SQL.
2. Repository, `StatsRecorder`, dan pemicu di layar pemain.
3. Sakelar di Akun.
4. Halaman Statistik di mode Toko.
5. Laporan bulanan.

## Diserahkan ke pembangun

- Nama rute dan teks persis (Bahasa Indonesia yang wajar).
- Bentuk visual grafik tren (pakai komponen yang ada; tidak menambah paket grafik kecuali perlu).
- Cara mengirim berkelompok untuk tayangan (interval dan ambang).

## Pilihan yang saya ambil sendiri

- Pembatasan kejadian identik 10 detik.
- Maksimal 50 baris per panggilan tayangan.
- Sumber `toko` untuk tekan yang datang dari halaman detail toko.
- Jendela statistik tetap 30 hari di putaran ini.

## Risiko

- Daftar peminat memuat nama pengguna nyata. Bentuk persetujuan dan kebijakan privasi sebaiknya diperiksa dosen sebelum rilis ke pengguna umum.
- Tombol WhatsApp di halaman toko tidak dicatat sebagai kontak karena kejadian wajib punya produk. Kalau toko ingin angkanya, `product_id` perlu dibuat boleh kosong.
