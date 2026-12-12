# Splash Pemain Baru Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Mengganti pemain dan efek api di splash dengan karakter dari gambar acuan (harus sama persis) yang bergerak luwes, kok terbang ke kanan bawah, dan efek pembuka layar tanpa api dari pojok kanan bawah.

**Architecture:** Gambar acuan di-trace jadi bentuk vektor per bagian tubuh (skrip di `tool/`, hasilnya jadi konstanta `Path` di Dart). Bagian-bagian itu digambar `CustomPainter` dengan engsel; sebuah fungsi murni `poseAt(t)` menghasilkan sudut tiap sendi dari keyframe. `smash_splash.dart` tinggal menyusun waktu, latar, kok, dan efek.

**Tech Stack:** Flutter, `CustomPainter`, flutter_test. Alat trace (Python `vtracer` di venv sementara) hanya dipakai saat pengembangan, tidak jadi dependensi app.

**Spec:** `docs/superpowers/specs/2026-12-12-splash-pemain-baru-design.md`. Gambar acuan: `docs/superpowers/specs/assets/pemain-acuan.webp` (1536×1024).

## Global Constraints

- Karakter harus **sama persis** dengan gambar acuan saat pose diam (bentuk, warna, garis tepi, ekspresi). Kok di gambar acuan tidak ditiru; kok memakai `YbLogoMark`.
- Tanpa paket baru di `pubspec.yaml`.
- Teks dan komentar Bahasa Indonesia yang wajar. Warna hanya dari `lib/app/theme.dart`; warna karakter baru ditambah sebagai konstanta `YbBrand`.
- Lama splash penuh `splashDuration = 2400 ms`. "Kurangi gerak" hanya memudar (`_StillLogo`). `AbsorbPointer` dan `SystemUiOverlayStyle.light` tetap.
- Latar splash biru malam `YbColors.night`, ada bidang terang di belakang karakter.
- Tidak ada warna api (`fireRed`, `fireOrange`, `fireYellow`, `fireCore`, `char`, `ash`) tersisa di kode.
- **Jangan commit atau push** kecuali pengguna meminta (aturan proyek). Langkah "commit" di bawah sengaja tidak ada.
- Selesai bila `flutter analyze` "No issues found!" dan `flutter test` lolos semua, termasuk tes layar kecil 320×640 teks 1,3.

## Review Focus

- Layar sangat lebar atau pendek (tablet, mode lanskap): karakter dan bidang terang tetap terlihat utuh, tidak terpotong. Ditest di Task 5.
- Animasi dihentikan di tengah (app dilanjutkan atau ditutup saat splash): tidak ada galat dan `dispose` bersih. Task 5.
- `t` di luar 0..1 dan tepat di batas keyframe: `poseAt` tidak menghasilkan NaN atau loncatan. Task 2.
- Raket tidak menembus badan atau kepala di bingkai mana pun. Task 2.
- Teks besar dan layar 320×640: tidak meluber. Task 5.

---

## File Structure

- Create `tool/trace_player.py`: trace gambar acuan jadi bagian-bagian SVG lalu menulis `lib/app/splash/player_art.dart`. Dijalankan manual, bukan bagian app.
- Create `lib/app/splash/player_art.dart`: konstanta `Path`, warna, dan titik engsel per bagian (dihasilkan skrip, diperiksa tangan).
- Create `lib/app/splash/player_pose.dart`: `PlayerPose`, `poseAt`, keyframe, dan geometri raket.
- Create `lib/app/splash/player_painter.dart`: menggambar pemain dari `PlayerPose`.
- Create `lib/app/splash/reveal_effect.dart`: geometri dan gambar efek sapuan, jalur kok.
- Modify `lib/app/smash_splash.dart`: pakai semuanya, hapus pemain lama, api, bara, serpihan, `burnFrontX`.
- Modify `lib/app/theme.dart`: hapus warna api dan arang, ganti warna karakter lama dengan yang baru.
- Modify `test/splash_test.dart`; create `test/splash/player_art_test.dart`, `test/splash/player_pose_test.dart`, `test/splash/reveal_effect_test.dart`.
- Modify `docs/KONDISI_APLIKASI.md`, `docs/DESIGN.md` bila menyebut api.

---

### Task 1: Bentuk karakter sama persis dengan gambar acuan

**Files:**
- Create: `tool/trace_player.py`, `lib/app/splash/player_art.dart`
- Modify: `lib/app/theme.dart` (tambah warna karakter di `YbBrand`)
- Test: `test/splash/player_art_test.dart`

**Interfaces:**
- Produces (`player_art.dart`):
  - `enum PlayerPart { shadow, backLeg, frontLeg, torso, shorts, headbandTail, head, backArm, frontArm, racket }`
  - `class PartArt { const PartArt(this.paint, this.pivot); final void Function(Canvas) paint; final Offset pivot; }` — `paint` menggambar bagian itu dalam koordinat gambar acuan (1536×1024); `pivot` titik engselnya.
  - `const referenceSize = Size(1536, 1024);`
  - `const Map<PlayerPart, PartArt> playerArt` dan `void paintRestPose(Canvas canvas)` yang menggambar semua bagian berurutan tanpa transformasi.
- Produces (`theme.dart`): konstanta `YbBrand` untuk warna yang muncul di gambar (rambut, ikat kepala, jersey, lengan baju, celana, kulit, sepatu, garis tepi, bayangan), nilainya diambil dari piksel gambar acuan.

- [ ] **Step 1: Tulis tes yang gagal** `test/splash/player_art_test.dart`: render `paintRestPose` ke `ui.Image` 1536×1024 di atas latar putih, decode `docs/superpowers/specs/assets/pemain-acuan.webp` dengan `ui.instantiateImageCodec`, lalu bandingkan per piksel di dalam kotak pemain (`Rect.fromLTRB(270, 140, 1110, 930)`), **tanpa** daerah kok (`Rect.fromLTRB(1140, 90, 1330, 360)` dikecualikan dan di luar kotak itu sudah). Assert: rata-rata selisih per kanal ≤ 0,05 dan persentase piksel yang selisihnya > 0,25 ≤ 3%. Tes kedua: tiap `PlayerPart` ada di `playerArt` dan `pivot`-nya di dalam `referenceSize`.

- [ ] **Step 2: Jalankan, pastikan gagal**

Run: `flutter test test/splash/player_art_test.dart`
Expected: FAIL (berkas belum ada).

- [ ] **Step 3: Tulis `tool/trace_player.py`.** Buat venv sementara di luar repo, `pip install vtracer pillow`, trace gambar acuan per wilayah warna dengan mode berwarna, lalu kelompokkan jalur ke `PlayerPart` memakai kotak batas per bagian (ditulis di skrip, disetel tangan sambil melihat hasil). Untuk bagian yang tertutup bagian lain di gambar (lengan di atas badan, raket di belakang tangan, kaki di bawah celana), lengkapi bentuk yang tersembunyi dengan menyambung garis tepi supaya bagian utuh saat diputar. Keluarkan `lib/app/splash/player_art.dart` berisi `Path` konstanta (`moveTo/cubicTo` yang diproduksi skrip) dan pivot (bahu, siku tidak dipisah: lengan satu bagian dengan engsel bahu; paha-betis satu bagian per kaki dengan engsel pinggul; kepala engsel leher; raket engsel tangan; ekor ikat kepala engsel simpul).

- [ ] **Step 4: Jalankan skrip dan bandingkan.** Jalankan skrip, buka hasil `paintRestPose` (lewat tes yang menulis PNG ke direktori sementara) berdampingan dengan gambar acuan, setel kotak batas dan penyambungan bagian sampai terlihat sama. Tambahkan warna ke `YbBrand`.

- [ ] **Step 5: Jalankan tes sampai lolos**

Run: `flutter test test/splash/player_art_test.dart`
Expected: PASS. Bila ambang tidak tercapai, perbaiki trace, jangan longgarkan ambang.

---

### Task 2: Pose dan gerak luwes

**Files:**
- Create: `lib/app/splash/player_pose.dart`
- Test: `test/splash/player_pose_test.dart`

**Interfaces:**
- Consumes: `PlayerPart`, pivot dari Task 1.
- Produces:
  - `class PlayerPose` (immutable) dengan field `double` untuk: `x`, `y` (posisi badan dalam satuan lebar karakter), `lean`, `headTilt`, `armR` (sudut lengan raket), `armL`, `racket` (sudut raket relatif lengan), `thighA`, `thighB`, `kneeA`, `kneeB`, `tail` (ekor ikat kepala), `shadow` (skala bayangan), `opacity`, dan `bool racketBehindHead`. `static PlayerPose lerp(PlayerPose a, PlayerPose b, double t)` (bool memakai `t >= 0.5 ? b : a`).
  - `static const PlayerPose rest` — pose yang sama persis dengan gambar acuan (semua sudut pada posisi diam, `opacity` 1); `poseAt` melewati `rest` sebagai keyframe saat karakter selesai mendarat dari lompat masuk, sebelum ancang-ancang.
  - `PlayerPose poseAt(double t)` untuk `t` 0..1 dari seluruh splash; nilai di luar rentang dijepit.
  - `Offset racketHeadCenter(PlayerPose pose)` dan `double racketHeadRadius` (koordinat gambar acuan), `Rect torsoBounds(PlayerPose)`, `Offset headCenter(PlayerPose)`, `double headRadius` untuk pengecekan tabrakan.
  - `const double impactT` — `t` saat raket mengenai kok (sekitar 0,42, boleh disetel), dipakai Task 4 dan 5.

- [ ] **Step 1: Tulis tes yang gagal** `test/splash/player_pose_test.dart`:
  - `poseAt(-1)` sama dengan `poseAt(0)`, `poseAt(2)` sama dengan `poseAt(1)`, dan tidak ada field `NaN` atau tak hingga untuk 1001 nilai `t` merata.
  - Kontinuitas: selisih tiap field antara `t` dan `t + 0.001` kurang dari batas wajar (mis. 0,08 untuk sudut dalam radian dan 0,02 untuk posisi) di seluruh rentang, termasuk tepat di tiap batas keyframe.
  - Raket tidak menembus: untuk 1001 nilai `t`, jarak `racketHeadCenter` ke persegi `torsoBounds` lebih besar dari `racketHeadRadius * 0.6`; dan bila `racketBehindHead == false`, jarak ke `headCenter` lebih besar dari `headRadius + racketHeadRadius * 0.6`.
  - `racketBehindHead` hanya berganti pada ≤ 2 titik di seluruh animasi.
  - Pada `impactT`, `racketHeadCenter(poseAt(impactT)).dy` adalah titik tertinggi raket (tangan lurus di atas kepala).
  - Urutan antisipasi: sebelum `impactT`, `lean` bergerak ke arah berlawanan (mundur) dahulu sebelum maju, dan sudut raket mencapai nilai maksimumnya setelah sudut lengan (keterlambatan antar sendi).

- [ ] **Step 2: Jalankan, pastikan gagal**

Run: `flutter test test/splash/player_pose_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implementasikan** `poseAt` lewat daftar keyframe (`t`, `PlayerPose`, kurva ease ke keyframe berikutnya) dengan urutan dari spec: masuk (melompat kecil dari kiri bawah, mendarat menekuk, ikat kepala berkibar), ancang-ancang (badan ke belakang, raket jatuh di belakang kepala, `racketBehindHead = true`), pukul (melompat, urutan pinggul ke bahu ke siku ke tangan ke raket dengan keterlambatan beberapa persen `t` per sendi, `racketBehindHead = false` sebelum raket lewat kepala), lanjutan (raket turun di depan badan, mendarat dengan pegas yang `easeOutBack`), lalu memudar (`opacity`) saat disapu. Geometri racket dan tabrakan dihitung dari pivot dan panjang bagian di `player_art.dart`. Ease berbeda tiap sendi, tidak ada gerak linear.

- [ ] **Step 4: Setel nilai keyframe** sampai semua tes lolos dan geraknya wajar bila ditampilkan bingkai demi bingkai (Task 5 memberi pembanding visual).

- [ ] **Step 5: Jalankan tes**

Run: `flutter test test/splash/player_pose_test.dart`
Expected: PASS.

---

### Task 3: Painter pemain

**Files:**
- Create: `lib/app/splash/player_painter.dart`
- Test: `test/splash/player_art_test.dart` (tambah)

**Interfaces:**
- Consumes: `playerArt`, `PlayerPart`, `PlayerPose`, `poseAt`.
- Produces: `void paintPlayer(Canvas canvas, PlayerPose pose)` — menggambar semua bagian dengan transformasi engsel dalam koordinat gambar acuan, urutan: bayangan, kaki belakang, ekor ikat kepala, lengan belakang, badan, celana, kaki depan, kepala, lalu lengan raket dan raket; bila `pose.racketBehindHead` raket dan lengan raket digambar sebelum kepala dan badan. `class PlayerPainter extends CustomPainter { PlayerPainter(this.pose); }` yang menskala dan menaruh karakter di tengah-bawah dengan lebar karakter 0,78 × lebar layar (maksimal 0,62 × tinggi layar), `shouldRepaint` bila `pose` berubah.

- [ ] **Step 1: Tulis tes yang gagal.** Tes: `paintPlayer(canvas, PlayerPose.rest)` identik dengan `paintRestPose` dalam ambang yang sama dengan Task 1. Tes kedua: `PlayerPainter` tidak melempar galat untuk 50 nilai `t` pada ukuran 320×640 dan 1200×600.

- [ ] **Step 2: Jalankan, pastikan gagal**

Run: `flutter test test/splash/player_art_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implementasikan** `paintPlayer` dan `PlayerPainter`. `PlayerPose.rest` harus tepat sama dengan gambar acuan.

- [ ] **Step 4: Jalankan tes**

Run: `flutter test test/splash/player_art_test.dart`
Expected: PASS.

---

### Task 4: Efek sapuan dan jalur kok

**Files:**
- Create: `lib/app/splash/reveal_effect.dart`
- Test: `test/splash/reveal_effect_test.dart`

**Interfaces:**
- Produces:
  - `Offset shuttlePosition(double t, Size size)` — titik kok relatif terhadap tengah layar; sebelum `impactT` melayang pelan, sesudahnya menuju pojok kanan bawah (`Offset(size.width / 2 + 60, size.height / 2 + 60)` sebagai titik akhir) dengan `easeInQuad`.
  - `Path revealedRegion(double progress, Size size)` — bagian layar yang sudah terbuka (segitiga/poligon dari pojok kanan bawah), `progress` 0..1; 0 menghasilkan area kosong, 1 menghasilkan seluruh layar.
  - `double revealProgress(double t)` — dari 0 sebelum `impactT + 0.02` sampai 1 di `t = 0.98`, dengan `easeInCubic`.
  - `void paintSweep(Canvas, Size, double progress, Color night, Color lime, Color white)` — menggambar garis cahaya di tepi `revealedRegion`, garis kecepatan, dan percikan limau; hanya memakai warna yang diberikan.

- [ ] **Step 1: Tulis tes yang gagal:** `shuttlePosition` di `t = 0` dekat `Offset.zero` dan di `t = 1` sama dengan titik akhir; `revealedRegion(0, size)` kosong (`getBounds().isEmpty`) dan `revealedRegion(1, size)` memuat keempat sudut layar; luas area naik monoton untuk `progress` merata (dihitung dari `getBounds` atau titik uji `contains` pada grid 20×20); `contains(Offset(size.width - 1, size.height - 1))` benar untuk `progress > 0.01` dan `contains(Offset(1, 1))` salah untuk `progress < 0.9`; `revealProgress` monoton dan dijepit.

- [ ] **Step 2: Jalankan, pastikan gagal**

Run: `flutter test test/splash/reveal_effect_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implementasikan** keempat fungsi di atas. `paintSweep` tidak memakai warna merah, oranye, atau kuning; gunakan `lime` untuk pendar, `white` untuk garis inti dan garis kecepatan.

- [ ] **Step 4: Jalankan tes**

Run: `flutter test test/splash/reveal_effect_test.dart`
Expected: PASS.

---

### Task 5: Susun di `SmashSplash`, bersihkan, dan perbarui dokumen

**Files:**
- Modify: `lib/app/smash_splash.dart`, `lib/app/theme.dart`, `test/splash_test.dart`, `docs/KONDISI_APLIKASI.md`, `docs/DESIGN.md`
- Test: `test/splash_test.dart`

**Interfaces:**
- Consumes: `poseAt`, `PlayerPainter`, `impactT`, `shuttlePosition`, `revealedRegion`, `revealProgress`, `paintSweep`.
- Produces: `SmashSplash` dengan API sama (`SmashSplash({required Widget child})`, `splashEnabledProvider`, `splashDuration`).

- [ ] **Step 1: Perbarui tes yang gagal** di `test/splash_test.dart`: hapus grup `garis bakar` (`burnFrontX`). Tambah: pada `t` awal (dipompa 0 ms) `_FlyingLogo` memakai posisi dan ukuran logo 96 dp di tengah (kok tidak melompat dari layar bawaan HP); setelah 2,4 detik app terbuka dan tidak ada `AbsorbPointer` yang menyerap; layar `Size(1200, 600)` dan `Size(320, 640)` teks 1,3 tidak melempar galat di 12 bingkai; ganti app saat splash (`pumpWidget(SizedBox())` di tengah animasi) tanpa galat. Tes `kurangi gerak` tetap.

- [ ] **Step 2: Jalankan, pastikan gagal**

Run: `flutter test test/splash_test.dart`
Expected: FAIL (referensi lama masih ada atau perilaku belum cocok).

- [ ] **Step 3: Ubah `smash_splash.dart`.** Latar `YbColors.night`; bidang terang di belakang karakter (lingkaran putih kebiruan dengan garis lapangan tipis, sudah ada sejak awal, kontras terhadap rambut dan celana biru tua); `PlayerPainter` dengan `poseAt(t)`; kok (`YbLogoMark` seperti `_FlyingLogo` sekarang) di posisi `shuttlePosition`, berputar menghadap arah terbang dan mengecil; sapuan lewat `revealedRegion(revealProgress(t))` sebagai klip app di bawahnya dan `paintSweep` di atasnya; kilatan kecil saat `impactT` memakai putih dan limau. Hapus pemain lama, api, bara, serpihan, `burnFrontX`, `_frontPoints`, dan konstanta waktu yang tidak dipakai lagi. App di bawah tetap membesar sedikit lalu mendarat (`Transform.scale`).

- [ ] **Step 4: Bersihkan `theme.dart`.** Hapus `fireCore`, `fireYellow`, `fireOrange`, `fireRed`, `char`, `ash`, serta `skin`, `skinShade`, `hair`, dan `featherBlueOnDark` bila tidak dipakai lagi (cek dengan `grep` sebelum menghapus; `featherBlueOnDark` dan lainnya mungkin dipakai `YbLogoMark`). Perbarui komentar.

- [ ] **Step 5: Perbarui dokumen.** Ganti baris "Splash animasi smash" di `docs/KONDISI_APLIKASI.md` dan sebut perubahan di `docs/DESIGN.md` bila ada kata api.

- [ ] **Step 6: Periksa dengan mata.** Jalankan app (`flutter run`) di simulator, rekam atau ambil tangkapan beberapa bingkai splash (awal, ancang-ancang, kena, lanjutan, tengah sapuan) dan pastikan: karakter terbaca di atas latar, raket tidak menembus, kok mengarah ke kanan bawah, sapuan mulai dari pojok kanan bawah, tidak ada warna api.

- [ ] **Step 7: Verifikasi akhir**

Run: `flutter analyze` — Expected: `No issues found!`
Run: `flutter test` — Expected: semua lolos.
