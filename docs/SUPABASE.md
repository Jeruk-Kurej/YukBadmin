# Supabase YukBadmin

Project: `nbmssaxkvrobuuvttjlf` (https://nbmssaxkvrobuuvttjlf.supabase.co).

## Yang sudah tersambung (tahap 1)

| Bagian | Sumber data |
| --- | --- |
| Daftar, masuk, keluar, verifikasi email | Supabase Auth |
| Preferensi main dan tanda "preferensi sudah diisi" | tabel `profiles` |
| Daftar PB dan jadwal mingguannya (Beranda, Cari PB, Detail PB) | `pbs`, `pb_sessions` |
| Toko partner dan produk (Perlengkapan) | `shops`, `products` |

Tahap 2 (29 November 2026):

| Bagian | Sumber data |
| --- | --- |
| Kelola PB: PB milik pengurus, member, jadwal, kehadiran, iuran | `pbs`, `members`, `pb_sessions`, tabel kehadiran dan iuran, lewat `manage_sync.dart` (dikirim per langkah, antre saat offline) |
| PB-ku pemain: jadwal, konfirmasi ikut, pengembalian dana, bukti transfer | RPC di `supabase_membership.dart` |
| Permintaan gabung | `join_requests` (migrasi `20261129090000_permintaan_gabung.sql`, sudah diterapkan) |
| Daftar member yang memilih tampil | RPC `pb_public_members` (migrasi `20261129100000_member_publik.sql`, sudah diterapkan) |
| Foto dengan awalan `storage://` | Supabase Storage, ditampilkan lewat `YbPhoto` |

Masih lokal di HP: PB tersimpan, riwayat dihubungi, dan toko milik pengguna.

Tanpa `--dart-define`, app tetap memakai data lokal seperti sebelumnya, dan tes otomatis tidak menyentuh jaringan.

## Menyiapkan project (sekali)

1. **SQL Editor** → jalankan berurutan semua file di `supabase/migrations/` (urut nama: `…090000_skema_tabel_inti`, `…090100_skema_tabel_lain`, `…090200_skema_trigger`, `…090300_skema_fungsi_storage`, `…100000_hak_akses`, `…20261128090000_rls_per_peran`), lalu `supabase/seed.sql`. Project baru Supabase tidak lagi memberi hak tabel otomatis ke app, jadi file hak akses wajib dijalankan. Lima file pertama sudah dijalankan di project `nbmssaxkvrobuuvttjlf` pada 27 November 2026. File RLS (`20261128090000_rls_per_peran.sql`) sudah dijalankan di project pada 28 November 2026. File itu aman dijalankan ulang.
2. Setelah file RLS dijalankan, dashboard tidak lagi menandai tabel "RLS disabled". Kalau masih ada, berarti file RLS belum masuk.
3. **Authentication → Sign In / Providers → Email**: biarkan **Confirm email** menyala. Pengguna baru harus membuka tautan verifikasi sebelum bisa masuk.
4. **Authentication → Policies / Attack Protection** (kalau tersedia di paket gratis): nyalakan perlindungan kata sandi bocor dan atur panjang minimal 8.
5. **Project Settings → API Keys**: salin **publishable key** (`sb_publishable_…`, atau anon key lama). **Jangan pernah** menaruh `service_role`/secret key di app atau di repo.
6. Salin `env/dev.example.json` menjadi `env/dev.json`, isi kuncinya. `env/dev.json` sudah di-gitignore.
7. Jalankan app:

   ```bash
   flutter run --dart-define-from-file=env/dev.json
   ```

## Keamanan: Row Level Security per peran

Keputusan 27 November 2026 untuk mematikan RLS diganti pada 28 November 2026. Semua tabel memakai RLS lewat `supabase/migrations/20261128090000_rls_per_peran.sql`. Publishable key di dalam app tidak lagi cukup untuk membaca atau mengubah data orang lain.

| Peran | Boleh membaca | Boleh mengubah |
| --- | --- | --- |
| Pengunjung tanpa akun | PB, jadwal PB, toko, produk | Tidak ada |
| Pemain (akun yang masuk) | Yang di atas, profilnya sendiri, profil sesama member yang dibuka (`profile_public`) | Profil sendiri, PB tersimpan, riwayat dihubungi, mendaftarkan PB baru, menghapus akunnya sendiri |
| Member PB | Sesi PB itu, info rekening PB itu, catatan member, kehadiran, konfirmasi, dan iuran **miliknya sendiri**, daftar pengurus | Hanya lewat fungsi: `member_set_rsvp`, `member_submit_proof`, `member_request_refund`, dan unggah bukti ke folder miliknya |
| Pengurus aktif | Semua data PB yang ia urus, termasuk bukti transfer | PB, rekening, jadwal, member, sesi, kehadiran, iuran (termasuk lunas) |
| Pemilik PB | Sama dengan pengurus | Ditambah menghapus PB, mengundang dan mengeluarkan pengurus, dan menyerahkan PB ke orang lain di PB itu |
| Pemilik toko | Tokonya | Toko dan produknya sendiri. Toko baru hanya lewat `redeem_partner_invite` |

Hal penting:

- Toko partner baru hanya lewat `apply_partner` (kode undangan `partner_invites` dihapus 5 Desember 2026).
- Member tidak bisa melihat nama dan WhatsApp member lain. Daftar member opt-in (P8c, P8d) nanti dibuat lewat fungsi khusus.
- Pengurus tidak bisa menghubungkan member ke akun orang lain. Member terhubung ke akunnya lewat permintaan gabung, dan pengurus baru hanya lewat undangan yang dijawab orangnya sendiri (`invite_manager`, `answer_manager_invite`).
- Batasan kolom, trigger integritas, dan fungsi member tetap berlaku seperti sebelumnya.

**Letak berkas di Storage** (wajib dipakai app saat foto dipindah ke Storage):

- `pb-media/<pb_id>/<berkas>`: hanya pengurus PB itu yang boleh menulis.
- `toko-media/<shop_id>/<berkas>`: hanya pemilik toko yang boleh menulis.
- `bukti-transfer/<pb_id>/<event_id>/<akun>/<berkas>`: member mengunggah ke folder akunnya sendiri; yang bisa membaca hanya pengirim dan pengurus PB itu.

`pb-media` dan `toko-media` adalah bucket publik, jadi isinya bisa dilihat siapa pun lewat URL.

**Menguji policy** tanpa menyentuh project: `supabase/tests/` berisi tiruan minimal Supabase (`00_tiruan_supabase.sql`) dan 42 skenario per peran (`rls_test.sql`). Jalankan di Postgres lokal yang kosong: tiruan, semua migrasi, `seed.sql`, lalu `rls_test.sql`. Hasil terakhir (28 November 2026, Postgres 17): 42 lolos, 0 gagal. Tiruan ini bukan Supabase sungguhan, jadi setelah file RLS dijalankan di project, tetap coba alur masuk, preferensi, Beranda, dan Perlengkapan di app.

## Batasan yang masih ada

- Masuk dengan Google sudah ada di kode, tapi baru jalan setelah provider Google diaktifkan di dashboard (lihat bagian "Masuk dengan Google").
- Lupa kata sandi belum bisa dipakai dari app: tautannya butuh deep link ke layar "Buat kata sandi baru".
- Site URL di Auth harus `com.oheb.yukbadmin://login-callback` (lihat bagian "Masuk dengan Google"). Kalau masih `localhost:3000`, tautan verifikasi email mengarah ke localhost.
- Pengirim email bawaan Supabase hanya mengirim ke anggota organisasi project dan dibatasi beberapa email per jam. Untuk pengguna di luar tim, pasang SMTP sendiri (Authentication → Emails → SMTP Settings) atau konfirmasi akun secara manual di Authentication → Users.
- Impor catatan dari foto memakai Edge Function `baca-catatan` (lihat bagian di bawah). Sampai fungsi itu dipasang, tombol Kamera dan Galeri di Impor catatan menampilkan pesan galat.

## Edge Function `baca-catatan` (impor catatan dari foto)

Kode: `supabase/functions/baca-catatan/index.ts`. Fungsi menerima foto (base64) dari layar Impor catatan dan Catat dari foto di Iuran sesi, membacanya dengan Gemini (`gemini-3.5-flash-lite`) dari Google AI Studio, lalu mengembalikan baris member yang diperiksa pengurus sebelum disimpan. Foto tidak disimpan di server. Hanya pengguna yang sudah masuk yang bisa memanggilnya: selain verify_jwt di gateway (yang juga meloloskan publishable key), fungsi memeriksa token pemanggil ke Supabase Auth dan menjawab 401 kalau belum masuk.

Memasang (sekali, oleh anggota tim yang punya akses project):

1. Buat kunci API gratis di https://aistudio.google.com (menu Get API key). Kunci ini **tidak boleh** masuk repo atau app.
2. Simpan sebagai secret: Supabase Dashboard → Edge Functions → Secrets → tambah `GEMINI_API_KEY`. Atau lewat CLI: `supabase secrets set GEMINI_API_KEY=...`.
3. Deploy fungsi: `supabase functions deploy baca-catatan` dari root repo (butuh Supabase CLI dan `supabase link --project-ref nbmssaxkvrobuuvttjlf`). Bisa juga lewat Dashboard → Edge Functions → Deploy a new function, beri nama `baca-catatan`, lalu tempel isi `index.ts`.
4. Coba dari app: Kelola PB → Impor catatan → Foto → Kamera atau Galeri.

Tingkat gratis Gemini API punya batas pemakaian per hari (lihat AI Studio); kalau habis, app menampilkan "Batas pemakaian gratis hari ini tercapai". **Privasi:** di tingkat gratis, Google memakai isi permintaan untuk meningkatkan produknya, termasuk nama dan status bayar di foto. Pengurus diberi tahu sebelum memilih foto. Sebelum dipakai pengguna sungguhan, aktifkan billing di AI Studio (biayanya kecil per foto) supaya data tidak dipakai; kodenya tidak perlu diubah.

## Notifikasi HP dari server (`kirim-notifikasi`)

Pengingat iuran (PB Plus), kabar untuk pengurus, dan jawaban permintaan gabung masuk ke HP Android walau app tertutup. Data tetap di Supabase; Firebase Cloud Messaging hanya mengantar notifikasinya.

Alurnya: pengurus menekan Kirim sekarang, atau jadwal pengingatnya tiba → `dues.reminded_at` berubah → trigger menaruh satu baris di `push_queue` dan memanggil Edge Function `kirim-notifikasi` → fungsi mengirim ke semua HP akun itu (`push_devices`) lewat Firebase. App mendaftarkan HP lewat `register_push_device` setelah masuk, dan memutusnya saat keluar.

Memasang (sekali):

1. Edge Functions → Secrets → `FIREBASE_SERVICE_ACCOUNT`: seluruh isi file JSON dari Firebase → Project settings → Service accounts. File ini **tidak boleh** masuk repo atau chat.
2. Firebase → Project settings → Cloud Messaging: **Firebase Cloud Messaging API (V1)** harus Enabled.
3. Deploy fungsi dengan nama persis `kirim-notifikasi` dan **Verify JWT dimatikan** (yang memanggil database, bukan app). Lewat CLI: `npx supabase functions deploy kirim-notifikasi --no-verify-jwt`.
4. SQL Editor → jalankan `supabase/migrations/20261222090000_notifikasi_hp.sql`. Dijalankan setelah fungsi terpasang, supaya tidak ada pengingat yang hilang.

Kalau notifikasi tidak sampai, jalankan di SQL Editor:

```sql
select created_at, title, claimed_at, sent, error
from public.push_queue order by created_at desc limit 5;
```

| Hasil | Artinya |
| --- | --- |
| Tidak ada baris | PB-nya bukan PB Plus, member tidak punya akun, sudah lunas, buktinya sedang dicek, baru diingatkan kurang dari 20 jam (Kirim sekarang), atau sudah 3 kali dalam 24 jam |
| `claimed_at` kosong | Fungsi belum terpasang, namanya beda, atau Verify JWT masih menyala |
| `error` terisi | Sebabnya tertulis di situ (secret salah, HP belum terdaftar, atau jawaban Firebase) |
| `sent` 1 atau lebih | Sudah diterima Firebase. Cek izin notifikasi dan penghemat baterai di HP penerima |

### Pengingat otomatis dan ikon nota (23 Desember 2026)

Sejak 30 Desember 2026 hanya untuk PB Plus (lihat "Revisi UAT" di bawah). Jadwal PB Gratis tidak dihapus, hanya digeser, dan jalan lagi begitu PB Plus aktif.

Migrasi `20261223110000_pengingat_otomatis.sql`. Pengurus mengisi `dues.remind_next_at` (kapan) dan `dues.remind_every_days` (ulang tiap berapa hari, kosong berarti sekali). `pg_cron` memanggil `run_due_reminders()` tiap menit, jadi pengingat tetap terkirim walau app pengurus tertutup.

- Jadwal kosong sendiri begitu iuran lunas, batal, dikembalikan, atau Rp0. Selama bukti transfer dicek, jadwalnya digeser; kalau bukti ditolak, jalan lagi.
- Paling banyak 3 pengingat per orang per sesi dalam 24 jam. Yang keempat ditunda ke hari berikutnya.
- Lewat 30 hari dari sesinya, pengingat yang berulang dikirim paling sering seminggu sekali (migrasi `20261223120000`). Isi `remind_every_days` tidak diubah.
- Iuran yang baru dibayar sebagian (migrasi `20261223120000`): uangnya di `dues.received`, waktunya di `received_at`, dan foto yang sudah dihitung di `part_proofs`. Pengingat hanya menagih `amount - received`. Begitu pengurus mencatatnya, `push_due_short` mengirim satu notifikasi untuk satu transfer, walau transfernya untuk beberapa sesi. Kalau membernya batal ikut atau dihapus, uang yang sudah masuk tetap tercatat.
- Kalimat dan ikonnya mengikuti lama telat dari batas bayar (migrasi `20261224100000`), dihitung `due_deadline`: saat sesi mulai untuk PB yang dibayar sebelum main, atau `pbs.dues_system.payDays` hari setelah sesi (bawaannya 3). Tagihan yang dibuat setelah sesinya mulai dihitung sejak `dues.billed_at`, yang diisi server dan tidak bisa diubah dari app. App menghitungnya sendiri di `DuesSystem.deadlineOf`, jadi ubah bersamaan.
- HP dengan app baru (`push_devices.mascot`) hanya menerima data, lalu menampilkan notifikasi dan mengganti ikonnya sendiri. Saat iurannya beres, HP itu dikirimi pesan diam (`push_queue.kind` = `iuran_ubah`). HP lain tetap menerima notifikasi biasa.

Memasang (sekali, berurutan):

1. SQL Editor → jalankan `supabase/migrations/20261223110000_pengingat_otomatis.sql`. File ini juga menyalakan ekstensi `pg_cron`. Sesudahnya, jangan menjalankan ulang `20261222090000_notifikasi_hp.sql`, karena file itu mengembalikan fungsi versi lama.
2. Deploy ulang `kirim-notifikasi` dengan isi `index.ts` yang baru, **Verify JWT tetap dimatikan**: `npx supabase functions deploy kirim-notifikasi --no-verify-jwt`. Sebelum langkah ini, semua HP tetap menerima notifikasi biasa dan pesan diam tidak terkirim.
3. SQL Editor → jalankan `supabase/migrations/20261223120000_kalimat_pengingat.sql`: kalimat per tahap yang baru, pengingat mingguan setelah 30 hari, dan transfer yang kurang. Tidak perlu deploy ulang. Kalau file nomor 1 dijalankan ulang, jalankan file ini lagi sesudahnya.
4. SQL Editor → jalankan `supabase/migrations/20261224100000_batas_bayar.sql`: batas bayar iuran. Tidak perlu deploy ulang. Kalau file nomor 1 atau 3 dijalankan ulang, jalankan file ini lagi sesudahnya.

Memeriksa apakah penjadwalnya jalan (baris terbaru paling lama 1 menit yang lalu, `status` = `succeeded`):

```sql
select j.jobname, j.active, d.status, d.return_message, d.start_time
from cron.job j left join cron.job_run_details d using (jobid)
where j.jobname = 'pengingat-iuran'
order by d.start_time desc limit 5;
```

Memeriksa jadwal yang menunggu. Kalau `berikutnya` sudah lewat lebih dari beberapa menit, penjadwalnya tidak jalan:

```sql
select p.name as pb, m.name as member, e.title,
       d.remind_next_at at time zone 'Asia/Jakarta' as berikutnya,
       d.remind_every_days as ulang_hari,
       d.reminded_at at time zone 'Asia/Jakarta' as terakhir, d.proof_status
from public.dues d
join public.members m on m.id = d.member_id
join public.session_events e on e.id = d.event_id
join public.pbs p on p.id = e.pb_id
where d.remind_next_at is not null
order by d.remind_next_at;
```

Menghentikan semua pengingat otomatis: `select cron.unschedule('pengingat-iuran');`. Menyalakannya lagi: jalankan ulang `20261223110000`, `20261223120000`, `20261224100000`, lalu kelima file di "Revisi UAT".

Uji di Postgres sementara: `pengingat_otomatis_test.sql`, `kurang_bayar_test.sql`, dan `batas_bayar_test.sql` di `supabase/tests/`.

iPhone menyusul: butuh akun Apple Developer berbayar, kunci APNs di Firebase, dan `GoogleService-Info.plist`. Server sudah siap; di app, `FirebasePushService.create` baru dinyalakan untuk Android.

`android/app/google-services.json` boleh masuk repo: isinya pengenal app, bukan kunci rahasia.

## Hapus akun dan PB yang berpindah pemilik (25 Desember 2026)

Migrasi `20261225090000_hapus_akun.sql`. Memasang: SQL Editor → jalankan file itu sekali. Tidak perlu deploy ulang Edge Function. Aman dijalankan ulang. Kalau `20261206100000`, `20261206130000`, atau `20261223100000` dijalankan ulang, jalankan file ini lagi sesudahnya, karena memakai fungsi yang sama. Sebelum dijalankan, halaman Hapus akun dan "Serahkan PB" hanya menampilkan "Fitur ini belum aktif di server"; bagian lain app tidak terpengaruh.

Pemilik berikutnya dipilih `pb_successors`: pengurus lain, lalu member tetap yang paling lama, lalu member insidental yang paling lama. Hanya yang punya akun. Yang masih menunggu menjawab undangan pengurus juga didahulukan; yang menolak tidak.

| Milik akun yang dihapus | Yang terjadi |
| --- | --- |
| PB yang ia miliki | Pindah ke pemilik berikutnya. Member, jadwal, iuran, kas, dan PB Plus tidak berubah. Nama, nomor, foto, dan rekening pemilik lama dikosongkan |
| PB yang tidak punya orang lain berakun | Terhapus, setelah disetujui di halaman Hapus akun |
| Keanggotaan di PB lain | Sama dengan member yang dihapus pengurus: jawaban ikut, kehadiran, dan iuran yang belum dibayar hilang, dan daftar tunggu maju |
| Uang yang sudah masuk | Tetap di kas atas nama "Akun dihapus", tanpa nomor dan bukti transfer. Pengembalian yang belum selesai ditutup dan uangnya tetap di kas |
| Toko, produk, lomba, profil | Terhapus. Lomba yang dipasang admin tetap tampil |
| Pembayaran PB Plus, toko, dan lomba | Tetap ada tanpa nama pembayarnya |

Hal penting:

- **Aturannya ada di trigger `on_auth_user_deleted`**, jadi menghapus akun dari Authentication → Users di dashboard juga melewatinya, dan tidak pernah ada PB tanpa pemilik. Semuanya satu transaksi: kalau satu gagal, tidak ada yang berubah.
- **Pemilik baru belum menampilkan nomornya.** `pbs.manager_whatsapp` kosong sampai ia mengisinya di Profil PB, dan app memakainya sebagai tanda untuk mengingatkannya. Sampai saat itu tombol WhatsApp di PB itu menampilkan pesan.
- **Satu-satunya admin tidak bisa menghapus akunnya dari app.** Tambahkan admin lain di tabel `admins` dulu.
- **Fotonya dibuang app, bukan SQL.** Supabase hanya mengizinkan berkas dihapus lewat API Storage, jadi server mencatatnya di `deleted_files`, dan app menghapusnya sesaat setelah akunnya hilang. Yang tertinggal dihapus saat admin membuka mode Admin.
- **Dipanggil app:** `account_deletion_plan()`, `delete_my_account(p_successors, p_closing)`, `pb_successor_list(p_pb)`, `transfer_pb(p_pb, p_to)`, dan `deleted_files_left()`.

Memeriksa apakah ada PB tanpa pemilik. Yang boleh muncul hanya PB contoh dari `seed.sql`, yang memang tidak punya pemilik:

```sql
select p.id, p.name from public.pbs p
where not exists (
  select 1 from public.pb_managers m
  where m.pb_id = p.id and m.user_id = p.owner_id and m.role = 'pemilik' and m.status = 'aktif'
);
```

Uji di Postgres sementara: `supabase/tests/hapus_akun_test.sql` (85 pemeriksaan).

## Undangan pengurus lewat app (25 Desember 2026)

Migrasi `20261225100000_undangan_pengurus.sql`, dijalankan **setelah** `20261225090000_hapus_akun.sql`. Memasang: SQL Editor → jalankan file itu sekali. Tidak perlu deploy ulang Edge Function. Aman dijalankan ulang. Kalau `20261225090000` dijalankan ulang, jalankan file ini lagi sesudahnya, karena `pb_successors` ada di keduanya. Sebelum dijalankan, tombol "Undang" hanya menampilkan "Fitur ini belum aktif di server"; bagian lain app tidak terpengaruh.

- **Undangan disimpan di `pb_managers`** dengan akun orangnya (`user_id`) dan status `diundang`. Kolom baru `answered_at` diisi saat dijawab. Diterima: statusnya `aktif`. Ditolak: statusnya tetap `diundang` dengan `answered_at` terisi, supaya app versi lama tidak menemui status yang tidak dikenalnya.
- **`invite_manager(p_pb, p_member)`** hanya untuk pemilik, dan hanya untuk member yang punya akun. Batas pengurus paket PB tetap dijaga triggernya. Diundang dua kali tetap satu undangan, dan notifikasi HP-nya tidak dikirim ulang dalam 20 jam.
- **`answer_manager_invite(p_pb, p_accept)`** hanya untuk yang diundang. Pemilik mendapat notifikasi jawabannya. Undangan yang sudah dibatalkan ditolak dengan "Undangan ini sudah tidak berlaku."
- **Tidak ada lagi yang bisa menulis `pb_managers` langsung dari app**, kecuali menghapus: pemilik mengeluarkan atau membatalkan, dan pengurus berhenti sendiri. Dulu siapa pun yang mengurus PB bisa menambah baris undangan.
- **Yang masih diundang** hanya bisa membaca undangannya sendiri. Haknya di PB baru berlaku setelah ia menerima.
- **Member yang dihapus atau menghapus akunnya** ikut hilang undangannya (`members_drop_invite`).

Uji di Postgres sementara: `supabase/tests/undangan_pengurus_test.sql` (55 pemeriksaan).

## Hapus dan nonaktif PB, toko, dan lomba (25 Desember 2026)

Migrasi `20261226090000_hapus_dan_nonaktif.sql`, dijalankan **setelah** `20261225100000_undangan_pengurus.sql`. Memasang: SQL Editor → jalankan file itu sekali. Tidak perlu deploy ulang Edge Function. Aman dijalankan ulang. Kalau `20261225090000` atau `20261225100000` dijalankan ulang, jalankan file ini lagi sesudahnya.

- **PB dan toko yang dihapus pemiliknya** langsung hilang dari pemain, lalu terhapus permanen 7 hari kemudian (`delete_at`). Selama itu pemiliknya bisa membatalkan.
- **Admin hanya menonaktifkan** (`admin_suspend`), wajib dengan alasan, dan bisa mengaktifkan lagi (`admin_restore`). Alasan dan pengajuan tinjau ulangnya ada di tabel `moderations`, laporan pemain di `pb_reports`.
- **Lomba** yang selesai, batal, ditolak, atau diturunkan terhapus sendiri setelah 30 hari. Catatan pembayarannya tetap ada.
- **Dua tugas `pg_cron`:** `bersih-bersih` tiap jam (`run_cleanup`) dan `paket-toko` (`run_shop_plan_notices`) untuk mengingatkan paket toko yang hampir habis.

Uji di Postgres sementara: `supabase/tests/hapus_dan_nonaktif_test.sql` (55 pemeriksaan).

## Isi langganan PB dan toko (25 Desember 2026)

Migrasi `20261226100000_isi_langganan.sql`. Memasang, berurutan:

1. SQL Editor → jalankan file itu sekali. Aman dijalankan ulang. Kalau `20261211090000` atau `20261212090000` dijalankan ulang, jalankan file ini lagi sesudahnya.
2. Deploy ulang `baca-catatan` dengan isi `index.ts` yang baru, **Verify JWT tetap menyala**: `npx supabase functions deploy baca-catatan`. Kalau dideploy sebelum langkah 1, baca foto berhenti dengan "Jatah fotomu belum bisa dicek".

- **Jatah foto catatan** dihitung per PB di `note_scans` (fotonya tidak disimpan). `claim_note_scan` memakai satu jatah sebelum fotonya dibaca, dan `release_note_scan` mengembalikannya kalau tidak ada nama yang terbaca.
- **Angkanya di `pb_plus_config`:** `notes_free` (5, sekali saja) dan `notes_plus` (100 per bulan). Bisa diubah di Table Editor tanpa versi app baru.
- **Statistik toko mengikuti paket** (`shop_stats_level`): Basic tiga angka, Plus lengkap, Pro ditambah nama peminat. Kesepakatan khusus mengikuti batas produknya: 25 ke atas seperti Pro, 10 ke atas seperti Plus. Paket yang habis kembali ke tiga angka. Admin melihat semuanya.

Uji di Postgres sementara: `supabase/tests/isi_langganan_test.sql`.

## Muat data lebih ringan (26 Desember 2026)

Migrasi `20261226110000_lebih_ringan.sql`. Memasang: SQL Editor → jalankan file itu sekali. Tidak perlu deploy ulang Edge Function. Aman dijalankan ulang, dan app versi lama tetap jalan. Kalau `20261128090000` dijalankan ulang, jalankan file ini lagi sesudahnya.

Jalankan sebelum membagikan APK yang baru. APK baru tetap bisa dipakai tanpa file ini, tetapi servernya masih lambat dan jumlah peserta masih ditanyakan satu per satu.

- **Izin membaca `dues`, `attendance`, dan `rsvps`** mencari member dan sesi milik akunnya sekali (`my_member_ids`, `my_managed_event_ids`), bukan memanggil fungsi untuk tiap baris. Siapa yang boleh membaca dan menulis tidak berubah. Di PB dengan 80 member dan 165 sesi, membaca datanya di server turun dari 1,7 detik menjadi 0,02 detik untuk pemain, dan dari 0,8 menjadi 0,04 detik untuk pengurus.
- **Kolom hitungan di `session_events`**, diminta seperti kolom biasa (`select=*,going_count`): `going_count` (jumlah yang ikut, tanpa nama), `my_wait_position` (urutan akun ini di daftar tunggu), dan `revision` (berganti tiap kali sesinya, kehadirannya, jawabannya, atau iurannya berubah).
- **Indeks** `attendance_member_idx` dan `rsvps_member_idx`.

Uji di Postgres sementara: `supabase/tests/ringan_test.sql` (32 pemeriksaan).

## Titik toko di peta (30 Desember 2026)

Migrasi `20261230090000_titik_toko.sql`. Memasang: SQL Editor → jalankan file itu sekali. Tidak perlu deploy ulang Edge Function. Aman dijalankan ulang, dan app versi lama tetap jalan.

**Jalankan sebelum membagikan APK yang baru.** App yang baru mengirim titik tokonya, jadi tanpa kolom ini profil toko tidak bisa disimpan.

- **Kolom `latitude` dan `longitude` di `shops`**, untuk jarak di Perlengkapan. Yang bisa mengisinya hanya pemilik toko dan admin, sama seperti isian profil lainnya.
- **Toko lama** yang link Google Maps-nya panjang langsung diisi dari link itu. Link pendek (`maps.app.goo.gl`) tidak memuat titiknya, jadi kolomnya tetap kosong sampai pemiliknya memilih lokasinya lagi di Profil toko. Selama kosong, tokonya tetap tampil tanpa jarak. Melihat yang masih kosong: `select name, district from public.shops where latitude is null;`

Uji di Postgres sementara: `supabase/tests/titik_toko_test.sql` (10 pemeriksaan).

## Revisi UAT (30 Desember 2026)

Lima file, dijalankan **berurutan** di SQL Editor, masing-masing sekali. Tidak perlu deploy ulang Edge Function. Semuanya aman dijalankan ulang, dan app versi lama tetap jalan. Kalau file yang lebih lama dijalankan ulang, jalankan kelimanya lagi sesudahnya.

| Urutan | File di `supabase/migrations/` | Isinya | Uji di `supabase/tests/` |
| --- | --- | --- | --- |
| 1 | `20261230100000_kabar_pengurus.sql` | Notifikasi HP untuk pengurus dan kabar balik untuk pemain | `kabar_pengurus_test.sql` (21) |
| 2 | `20261230110000_uang_sesi.sql` | Jumlah lapangan bawaan, isi iuran, biaya pelatih, pengeluaran sesi, dan "Harus bayar dulu" | `uang_sesi_test.sql` (50) |
| 3 | `20261230120000_pengingat_pb_plus.sql` | Pengingat lewat app dan ikon yang berubah hanya untuk PB Plus | `pengingat_pb_plus_test.sql` (22) |
| 4 | `20261230130000_statistik_mingguan.sql` | Grafik statistik toko memakai 8 minggu | `statistik_mingguan_test.sql` (9) |
| 5 | `20261230140000_kategori_lomba.sql` | Kategori lomba boleh sampai 1.000 huruf, karena bisa memuat usia dan level | `kategori_lomba_test.sql` (4) |

**Jalankan sebelum membagikan APK yang baru.** Tanpa file ini app tetap terbuka dan data lamanya aman, tetapi isian yang baru tidak tersimpan.

- **Kabar untuk pengurus** dibuat trigger di `join_requests` dan `dues`, lalu dikirim ke semua pengurus aktif PB itu kecuali yang mengerjakannya. `rsvps.added_at` menandai member yang diikutkan pengurus, dan selalu diisi server.
- **Kolom baru yang kosong** berarti pengurus belum mengisinya, jadi app tidak menebak: `pbs.courts`, `pbs.fee_covers`, `pbs.coach_fee`, dan `session_events.coach_fee` (0 berarti pelatihnya sudah termasuk iuran).
- **`session_expenses`** hanya bisa dibaca dan diubah pengurus PB-nya. Tabel ini tidak ikut Realtime: setiap perubahannya menyentuh baris sesinya, jadi HP pengurus lain memuatnya lewat `session_events`.
- **"Harus bayar dulu"** (`pbs.dues_system.payFirst`) dijaga server. `member_set_rsvp` menolak yang belum bayar, dan `member_join_paid` mencatat ikut sekaligus buktinya dalam satu langkah. Aturannya sama dengan `SessionEvent.payFirst` di app, jadi ubah bersamaan.
- **Kabar bukti bayar** (lunas atau kurang) tetap untuk semua PB. Yang khusus PB Plus hanya pengingatnya.

## Realtime

`lib/app/realtime_sync.dart` memakai satu saluran untuk sepuluh tabel di `realtimeTables`. Semuanya harus ada di publikasi `supabase_realtime`: satu tabel yang belum terdaftar membuat seluruh salurannya ditolak.

- **Kalau server menolak**, misalnya karena app dibuka dengan izin masuk yang sudah kedaluwarsa, app menyambung lagi sendiri dengan izin terbaru. Pustaka Supabase hanya menyambung ulang saat internetnya putus.
- **Perubahan selama sambungannya putus tidak dikirim ulang**, jadi semua data dibaca ulang begitu tersambung lagi.
- **Memeriksa:** `flutter run`, lalu cari baris `Realtime: subscribed` di log.

## Galeri gambar Tahukah Kamu? (25 Desember 2026)

Berkasnya di Storage: bucket `artikel-media`, folder `galeri`. Bucket itu publik, jadi gambarnya terbaca semua orang, tetapi daftarnya hanya bisa dilihat admin. Menambah gambar: buka Storage, pilih `artikel-media`, masuk ke `galeri`, lalu unggah berkasnya (webp, png, atau jpg). Nama berkas jadi sebutannya di app. Jangan mengganti nama atau menghapus gambar yang sudah dipakai artikel.

## Masuk dengan Google

Kode: tombol "Lanjut dengan Google" di layar Masuk memanggil `signInWithGoogle()` (`lib/features/auth/state/auth_providers.dart`). Halaman Google dibuka di browser, lalu Google kembali ke app lewat tautan `com.oheb.yukbadmin://login-callback` (terdaftar di `AndroidManifest.xml` dan `ios/Runner/Info.plist`). Akun Google yang baru pertama masuk diarahkan ke halaman preferensi sekali, sama seperti daftar dengan email. Tanpa `env/dev.json` (mode lokal), tombol hanya menampilkan pesan.

Setup sekali di dashboard (butuh akun yang punya akses):

1. **Google Cloud Console** (console.cloud.google.com), project baru atau yang sudah ada:
   - APIs & Services → OAuth consent screen: jenis **External**, isi nama app dan email kontak, lalu tambahkan email anggota tim di **Test users** selama app masih tahap pengujian.
   - APIs & Services → Credentials → Create credentials → OAuth client ID → jenis **Web application**. Di **Authorized redirect URIs** isi `https://nbmssaxkvrobuuvttjlf.supabase.co/auth/v1/callback`.
   - Salin **Client ID** dan **Client secret**. Client secret jangan ditaruh di repo atau chat.
2. **Supabase → Authentication → Sign In / Providers → Google**: nyalakan, isi Client ID dan Client secret, simpan.
3. **Supabase → Authentication → URL Configuration**:
   - **Site URL**: `com.oheb.yukbadmin://login-callback`. Ini juga membetulkan tautan verifikasi email yang sebelumnya mengarah ke `localhost:3000`.
   - **Redirect URLs**: tambahkan `com.oheb.yukbadmin://login-callback`.

Tidak perlu SHA-1 Android atau OAuth client iOS terpisah, karena login berjalan di browser lewat Supabase.


## Ditinjau dulu, bayar belakangan (5 Desember 2026)

Migrasi `20261205090000_tinjau_dulu_bayar.sql` (sudah diterapkan 5 Desember, aman dijalankan ulang):

- **Lomba:** kolom `poster_url`, `review_note`, `approved_at`; status `menunggu_tinjauan`, `ditolak`, `menunggu_bayar`, `dibatalkan`, `tayang`, `diturunkan`. Penyelenggara hanya bisa mengajukan; admin memakai `admin_review_competition(id, setuju, alasan)`, penyelenggara `cancel_competition(id)`. `competition_payable(id)` menolak lomba yang disetujui lebih dari 7 hari lalu. Poster di bucket publik `lomba-media/<id akun>/`.
- **Toko:** kolom `status` (`menunggu_tinjauan`, `ditolak`, `ditawari`, `aktif`), `max_products`, `review_note`. Toko lama otomatis aktif dengan batas 25. Tabel `shop_offers` hanya bisa dibaca pemilik tokonya dan admin.
  - Pemilik: `apply_partner(...)`, `resubmit_partner()`, `decline_offer(id)`.
  - Admin: `admin_reject_shop(toko, alasan)`, `admin_send_offer(toko, paket, bulan, potongan, catatan, harga_khusus, batas_khusus)`. Harga paket ditentukan di fungsi ini.
  - `activate_offer(id)` hanya untuk service role (dipanggil `mark_payment_paid`).
  - Produk yang tampil ke pemain dibatasi `product_is_visible`; trigger `products_limit_guard` menolak produk baru kalau batas toko aktif tercapai.
- **Pembayaran:** jenis baru `penawaran_toko` dengan `ref_id` = id penawaran. `buat-pembayaran` mengambil nominal dari `shop_offers.total`, dan promosi lomba sekarang Rp25.000.
- Uji di Postgres sementara: `supabase/tests/tinjau_test.sql`.
- Kode undangan toko dihapus lewat `20261205100000_hapus_kode_undangan.sql` (fungsi `redeem_partner_invite` dan tabel `partner_invites`). Toko baru hanya lewat `apply_partner`.

## Pembayaran Midtrans Sandbox (Info Lomba, 2 Desember 2026)

Promosi lomba dibayar lewat Midtrans Snap. App tidak pernah memegang server key dan tidak mengirim nominal; harga ditentukan Edge Function `buat-pembayaran`.

1. Terapkan migrasi berurutan: `20261202090000_admin_dan_artikel.sql`, `20261202100000_lomba_dan_pembayaran.sql`, lalu `20261202110000_langganan_toko.sql`. Migrasi kedua memakai `is_admin()` dari yang pertama. Migrasi ketiga memberi toko yang sudah ada masa aktif 30 hari.
2. Buat akun Midtrans dan pakai mode **Sandbox**. Ambil **Server Key** dari Dashboard Sandbox → Settings → Access Keys. Jangan kirim kunci ini lewat chat atau repo.
3. Simpan sebagai secret: Dashboard Supabase → Edge Functions → Secrets → `MIDTRANS_SERVER_KEY`. Jangan isi `MIDTRANS_IS_PRODUCTION` selama memakai Sandbox.
4. Deploy dua fungsi:
   - `supabase functions deploy buat-pembayaran`
   - `supabase functions deploy notifikasi-midtrans --no-verify-jwt`. Fungsi ini dipanggil server Midtrans, bukan app; keamanannya dari tanda tangan SHA-512 dan cek ulang status ke API Midtrans.
5. Di Dashboard Midtrans Sandbox → Settings → Payment → Notification URL, isi `https://nbmssaxkvrobuuvttjlf.supabase.co/functions/v1/notifikasi-midtrans`.
6. Uji: promosikan lomba dari app (mode Supabase), bayar memakai metode uji Sandbox (misalnya simulator di https://simulator.sandbox.midtrans.com), lalu tekan "Cek status". Lomba harus berubah jadi Tayang dengan label Promosi.

Tanpa Supabase (mode lokal), pembayaran disimulasikan dan lomba langsung tayang ("Mode demo").

## Kunjungan halaman toko (1 Januari 2027)

Satu file, dijalankan sekali di SQL Editor setelah kelima file Revisi UAT: `20270101090000_kunjungan_toko.sql`. Aman dijalankan ulang. Kalau `20261230130000_statistik_mingguan.sql` dijalankan ulang, jalankan file ini lagi sesudahnya.

- **Tabel `shop_visits`** mencatat tiap kali halaman toko dibuka. Tidak bisa dibaca langsung; toko hanya melihat jumlahnya lewat `shop_stats()`, untuk semua paket.
- **Tidak dihitung:** pemilik yang melihat tokonya sendiri, toko yang tidak tampil ke pemain, dan akun yang sama dalam 10 detik.
- **Hitungannya mulai dari nol** saat file ini dijalankan. Sebelum itu app menyembunyikan angkanya, bukan menulis 0.

Uji di Postgres sementara: `supabase/tests/kunjungan_toko_test.sql` (10 pemeriksaan).

## Siapa yang ikut (2 Januari 2027)

Satu file, dijalankan sekali di SQL Editor: `20270102090000_siapa_yang_ikut.sql`. Aman dijalankan ulang dan tidak bergantung pada urutan file lain. **Belum dijalankan di server.** Selama belum, app hanya menampilkan jumlah yang ikut, tanpa wajahnya.

- **RPC `event_public_goers(p_event)`** mengembalikan nama, level, area, hari main, dan foto orang yang menjawab "ikut", tanpa si pemanggil.
- **Hanya profil yang terbuka** (`profile_public`), sama seperti `pb_public_members`. Kontak dan jenis member tidak pernah ikut.
- **Hanya member dan pengurus PB itu** yang mendapat isinya. Orang lain mendapat daftar kosong, dan tamu ditolak.

Uji di Postgres sementara: `supabase/tests/siapa_yang_ikut_test.sql` (7 pemeriksaan).

## Pelanggan toko (2 Januari 2027)

Satu file, dijalankan sekali di SQL Editor setelah `20270101090000_kunjungan_toko.sql`: `20270102100000_pelanggan_toko.sql`. Aman dijalankan ulang. **Belum dijalankan di server.** Selama belum, tab Pelanggan di mode Toko tidak bisa menyimpan, dan batas produk di server masih yang lama.

- **Tabel** `shop_customers`, `shop_services`, `shop_waits`, dan `shop_service_usage`. Hanya pemilik tokonya yang bisa membaca, admin pun tidak. Ikut terhapus bersama tokonya.
- **Jatah** 10 catatan servis per bulan di Basic dan Plus, bebas di Pro. Menghapus catatan tidak menambah jatah. Pembelian dan daftar tunggu hanya untuk Pro.
- **Batas produk baru:** Plus 25 dan Pro 50. Toko yang sedang aktif dan penawaran yang belum dibayar ikut dinaikkan.

Uji di Postgres sementara: `supabase/tests/pelanggan_toko_test.sql` (24 pemeriksaan).
