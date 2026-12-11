# Statistik Pengunjung toko Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Toko partner melihat tayangan, tekan produk, dan kontak WhatsApp 30 hari terakhir, plus tren, sumber, dan daftar peminat yang setuju.

**Architecture:** Server mencatat lewat fungsi `security definer` (tidak ada akses tabel langsung). App punya `StatsRecorder` yang diam-diam menelan galat, dan `StatsRepository` untuk membaca ringkasan. Di mode lokal (tanpa Supabase) pencatatan tidak melakukan apa-apa.

**Tech Stack:** Flutter, Riverpod, go_router, Supabase (Postgres RPC, RLS), tes SQL di `supabase/tests/`.

**Spec:** [2026-12-11-statistik-pengunjung-toko-design.md](../specs/2026-12-11-statistik-pengunjung-toko-design.md)

## Global Constraints

- Semua teks app dan komentar kode memakai Bahasa Indonesia yang wajar.
- Warna dan teks hanya dari `lib/app/theme.dart` (`YbColors`, `YbText`, `YbRadius`); pakai komponen di `lib/core/widgets/yb_widgets.dart`.
- Setiap layar baru: keadaan kosong, memuat, galat ("Coba lagi"), dan lolos tes layar kecil 320×640 skala teks 1,3.
- Jendela statistik 30 hari. Kejadian identik dari pengguna yang sama dalam 10 detik tidak dihitung dua kali. Maksimal 50 baris per panggilan tayangan.
- Sakelar `share_interest` mati secara bawaan. Email, nomor HP, dan PB pengguna tidak pernah keluar.
- Tanpa tulisan atribusi Claude di pesan commit. Jangan push.
- Sebelum selesai: `flutter analyze` bersih dan `flutter test` lolos semua.

## Review Focus

- Pengguna belum masuk menekan produk: kejadian tercatat tanpa `user_id`, tidak error. (Task 1, 3)
- Pencatatan gagal (offline, server galat): layar pemain tidak menampilkan apa pun dan tidak macet. (Task 2, 3)
- Toko tanpa kejadian apa pun: halaman menampilkan keadaan kosong, bukan angka NaN atau layar kosong. (Task 5)
- Toko A memanggil `shop_stats` untuk toko B: ditolak. (Task 1)
- Produk milik toko yang tidak aktif atau tersembunyi: kejadian ditolak diam-diam. (Task 1)

---

## File Structure

- Create `supabase/migrations/20261211090000_statistik_pengunjung.sql`: tabel, kolom, fungsi.
- Create `supabase/tests/statistik_test.sql`: skenario RLS dan fungsi.
- Create `lib/features/shop/data/stats_models.dart`: model ringkasan dan peminat.
- Create `lib/features/shop/data/stats_repository.dart`: antarmuka dan implementasi Supabase.
- Create `lib/features/shop/state/stats_providers.dart`: `statsRepositoryProvider`, `shopStatsProvider`, `StatsRecorder`.
- Create `lib/features/shop/pages/shop_stats_page.dart`: halaman Statistik.
- Modify `lib/features/gear/pages/product_detail_page.dart`, `shop_detail_page.dart`, `gear_feed_page.dart`, `advisor_page.dart`: pemicu pencatatan.
- Modify `lib/features/pb/state/providers.dart`, `lib/features/account/account_page.dart`: sakelar.
- Modify `lib/app/router.dart`, `lib/features/shop/pages/shop_pages.dart`: rute dan pintu masuk.
- Modify `lib/features/account/state/phone_alerts.dart`: laporan bulanan.
- Create tes: `test/stats_test.dart`.

---

### Task 1: Migrasi dan tes SQL

**Files:**
- Create: `supabase/migrations/20261211090000_statistik_pengunjung.sql`
- Create: `supabase/tests/statistik_test.sql`

**Interfaces:**
- Produces (RPC): `record_product_event(p_product text, p_kind text, p_source text) returns void`; `record_impressions(p_rows jsonb) returns void` (tiap elemen `{product_id, source}`); `shop_stats(p_shop text, p_days int default 30) returns jsonb` dengan kunci `impressions`, `taps`, `contacts` (int), `top_products` (array `{product_id, name, taps, contacts}`), `weekly` (array `{week_start, impressions, taps, contacts}`), `sources` (array `{source, taps}`); `shop_interested(p_shop text) returns table (name text, taps bigint)`.
- Produces (kolom): `profiles.share_interest boolean not null default false`.

- [ ] **Step 1: Tulis `statistik_test.sql`** mengikuti gaya `member_publik_test.sql` (`LOLOS`/`GAGAL`). Skenario: (a) pemain mencatat `tekan` lalu `shop_stats` pemilik menghitung 1; (b) pengguna anon mencatat `tekan` berhasil dengan `user_id` kosong; (c) dua `tekan` identik dalam 10 detik dihitung 1; (d) `record_impressions` dengan 51 baris ditolak; (e) pemilik toko B memanggil `shop_stats` toko A ditolak; (f) `shop_interested` hanya memuat pengguna `share_interest = true`; (g) `select` langsung ke `product_events` dan `product_impressions` oleh pemain dan pemilik mengembalikan 0 baris; (h) produk toko tersembunyi tidak mencatat kejadian.
- [ ] **Step 2: Jalankan tes, harus GAGAL** di Postgres kosong (tiruan, semua migrasi, `seed.sql`, lalu `statistik_test.sql`; perintah mengikuti `docs/SUPABASE.md` bagian "Menguji policy"). Hasil: fungsi belum ada.
- [ ] **Step 3: Tulis migrasi** sesuai antarmuka di atas: tabel `product_events` dan `product_impressions` (kunci utama `(product_id, source, day)`), RLS aktif tanpa policy select/insert/update untuk peran apa pun, kolom `share_interest`, empat fungsi `security definer` dengan `set search_path = public`. `record_product_event` mengisi `shop_id` dari tabel `products`, `user_id` dari `auth.uid()`, menolak diam-diam produk yang tokonya tidak aktif atau `hidden`, dan melewati kejadian identik (produk, jenis, pengguna) dalam 10 detik. `shop_stats` dan `shop_interested` hanya untuk pemilik toko atau admin (pakai helper admin yang sudah ada di migrasi `admin_dan_artikel`). Beri `grant execute` ke `anon` dan `authenticated` hanya untuk dua fungsi pencatatan.
- [ ] **Step 4: Jalankan tes, semua LOLOS.**
- [ ] **Step 5: Commit** `feat: tabel dan fungsi statistik pengunjung toko`.

### Task 2: Model, repository, dan StatsRecorder

**Files:**
- Create: `lib/features/shop/data/stats_models.dart`, `stats_repository.dart`, `lib/features/shop/state/stats_providers.dart`
- Test: `test/stats_test.dart`

**Interfaces:**
- Produces: `enum StatSource { beranda, perlengkapan, saran, artikel, toko }`; `enum StatKind { tekan, kontak }`.
- Produces: `class ShopStats { int impressions, taps, contacts; List<TopProduct> topProducts; List<WeekStat> weekly; Map<StatSource,int> sources; bool get isEmpty }` dengan `ShopStats.fromJson(Map)`; `class Interested { String name; int taps }`.
- Produces: `abstract interface class StatsRepository { Future<void> record(String productId, StatKind kind, StatSource source); Future<void> impressions(List<({String productId, StatSource source})> rows); Future<ShopStats> stats(String shopId); Future<List<Interested>> interested(String shopId); }`
- Produces: `statsRepositoryProvider` (`Provider<StatsRepository?>`, null di mode lokal); `shopStatsProvider` (`FutureProvider.family<ShopStats, String>`); `statsRecorderProvider` (`Provider<StatsRecorder>`) dengan `void tap(String productId, StatSource s)`, `void contact(String productId, StatSource s)`, `void seen(String productId, StatSource s)`.

- [ ] **Step 1: Tes `ShopStats.fromJson`**: JSON lengkap menghasilkan angka dan urutan benar; JSON kosong (`impressions: 0`, daftar kosong) memberi `isEmpty == true`.
- [ ] **Step 2: Tes `StatsRecorder` dengan repository palsu**: `seen` pada pasangan produk+sumber yang sama dua kali menghasilkan satu baris saat `flush`; `tap` yang melempar `Exception` tidak merambat keluar; dengan repository null semua metode tidak melakukan apa-apa.
- [ ] **Step 3: Jalankan, harus GAGAL.**
- [ ] **Step 4: Implementasi** model dan repository Supabase (memanggil RPC lewat `supabaseClientProvider`, pola `shopBackendProvider`). `StatsRecorder` menyimpan set `seen` per sesi, mengirim berkelompok (maks 50) lewat `Timer` 5 detik dan saat `ref.onDispose`, dan membungkus semua panggilan dalam `try`/`on Object`.
- [ ] **Step 5: Jalankan, LOLOS. Commit** `feat: repository dan perekam statistik toko`.

### Task 3: Pemicu di layar pemain

**Files:**
- Modify: `lib/features/gear/pages/product_detail_page.dart` (sekitar baris 72 dan pembukaan halaman), `shop_detail_page.dart` (tombol baris 157), `gear_feed_page.dart`, `advisor_page.dart`, `lib/app/router.dart` (rute `/produk/:id` membaca query `dari`)
- Test: `test/stats_test.dart`

**Interfaces:**
- Consumes: `statsRecorderProvider` dari Task 2.

- [ ] **Step 1: Tes widget**: membuka `/produk/:id?dari=saran` memanggil `tap(id, StatSource.saran)` sekali; menekan "Tanya stok via WhatsApp" memanggil `contact`; membuka tanpa `dari` memakai `perlengkapan`; repository palsu yang melempar tidak membuat layar error.
- [ ] **Step 2: Jalankan, harus GAGAL.**
- [ ] **Step 3: Pasang pemicu**: `tap` sekali saat detail produk dibangun pertama kali (`initState`/`ref.listen` sekali), `contact` di fungsi pembuka WhatsApp produk dan detail toko, `seen` saat kartu produk di feed dan hasil Saran dibangun. Tautan dari feed, Saran, Beranda, dan artikel menambahkan `?dari=` yang sesuai.
- [ ] **Step 4: Jalankan, LOLOS. Commit** `feat: catat tekan, kontak, dan tayangan produk`.

### Task 4: Sakelar persetujuan di Akun

**Files:**
- Modify: `lib/features/pb/state/providers.dart` (setelah `profilePublicProvider`), `lib/core/data/local_store.dart` (kunci cache), `lib/features/account/account_page.dart` (di bawah sakelar "Profilku terlihat member lain", sekitar baris 493)
- Test: `test/stats_test.dart`

**Interfaces:**
- Produces: `shareInterestProvider` (`NotifierProvider<ShareInterestNotifier, bool>`, `set(bool)`), meniru `ProfilePublicNotifier`, menulis `profiles.share_interest`.

- [ ] **Step 1: Tes**: bawaan `false`; sakelar "Izinkan toko melihat produk yang kamu minati" menyala setelah ditekan dan nilainya bertahan; teks penjelas menyebut bahwa email, nomor HP, dan PB tidak dibagikan.
- [ ] **Step 2: Jalankan, harus GAGAL.**
- [ ] **Step 3: Implementasi** notifier dan baris sakelar (subtitle: "Toko hanya melihat namamu dan jumlah tekan. Email, nomor HP, dan PB-mu tidak dibagikan.").
- [ ] **Step 4: Jalankan, LOLOS. Commit** `feat: sakelar izin toko melihat minat`.

### Task 5: Halaman Statistik di mode Toko

**Files:**
- Create: `lib/features/shop/pages/shop_stats_page.dart`
- Modify: `lib/app/router.dart` (rute `/toko-saya/statistik`), `lib/features/shop/pages/shop_pages.dart` atau baris di tab Produk (pintu masuk "Statistik Pengunjung")
- Test: `test/stats_test.dart`

**Interfaces:**
- Consumes: `shopStatsProvider(shopId)`, `statsRepositoryProvider`, `ownShopProvider`.
- Produces: `class ShopStatsPage extends ConsumerWidget`.

- [ ] **Step 1: Tes widget**: data berisi menampilkan tiga angka, produk teratas, sumber, dan daftar peminat dengan catatan bahwa hanya pengguna yang setuju yang tampil; data kosong menampilkan "Belum ada kunjungan"; galat menampilkan "Coba lagi" yang memuat ulang; mode lokal menampilkan penjelasan bahwa statistik butuh koneksi server; lolos 320×640 skala 1,3.
- [ ] **Step 2: Jalankan, harus GAGAL.**
- [ ] **Step 3: Implementasi** halaman dengan `PageHeader`, kartu angka (`YbCard`, tema Lapangan), bar tren mingguan sederhana tanpa paket grafik baru, `YbPagedGroup` untuk daftar panjang.
- [ ] **Step 4: Jalankan, LOLOS. Commit** `feat: halaman Statistik Pengunjung toko`.

### Task 6: Laporan bulanan lewat notifikasi HP

**Files:**
- Modify: `lib/features/account/state/phone_alerts.dart`; Test: `test/stats_test.dart`

**Interfaces:**
- Consumes: `shopStatsProvider`. Notifikasi di app ini lokal (muncul saat app dibuka), jadi laporan dihitung di app, bukan di server.

- [ ] **Step 1: Tes** (fungsi murni `monthlyReportText(ShopStats, DateTime now)` dan aturan "sekali per bulan"): teks memuat tayangan, tekan, dan kontak; tidak muncul dua kali di bulan yang sama; tidak muncul untuk toko tanpa kejadian.
- [ ] **Step 2: Jalankan, harus GAGAL.**
- [ ] **Step 3: Implementasi** mengikuti pola alert yang ada di `phone_alerts.dart`, kunci cache per akun dan per bulan.
- [ ] **Step 4: Jalankan, LOLOS. Commit** `feat: laporan bulanan statistik toko`.

### Task 7: Dokumen dan verifikasi akhir

**Files:**
- Modify: `docs/KONDISI_APLIKASI.md` (tabel 4.4 dan bagian 8), `docs/STATISTIK_TOKO_DAN_PB_PLUS.md` (ringkasan status dan 2.6), `docs/superpowers/specs/2026-12-11-statistik-pengunjung-toko-design.md` (laporan bulanan dihitung di app, bukan `pg_cron`)

- [ ] **Step 1: Perbarui dokumen** sesuai yang dibangun, termasuk bahwa migrasi baru harus dijalankan di Supabase.
- [ ] **Step 2: Jalankan** `flutter analyze` (harus "No issues found!") dan `flutter test` (semua lolos).
- [ ] **Step 3: Commit** `docs: perbarui status Statistik Pengunjung`.

---

## Self-review

- **Cakupan spec:** pencatatan (T1–3), sakelar (T4), halaman lima bagian (T5), laporan bulanan (T6), tes SQL dan layar kecil (T1, T5). Fitur jangkauan dan unduhan Pro sengaja di luar rencana, sesuai spec.
- **Satu penyimpangan dari spec:** laporan bulanan dihitung di app (notifikasi di proyek ini lokal), bukan `pg_cron` atau tombol admin. Dicatat di Task 7.
- **Konsistensi nama:** `StatKind`, `StatSource`, `ShopStats`, `Interested`, `statsRecorderProvider`, `shareInterestProvider` dipakai sama di semua task.
