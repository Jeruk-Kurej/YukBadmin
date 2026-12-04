# Commit untuk Jason (UI/UX)

Bagian dari perubahan 2–4 Desember 2026 (mode Admin, Tips/Edukasi, Info Lomba + Midtrans, langganan toko, foto ke Supabase, foto profil, realtime). Dibagi per jobdesk; setiap orang meng-commit bagiannya sendiri dari akunnya.

## Urutan (penting)

App baru bisa di-build setelah **ketujuh** commit masuk, karena bagian-bagiannya saling memakai. Jadi commit dan push **berurutan**, setiap orang `git pull` dulu sebelum mulai:

1. Filemon (Backend) — `1-filemon-backend.zip`
2. Bryan (Software Engineer) — `2-bryan-data.zip`
3. Bryan (Software Engineer) — `3-bryan-admin.zip`
4. Anjello (Frontend) — `4-anjello-frontend.zip`
5. Jason (UI/UX) — `5-jason-uiux.zip`
6. Mario (QA) — `6-mario-qa.zip`
7. Hanzelius (PM) — `7-hanzelius-pm.zip`

## Langkah

1. Pastikan berada di branch `hanzel` dan sudah terbaru:
   ```bash
   git checkout hanzel
   git pull
   ```
   Commit dasarnya `79f20e2` ("Seragamkan komponen iOS dan alur daftar PB"). Kalau `git log` belum memuat commit itu, jangan lanjut; tanya Hanzelius.
2. Ekstrak zip ini **di folder root repo** (folder yang berisi `pubspec.yaml`), timpa berkas yang ada. Struktur foldernya sudah sama dengan repo.
3. Tambahkan hanya berkas milikmu:
   ```bash
   git add \
  docs/DESIGN.md \
  lib/core/widgets/photo.dart
   ```
4. Commit (tanpa atribusi AI, sesuai CLAUDE.md):
   ```bash
   git commit -m "UI/UX: komponen foto (carousel, penampil layar penuh, PhotoStrip) dan arah desain"
   ```
5. Push: `git push`, lalu kabari orang berikutnya.

## Berkas di zip ini (2)

- `docs/DESIGN.md`
- `lib/core/widgets/photo.dart`
