# YukBadmin: arah desain

Dibaca sebelum mengubah tampilan, di app (Flutter) maupun di Figma. Acuan sejak 28 November 2026 adalah halaman Figma **"Final Design V5"** (node `748:4344`), terutama baris "V5 Final" (Beranda, Cari PB, Perlengkapan, Akun, Riwayat transaksi, Notifikasi, terang dan gelap). "Final Design v4" (node `654:3932`) tinggal arsip.

## 0. Desain 2 Januari 2027 (yang berlaku)

Semua layar dipasang ulang mengikuti desain terkunci: pemain, pengurus, toko, dan admin. **Kalau bagian lain dokumen ini bertentangan, bagian ini yang berlaku.** Aturan gaya per HP (§1a), ringan di HP lama (§6a), dan pemeriksaannya (§9) tetap.

**Warna**

| Peran | Nilai | Dipakai untuk |
|---|---|---|
| Latar | `#FCFCFA` (`YbColors.bg`) | Hampir putih, bukan krem |
| Limau `#D5E88A` | `YbColors.accent` | Satu tombol utama per layar |
| Biru `#1C4570` | `YbButtons.blue` | Tindakan di dalam isi: Bayar, Jawab, Cek, Tandai lunas, Kabari |
| Kuning | `warning`, `YbBrand.dueBar` | Hanya iuran, jatah, pengingat, dan yang perlu ditindak |
| Merah | `error` | Galat dan hapus |
| Hijau | `success` | Sudah beres |
| Titik biru | `YbNewDot` | Kabar baru di chip dan baris admin. Di tab selalu angka merah |

**Bentuk**

- Radius: `sm` 8, `md` 12, `lg` 16, tombol 12, lembar 22.
- Kartu biasa bertepi tipis. **Tepi gelap 1,5 hanya untuk yang perlu ditindak** (`YbCard(highlight: true)`). Info biasa ditulis rata tanpa kotak.
- Kepala layar biru malam dengan satu angka besar (`YbText.score`) kalau layarnya memang tentang angka: iuran, kas, rekap, paket, statistik.
- Kotak level F sampai S selebar 41 dp, tujuh dalam satu baris di HP 360 dp. Di layar yang lebih sempit mengecil bersama.
- Jaring net (`YbNetStrip`) hanya di Info lomba, Lombaku, dan halaman paket.

**Pola yang dipakai ulang**

- `YbCourtEmpty`: layar kosong, yaitu lapangan hijau, gambar, judul, lalu satu tombol.
- `YbOffline(onRetry:)`: galat internet, dengan tombol coba lagi.
- `YbNightSegmented`: segmen di kepala gelap, dengan angka atau titik biru.
- `YbFacts`: pasangan keterangan dan isi, tanpa kotak.
- `pbCoverShade()` untuk sampul PB yang tinggi, `pbBandShade()` untuk pita PB yang pendek. Yang kedua gelap di kiri supaya garis lapangan tidak mencoret nama PB.
- `GoneAndKept`: "Ikut terhapus" dan "Tetap ada" sebelum menghapus.

**Halaman yang isinya berubah saat ditindak** (misalnya status besar di kepala yang berganti setelah tombol di bawah ditekan) memakai `SingleChildScrollView`, bukan `ListView`. Bagian `ListView` yang sudah tergulir keluar layar membuat pembaca layar Flutter galat.

**Tulisan:** tanggal lengkap dengan tahunnya, kalimat pendek, hapus memakai ikon tong sampah. Istilah tetap: member, tetap atau insidental, shuttlecock. Tahap servis: Dikerjakan, Jadi, Dikabari, Diambil.

## 1. Arah: sporty dan hidup, tetap jelas

UAT menilai tampilan v4 terlalu polos. V5 memberi energi olahraga tanpa mengorbankan kejelasan: YukBadmin tetap dipakai di sela urusan lain (cek jadwal, konfirmasi ikut, kirim bukti transfer).

- **Hero biru malam di atas layar tab.** Beranda dan Akun memakai hero dengan tepi bawah melengkung seperti busur (`YbArcHero`); Cari PB, Perlengkapan, dan layar dorongan memakai kepala biru malam dengan lembar terang bersudut atas melengkung (`YbSheetHeader`).
- **Limau sebagai aksen yang jelas:** tombol utama di hero, label sorotan di kartu PB. Kartu dan tiket ditekan seluruhnya, tanpa tombol panah atau tombol kecil di dalamnya. Di luar hero, limau tetap hemat.
- **Judul dan angka tebal tegak** (`YbText.hero`, `YbText.score`), seperti Large Title iOS.
- **Daftar berkelompok** untuk menu, pengaturan, dan daftar orang.
- **Privasi di depan:** jumlah yang ikut ditampilkan sebagai ikon orang tanpa nama.

## 1a. Satu app, dua gaya platform (22 Desember 2026)

Diputuskan Hanzelius: **iPhone mengikuti Apple HIG, Android mengikuti Material 3**, dari satu kode. Ini menggantikan aturan lama "rasa iOS di semua platform". Kalau bagian lain dokumen ini bertentangan, bagian ini yang berlaku.

**Sama persis di kedua platform:** warna, mode terang dan gelap, font, logo, pembuka smash, maskot, hero berbusur, garis lapangan, net, judul bilah atas di tengah, tiket sesi, papan skor, semua kartu dan stiker, tombol utama limau, serta isi dan urutan layar.

**Mengikuti HP:** kontrol sistem dan cara berpindah halaman.

| Bagian | iPhone | Android |
|---|---|---|
| Tab bar (`YbTabBar`) | Kaca mengambang, ikon SF Symbols | `NavigationBar` menempel, penanda `primarySoft`, ikon Material |
| Pindah halaman | Geser dari kanan, geser tepi kiri untuk kembali | Transisi Android, gestur kembali prediktif. Android 13 ke bawah: `YbLightPageTurn` (§6a) |
| Tombol kembali (`ybBackIcon`) | Chevron | Panah |
| Bilah ringkas dan bar tombol bawah (`YbGlass`) | Kaca buram | Warna penuh |
| Efek tekan | Redup sebentar | Riak |
| `YbSwitch`, `YbLoading`, slider | Cupertino, kapsul | Material dengan warna app |
| Dialog (`YbAlertCard`) | Kartu membulat, tombol pil, hanya ditutup lewat tombol | Dialog Material, tombol teks, boleh ditutup dengan menekan di luar |
| `showYbActionSheet` | Action sheet tanpa ikon, pilihan yang menghapus merah dan paling atas, "Batal" terpisah di bawah | Lembar bawah berisi daftar berikon, pilihan yang menghapus merah |
| Menu lainnya (`ybMoreIcon`) | Tiga titik mendatar | Tiga titik tegak |
| Tanda pilihan (`SelectMark`) | Lingkaran bercentang | Tombol radio, atau kotak centang kalau boleh lebih dari satu |
| Jam (`showYbTimeWheel`), tanggal (`pickYbDate`) | Roda per 5 menit, kalender asli iOS | Jam Material 24 jam, kalender Material |
| Chip dan segmen aktif | Isi limau dan garis tepi | Ditambah centang |
| Area sentuh (`ybMinTap`) | 44 | 48 |
| Tombol navigasi HP | Tidak ada | Selalu tampil. Tab bar dan tombol bawah app berada di atasnya, dan latarnya diteruskan sampai tepi bawah layar |

**Pilihan admin:** di Akun, admin bisa memilih "Gaya app" Ikut HP, iOS, atau Android (`lookProvider`, `lib/app/look.dart`) untuk memeriksa dan mendemokan kedua gaya di satu HP. App dimulai ulang dengan pembuka smash. Yang tetap mengikuti HP asli: pembayaran, login Google, kalender asli iOS, papan ketik, dan izin.

Cara memakainya:

- Layar memakai komponen `Yb…`, bukan kontrol Material atau Cupertino mentah (`AlertDialog`, `Switch`, `CupertinoSwitch`, `DropdownButton`, `PopupMenuButton`, `ChoiceChip`, `CircularProgressIndicator`).
- Percabangan platform hanya lewat `lib/app/platform.dart` (`ybIos`, `ybMinTap`, `ybBackIcon`, `ybMoreIcon`, `ybOverlay`), dan sebaiknya hanya di komponen bersama.
- Tombol kembali Android di layar tab: ke tab pertama dulu (`YbTabBack`), lalu keluar app. Menekan tab yang aktif menggulir halaman ke atas.
- Formulir dibungkus `DiscardGuard(dirty:)` supaya isian tidak hilang tanpa ditanya.
- HP dikunci tegak, tablet bebas diputar.
- Tes gaya iOS berjalan sebagai iOS lewat `TargetPlatformVariant`; bawaan tes adalah Android.
- Setiap halaman diperiksa dengan panduan resmi kedua HP di `test/tap_target_test.dart` (§9).

## 2. Warna

Hanya dari `YbColors` di `lib/app/theme.dart` (variabel Figma "YukBadmin Warna v3", mode Terang dan Gelap). Tidak ada kode warna langsung di layar.

| Peran | Token app | Terang | Gelap | Aturan |
| --- | --- | --- | --- | --- |
| Latar halaman | `bg` | #FCFCFA | #101820 | |
| Kartu | `surface` | #FFFFFF | #1C2835 | |
| Teks | `ink`, `muted` | #152334, #5A6877 | #F0F3F6, #BCC8D4 | `muted` hanya keterangan, minimal 12 px |
| Aksi utama | `primary`, `onPrimary` | #1C4570, putih | #A9C8EF, #10263E | Tombol utama, tautan, pilihan aktif. Teks di atasnya selalu `onPrimary`, bukan `Colors.white` |
| Pilihan | `primarySoft` | #E1ECF8 | #2C425C | Latar chip terpilih |
| Garis | `control`, `line` | #6A7888, #E1E5E8 | #8592A2, #2C3846 | `control` untuk kolom isian dan tombol kedua |
| Kartu gelap | `night`, `onNight` | #0D1D2E, putih | #13283F, #F0F3F6 | Hero dan kepala halaman. Sama di kedua mode |
| Merek | `YbBrand.nightRaised`, `nightGlow`, warna bulu logo | #1E3A5C, #244B76 | sama | Chip dan panel di atas hero, logo |
| Sorotan | `accent`, `onAccent`, `accentSoft` | #D5E88A | #D5E88A | Satu sorotan per layar |
| Status | `success`, `warning`, `error`, `pending` + `…Soft` | | | Hanya untuk arti. Teks di atas `error` memakai `onError` |
| Grafik | `YbChart.first`, `YbChart.second` | biru #2F5C9E, hijau #7F9A2E | #5B93D6, #8CA62F | Dua deret di grafik batang. Tetap beda bagi yang buta warna, dan tidak berarti baik atau buruk |

Dilarang: ungu, gradasi warna-warni, teks bergradasi, `Colors.white` di atas `primary` atau `error` (di mode gelap keduanya terang).

## 3. Tipografi

Tiga keluarga huruf yang dibundel di `assets/fonts` (`YbFonts`), sama di iPhone dan Android: **Bricolage Grotesque** untuk judul, **Plus Jakarta Sans** untuk isi, dan **Barlow Condensed** untuk angka papan skor.

- `YbText.hero`: judul hero dan nama PB di kartu, 700 tegak (46 di Beranda, 32 judul layar tab, 22 nama PB).
- `YbText.display`: judul seksi 20 semi tebal, judul kartu 17–18, judul layar dorongan 20.
- `YbText.score`: angka papan skor (tanggal, jam sesi), 700 tegak dengan angka tabular.
- `YbText.body`: isi 15, keterangan 13 `muted`.
- Tombol 16 semi tebal, kalimat biasa. Angka format Indonesia ("Rp150.000"), elipsis "…".

## 4. Bentuk dan jarak

- Tepi layar 16 px. Jarak antarseksi 24–28 px, judul seksi ke isinya 10 px.
- Radius: `sm` 8, `md` 14 (kolom isian, kotak tanggal), `lg` 22 (kartu, daftar berkelompok, sheet), `button` 28 (tombol: bulat penuh saat satu baris, tetap rapi saat tulisannya dua baris), `pill` (kolom cari, tab bar).
- Slider (`ybSliderTheme` di `lib/app/slider_shapes.dart`, 6 Desember 2026): di iPhone gaya iOS 26, di Android bentuk Material 3. Pegangan iOS kapsul putih 38×24 dengan bayangan lembut `night`, sedikit membesar saat digeser. Jalur 6 pt membulat (`primary` terisi, `control` 25 % sisanya). Tanpa titik langkah, tanpa riak, dan tanpa label melayang (nilainya sudah tertulis di samping judul). Area sentuh tetap 44 pt. Berlaku untuk `Slider` dan `RangeSlider` lewat tema, jadi layar tidak perlu mengatur warna sendiri.
- Kedalaman kartu (`YbDepth`, 25 Desember 2026): **semua kartu, daftar berkelompok, dan keadaan kosong bertepi tegas** 1,5 px warna `popEdge`, tanpa bayangan. Itu sudah bawaan `YbCard`, `YbGroup`, dan `YbEmptyState`, jadi halaman baru otomatis setema. **Hanya formulir yang memakai `YbCardLook.soft`**: garis rambut 1 px warna `line` dan bayangan lembut dua lapis berwarna `night` (tanpa bayangan di mode gelap), supaya isiannya yang menonjol. Bayangan padat hanya untuk sorotan utama (lihat Arah "Lapangan" di bawah). Hero berbusur dan chip pintasan di tepinya tetap berbayangan lembut.
- Hero berbusur: selisih tinggi sisi dan tengah busur 26–34 px. Lembar terang: sudut atas 28 px.
- Area tekan minimal 44 di iPhone dan 48 di Android (`ybMinTap`).

## 5. Komponen (di `yb_widgets.dart` dan `manage_widgets.dart`)

- **`YbLogo` / `YbLogoMark`** (`yb_brand.dart`): logo kok lima bulu (biru malam, dua biru, dua limau), sama dengan komponen "V5 / Logo" di Figma. `onDark: true` di atas biru malam.
- **`YbArcHero`**: hero biru malam berbusur dengan garis lapangan samar. Dipakai Beranda (logo, sapaan, keadaan hari ini; tombol Cari PB hanya untuk yang belum punya PB) dan Akun (profil, panel Level dan Mode).
- **`YbSheetHeader`**: kepala biru malam dengan lembar terang melengkung di bawahnya (Cari PB, Perlengkapan, Riwayat transaksi, Notifikasi). Tombol ikon di atasnya memakai `YbNightIconButton`.
- **`YbNightHeader` + `YbNightLayout`** (`yb_brand.dart`): kepala biru malam di atas lembar terang. `back: false` untuk layar tab pengurus (Member, Jadwal, Iuran): judul `YbText.hero` 32 dan satu `YbNightPill` ("+ Tambah", "+ Buat sesi") atau `YbNightIconButton` di kanan. `back: true` (bawaan) untuk layar tujuan (Detail member, Iuran sesi, Kehadiran, Profil PB, Pengurus PB, Sistem iuran, Pembatalan, Impor, Catat pemakaian, dan sejak 5 Desember 2026 juga Bantuan, PB tersimpan, PB-ku, Tips/Edukasi, Info lomba, Lombaku, Riwayat pembayaran): tombol kembali bulat, judul 20, aksi teks `YbNightTextButton` ("Simpan", "Lihat"), dan satu kalimat keterangan di `bottom`. `onBack` untuk kembali ke langkah sebelumnya di layar yang sama. Formulir tetap terang dengan `YbFormHeader` (lihat di bawah dan §5a).
- **`YbFormHeader`** (`manage_widgets.dart`): kepala formulir terang. Judul 17 di tengah, sejajar `YbBackButton` (kalau `back`), dengan `trailing` di kanan ("Lewati", hapus produk); subjudul opsional di tengah di bawahnya. Tanpa ikon di atas judul (diputuskan 12 Desember 2026). `YbNightHeader(back: true)` juga menaruh judul di tengah.
- **Detail PB**: hero berfoto 380 dengan label sorotan (`PbHighlightTag`), level `YbText.hero` 40, nama 32, lalu lembar terang melengkung 28 dan strip angka papan skor (tempat terisi, per sesi, per minggu). Di bawahnya: *Siapa yang diterima* (jenis member dan tes level, masing-masing dengan arti singkat), kartu *Cocok buat kamu* yang menyebut alasannya, *Aturan main* sebagai papan bernomor, dan papan jumlah member di atas daftarnya. Tidak ada deretan pil di halaman ini. Tombol simpan bulat di atas foto (`SaveStar(onNight: true)`); bar bawah hanya "Tanya pengurus". Setelah hero tergulir, nama PB tampil di bilah atas.
- **Beranda pengurus**: `YbArcHero`, panel angka `YbBrand.nightRaised` dengan `YbText.score`.
- **`YbGroup` + `YbListRow`**: daftar berkelompok. Baris: ikon dalam lingkaran atau avatar, judul, subjudul, lalu tag atau panah. Lingkaran ikon bawaan `primarySoft` dengan ikon `primary`; ikon yang menyatakan status diberi `iconTone` (misalnya `success` untuk "Semua iuran lunas", `warning` untuk "belum lunas") dengan pasangan warna yang sama dengan `YbTag`.
- **`YbSectionTitle`**: judul seksi 20 dengan tautan opsional di kanan, polos tanpa hiasan (dua garis miring limau dibuang 23 Desember 2026).
- **`YbSegmented`**: pilihan 2–3 opsi tetap (Ikut/Tidak ikut, Mendatang/Riwayat, Masuk/Daftar, Sistem/Terang/Gelap).
- **`YbChoiceChip`**: chip pil; terpilih = isi limau dan garis `popEdge`. Di Android ditambah centang. `round: true` untuk kotak level F–S dan hari, disusun dengan `YbEqualChips`: tujuh kotak sama lebar dalam satu baris, dan celah di antaranya ikut bisa ditekan. Kalau hurufnya terlalu besar, dibagi dua baris.
- **`YbPullDown`** (`core/widgets/pull_down.dart`): pilihan dari daftar pendek (hari, topik artikel) memakai menu yang menempel di tombolnya, dengan centang di kiri pilihan aktif. Jangan memakai sheet dari bawah untuk dropdown.
- **`YbTextLink`** (`yb_widgets.dart`): tautan biru bergaris bawah di antara isi halaman, misalnya "Punya lomba? Promosikan di sini" dan "Terdekat dari Universitas Ciputra". Pembukanya (`lead`) abu-abu tanpa garis. Isi `gutter` kalau tautannya ada di tepi layar, supaya area sentuhnya melebar tetapi tulisannya tetap sejajar.
- **`YbNightSearch`** (`core/widgets/night_search.dart`): kolom cari putih berbentuk pil di kepala biru malam. Dipakai Cari PB dan Pilih lokasi.
- **`showYbHalfSheet`** (`core/widgets/half_sheet.dart`): sheet penjelasan (misalnya "Arti level") terbuka dua pertiga layar dengan grabber, lalu ditarik ke atas oleh pengguna. Tanpa tombol X. Selama isinya belum habis, tepi bawahnya menipis, supaya isi yang terpotong pas di antara dua baris tidak dikira sudah selesai.
- **`LevelHeading`**: label "Level" dengan ikon "?" persis di sebelahnya (bukan tautan rata kanan), membuka "Arti level".
- **`LevelScale`** (`level_guide.dart`): urutan F sampai S yang hurufnya makin besar, di atas biru malam. Dipakai untuk **menampilkan** level: panel Akun dan kepala "Arti level". Hurufnya tidak pernah diberi kotak atau bulatan, karena itu bentuk pilihan (`YbChoiceChip`) dan orang mengira bisa ditekan.
- **`YbTabBar`** (gaya iPhone; Android lihat §1a): tab bar pil mengambang dengan latar buram. Satu kapsul abu-abu bergeser halus ke tab aktif (320 ms, easeOutCubic, getar ringan), ikon dan teks tab aktif berwarna `primary`, tab lain `muted`, seperti tab bar iOS. Ikon tab memakai `CupertinoIcons` (gaya SF Symbols): garis saat tidak aktif, isi saat aktif (`house`/`house_fill`, `bag`/`bag_fill`, `person_crop_circle`/`person_crop_circle_fill`, dan seterusnya), bukan ikon Material. Kacanya memakai `YbGlass` (buram 24, latar `bg` 72 %, garis tipis), sama persis dengan bilah judul ringkas di atas. Shell memasang `Scaffold(extendBody: true)`, jadi isi halaman tab lewat di balik kaca. Padding bawah isi gulir di halaman tab memakai `ybScrollBottom(context)` (sudah termasuk tinggi tab bar) supaya item terakhir bisa digulir sampai di atas tab bar. Peta PB tidak lewat di balik tab bar karena panel bawahnya harus tetap terlihat.
- **Kartu PB** (`PbPhotoCard`): foto dengan gradasi, label kuota di kiri atas, level `YbText.hero` di kanan atas, nama tebal; di bawahnya jadwal, iuran `YbText.score`, jumlah dan jenis member.
- **Tombol:** utama pil 52 `primary`; kedua bergaris `control` 44. Satu tombol utama per kartu.
- **`TourBanner`**: kartu putih dengan ikon lampu limau, tombol "Mulai tur" dan tutup.
- **Kotak tanggal**: latar `accent`, hari singkat kapital kecil + tanggal `YbText.score` (Jadwal pengurus).
- **Tiket sesi** (`SessionTicket`, Beranda): potongan tanggal limau, garis sobekan putus-putus dengan dua lubang, badan `night` berisi foto PB sangat tipis (opasitas ±0,34, ditutup gradasi `night` dari kiri supaya teks terbaca; tanpa foto, garis lapangan putih samar). Isi: jenis sesi kapital kecil, jam `YbText.score`, nama PB putih tebal di barisnya sendiri (selalu utuh, tidak dipendekkan), tempat, jumlah yang ikut, dan label status kalau sudah menjawab ("Kamu ikut", "Bayar Rp…", "Tidak ikut"). Tanpa tombol: seluruh tiket ditekan untuk menjawab ikut atau batal di halaman PB-ku.
- **Hari kosong** (`EmptyDayCard`, Beranda): kartu putih bertepi tegas, lencana kok miring di depan net samar, "<Hari> masih kosong" dan "Cari PB yang main hari itu". Sengaja beda dari tiket supaya tidak terbaca sebagai jadwal. Seluruh kartu membuka Cari PB yang tersaring ke hari itu.
- **Seksi kosong di tengah halaman** (`YbEmptyCard`): bentuk yang sama dengan Hari kosong untuk seksi yang tetap tampil walau belum ada isinya. Tanpa `onTap`, kartunya hanya memberi tahu dan tidak bertanda panah. Halaman yang seluruhnya kosong tetap memakai `YbEmptyState`.
- **Bilah kaca di semua layar (5 Desember 2026):** setiap bilah yang melayang di atas isi memakai `YbGlass` dan isi tergulir lewat di baliknya. (1) Bilah judul ringkas: semua layar punya judul yang ikut tergulir lalu bilah ringkas kaca muncul di atas. Layar tab memakai `YbCollapsingTitle`; layar dorongan memakai `YbCollapsingTitle(back: true)` sehingga bilah ringkasnya juga berisi tombol kembali; `YbNightLayout` sudah otomatis begitu (kepala biru malam ikut tergulir lewat `NestedScrollView`, jadi daftar di dalamnya jangan diberi `controller` sendiri). Bilah ringkas hanya berisi kembali dan judul; aksi seperti "Simpan" tetap di kepala besar atau bar bawah. Pasang `YbCollapsingTitle` di luar `SafeArea` supaya tinggi status bar terbaca. (2) Bar tombol bawah (`BottomActionBar`) dipasang lewat `YbGlassBottomLayout(body:, bar:)` atau `Scaffold(extendBody: true, bottomNavigationBar:)`; daftar di dalamnya memakai `ybScrollBottom(context)` dengan context di bawah layout itu (lewat `Builder`).
- **Kaca iOS 26 (1 Desember 2026):** tab bar kaca buram mengambang dengan kapsul abu-abu yang bergeser; bilah judul ringkas tembus pandang dan buram (latar `bg` 88 %, supaya tulisannya terbaca di atas kartu biru malam dan foto gelap); alert `confirmProceed` dan `confirmDestructive` berupa kartu membulat 32 dengan judul rata kiri dan dua tombol pil berdampingan; di Detail PB, "Tanya" jadi tombol ikon bulat di kiri "Gabung".
- **Konsistensi iOS (1 Desember 2026, lanjutan):** semua dialog memakai `YbAlertCard` dan semua sakelar memakai `YbSwitchTile` atau `YbSwitch`; keduanya mengikuti HP (§1a). Tombol teks di kepala biru malam (`YbNightTextButton`, misalnya "Lihat") berupa kapsul kaca. Kolom rupiah memakai `RupiahInputFormatter` (titik ribuan otomatis). Tombol "Masuk dengan Google" mengikuti pedoman merek Google (`GoogleBrand`, logo "G") dan ada di bawah "Masuk dengan email". Detail PB memakai `YbCollapsingTitle` yang sama dengan layar tab.
- **Judul gaya iOS:** semua teks tegak (tanpa miring). `YbText.hero` = Large Title tebal 700, `YbText.score` = angka tabular tebal. Layar tab (Beranda, Cari PB, Perlengkapan, Akun, dashboard Kelola PB) dibungkus `YbCollapsingTitle`: judul besar ikut tergulir, lalu bilah judul ringkas 17 di atas muncul pelan setelah digulir 56 px. Bilah itu hanya judul, sentuhan diteruskan ke isi.
- **Gabung PB:** satu daftar "Status gabung" (tag `JoinStageTag`) untuk permintaan di app dan WhatsApp. Baris dari app membuka Detail PB (atau PB-ku kalau diterima); hanya baris WhatsApp yang membuka lembar penanda status. Bar bawah Detail PB: "Tanya" bergaris di kiri, "Gabung" terisi di kanan (lebih lebar).
- **Perlengkapan:** kepala ringkas (judul, cari, pintasan saran satu baris berikon), lalu chip kategori berikon yang bisa digeser, lalu langsung produk. Produk pertama harus terlihat tanpa menggulir.
- **Pesan singkat** berupa kapsul mengambang di kedua platform. Gaya kontrol lain mengikuti HP, lihat §1a.
- **Tanggal dan jam:** pakai `pickYbDate` (di iOS kalender asli sistem, di Android Material) dan `showYbTimeWheel` (roda jam di iOS, jam Material di Android). Jangan memanggil `showDatePicker` atau `showTimePicker` langsung.
- **Ganti mode tetap di tab Akun (29 Desember 2026).** Yang berganti hanya isi dan tab bar-nya, karena orangnya sedang di Akun dan belum tentu mau ke beranda mode itu.
- **Hierarki navigasi (Apple HIG):** halaman utama hanya yang ada di tab bar (Beranda, Cari PB, Perlengkapan, Akun). Semua subhalaman, dan subhalaman di dalamnya, punya tombol kembali (chevron) di kiri atas. Peta PB adalah subhalaman `/cari/peta`; mengetuk tab Cari PB kembali ke daftar.
- **Beranda punya tugas sendiri, bukan salinan Cari PB.** Member: keadaan hari ini di hero, kalender mini tujuh hari lalu tiket sesi besar (`SessionTicket(large: true)`) atau kartu hari kosong di bawahnya (6 Desember 2026: tanggal dalam lingkaran gaya Kalender iOS tanpa kotak putih, terisi `primary` saat dipilih, bergaris saat hari ini, titik di hari yang ada sesi; tekan hari untuk melihat tiketnya), dan Iuranku (hanya saat ada tagihan). Belum punya PB: langkah memulai (preferensi, simpan PB, minta gabung), status permintaan gabung, dan PB tersimpan.
- **Beranda lebih tegas (11 Desember 2026):** judul hero `YbText.hero` 46 dengan jarak baris 1,0 ("Main lagi / Rabu.", "Hari ini / waktunya main."; baris kedua limau, tidak pernah kalimat negatif). Untuk member, di bawah judul ada papan skor `nightRaised` berisi tiga angka `YbText.score` 36 (sesi 7 hari, belum dijawab, belum lunas); angka yang perlu ditindak berwarna limau, dan tiap angka membuka halamannya. Yang belum punya PB tidak mendapat papan skor (angka nol tidak berarti), cukup tombol Cari PB. Ajakan tur dipindah ke bawah bagian pribadi pertama supaya tiket atau langkah memulai tetap di layar pertama. Iuranku (belum lunas) dan Kas PB-mu memakai kartu satu angka besar (`YbText.score` 44, Kas dengan bilah lunas tipis); Iuranku diletakkan sebelum PB-ku.
- **Kartu sorotan bergaya stiker (11 Desember 2026):** kartu angka besar di Beranda (Iuranku saat belum lunas, Kas PB-mu) memakai `YbDepth.pop(fill)`: isi berwarna (limau untuk tagihan, lalu kuning dan merah kalau telat; `primarySoft` untuk kas), garis tepi 1,5 dan bayangan padat bergeser 3×5 berwarna `YbDepth.popEdge` (biru malam di terang, hampir hitam di gelap), plus ilustrasi garis raket dan kok di kanan. Dipakai hemat, satu atau dua kartu per layar, supaya kartu putih lain tetap tenang dan kartu ini terbaca sebagai sorotan. Pita komunitas, latar garis lapangan, dan judul seksi besar dicoba lalu dibatalkan.
- **Ragam model kartu (11 Desember 2026):** supaya tidak monoton, tiap jenis kartu punya model sendiri. *Stiker* (`YbDepth.pop` + `YbRacketArt`) untuk sorotan yang perlu ditindaklanjuti: Iuranku, Kas PB-mu, dan banner penasihat di Perlengkapan. *Cap stiker* untuk kotak tanggal lomba (`CompetitionDateBox`): tepi dan bayangan tegas, miring −3°, di atas kartu putih biasa. *Garis putus-putus tanpa isi* untuk ajakan opsional yang bisa ditutup (`TourBanner`). *Tiket* tetap untuk sesi, *poster biru malam* tetap untuk Tips Legenda, dan *kartu gambar* tetap untuk Tahukah Kamu?. Kartu daftar (PB-ku, produk) tetap putih tenang.
- **Beranda dirampingkan (11 Desember 2026):** daftar PB-ku dan Kas PB-mu dihapus dari Beranda karena mengulang jalan yang sudah ada (tautan "PB-ku" di judul Jadwalmu, tab Cari PB, dan statistik "Iuran lunas" di dasbor Kelola). Iuranku hanya tampil saat ada tagihan; kalau semua lunas, papan skor hero sudah menulis "Lunas". Urutan member: hero → Jadwalmu → ajakan tur → Iuranku (kalau ada) → komunitas. Catatan Kas PB-mu di dua butir sebelumnya tinggal sejarah.
- **Aturan gaya stiker (11 Desember 2026, disepakati tim):** gaya stiker (neo-brutalisme lembut: tepi gelap 1,5, bayangan padat 3×5 tanpa blur, isi warna rata, ilustrasi garis badminton) adalah aksen, bukan gaya utama. Desain tetap minimalis: paling banyak satu kartu stiker per layar, hanya untuk hal yang perlu ditindak atau dipromosikan. Sisanya kartu putih tenang. Jangan dipakai untuk daftar, formulir, atau kartu yang berulang. Kalau ragu, jangan pakai.
- **Variasi tema stiker (11 Desember 2026):** satu bahasa visual (tepi gelap, bayangan padat, warna rata), bentuk berbeda per tempat, tetap satu sorotan per layar. `YbDepth.pop(fill, circle:, offset:, radius:)` memberi variannya: *kartu stiker limau* dengan ilustrasi (Iuranku, banner penasihat Perlengkapan); *stiker putih* tanpa warna (ajakan "Punya toko perlengkapan?" di Akun); *cap bulat* (`_StepMark` Langkah memulai: putih bernomor, limau bercentang); *lencana miring* (ikon `YbEmptyState`, `accentSoft`, miring −4°); *cap tanggal* miring (Info lomba). Elemen kecil memakai bayangan 2×3, kartu 3×5.
- **Tema stiker diperkuat di isi (11 Desember 2026):** tab bar dan bilah judul sengaja tidak memakai gaya stiker (kapsul tab limau sempat dicoba lalu dibatalkan); temanya dibawa lewat isi, dengan varian berbeda per jenis kartu. `YbCard(look:)` punya empat gaya: `edged` (bawaan sejak 25 Desember 2026: tepi tegas tanpa bayangan), `sticker` (tepi `popEdge` 1,5 + bayangan padat 3×5), `board` (papan skor, lihat di bawah), dan `soft` (hanya formulir). *Kartu PB* (`PbPhotoCard`): `sticker`, dengan garis tegas di antara foto dan info. *Kartu produk*: `edged`, harga pindah ke label stiker limau miring di sudut foto (`_PriceTag`). *Kartu lomba*: `edged`, sorotannya cap tanggal. *Tiket sesi*: bayangan padat 3×5 dan bingkai limau tipis tercetak 6 px di dalam badan tiket. *Chip pilihan aktif*: limau bertepi dengan bayangan 2×3. *Label "Ramah pemula"*: stiker limau miring. *Tips Legenda* (`LegendTipCard`): tepi limau (`accent`) dan bayangan padat gelap 3×5, isi tidak berubah. *Tahukah Kamu?* (`FactCard`): tepi tegas dan bayangan padat (sejak 24 Desember 2026). Formulir tetap biasa.
- **Akun, mode gelap, dan halaman daftar (11 Desember 2026):** `popEdge` di mode gelap kini abu-biru terang (`0xFF8394AA`), bukan hampir hitam, supaya tepi dan bayangan stiker tetap terlihat di latar gelap. `YbGroup(look: YbCardLook.sticker)` memberi kelompok baris tepi tegas dan bayangan 2×3; dipakai di grup Akun. Baris Bantuan di Akun dihapus karena sudah ada tombol tanya di kepala Akun. Ajakan "Punya toko perlengkapan?" jadi kartu stiker limau (`_ShopInvite`) dengan cap ikon miring dan panah bulat. Daftar panjang memakai `YbPager`: panah bulat, "Halaman", kotak limau berisi nomor yang bisa diketik, lalu "dari N" (bentuk ini sejak 23 Desember 2026). Kotaknya selalu tepat di tengah dan tidak bergeser. Papan angka iOS tidak punya tombol Lanjut, jadi nomor diterapkan setelah jeda mengetik 0,9 detik atau saat kotak ditinggalkan; nomor di luar jangkauan memunculkan "Isi nomor halaman 1 sampai N." Tidak tampil kalau hanya satu halaman: Cari PB 5 PB per halaman, Member 10 per halaman; halaman kembali ke 1 saat filter berubah.
- **Label di foto PB (11 Desember 2026):** semua label bergaya stiker, bentuknya beda menurut arti. "Ramah pemula": stiker limau miring kiri. "Sisa N slot" (dulu "Kuota tinggal N"): stiker putih miring kanan, angka memakai huruf skor; tetap putih di mode gelap. "Slot penuh" (dulu "Kuota penuh"): cap merah bertepi ganda, huruf kapital, miring seperti stempel. "Kamu member/pengurus/menunggu": lencana kapsul tegak dengan ikon di lingkaran berwarna status, tepi dan bayangan padat 2×2.
- **Mode Pengurus, Toko, dan Admin (11 Desember 2026):** mengikuti pola mode pemain di layar tab utama. Kelompok baris memakai `YbGroup(look: YbCardLook.sticker)`; daftar yang bisa panjang memakai `YbPagedGroup` (10 per halaman, `YbPager` di bawahnya, kembali ke halaman 1 saat isinya berubah). *Pengurus*: kartu sesi berikutnya di dasbor stiker putih; ajakan "Punya catatan member lama?" kartu stiker limau dengan tombol gelap; menu Kelola PB, daftar Member, Permintaan gabung, serta grup "Perlu ditindak" dan "Per sesi" di Iuran bergaya stiker; ringkasan iuran stiker putih; kartu sesi di Jadwal bertepi tegas. *Toko*: baris paket toko stiker; daftar produk berhalaman. *Admin*: ringkasan bulan stiker putih; daftar Konten, Lomba, dan Toko berhalaman. Formulir dan halaman detail tetap biasa. Keadaan kosong di ketiga mode ini juga kartu stiker (`YbEmptyState(look: YbCardLook.sticker)`); di mode pemain tetap lembut. Banner ajakan tur (`TourBanner`) kini berisi warna permukaan di dalam garis putus-putusnya, karena banner ini menumpang di lengkung hero biru tua dan judulnya hilang kalau tanpa isi.
- **Formulir (11 Desember 2026):** kolom isian diam tetap bertepi tipis; saat diisi memakai `YbStickerInputBorder` (tepi `popEdge` 1,5 dan bayangan padat 2×3 di luar kolom) lewat `focusedBorder` di tema, jadi berlaku di semua formulir. Formulir panjang dibagi `FormSection` (nomor di lingkaran stiker limau + judul bagian): Daftarkan toko dan Profil toko (Identitas toko, Kontak dan lokasi, Jam buka dan deskripsi) serta Profil PB (Identitas PB, Tentang PB, Iuran dan kontak). Daftarkan PB tidak, karena sudah bertahap. Kolom yang boleh dilewati memakai `LabeledField(optional: true)`, yang menulis "(opsional)" abu-abu di samping namanya. Tombol utama di `BottomActionBar` jadi stiker limau dengan tepi gelap; saat ditekan bayangannya menyusut, saat nonaktif abu tanpa bayangan. Sampul toko bertepi tegas dan, tanpa foto, berisi gambar raket samar; logo tanpa nama memakai ikon toko, lalu inisial begitu nama diketik.
- **Pilihan bersegmen dan peran (11 Desember 2026):** `YbSegmented` (Tampilan di Akun, Mendatang/Riwayat di Jadwal, dll.) kini jalur bertepi `popEdge` 1,5 dengan pilihan aktif stiker limau. Di Peran lain, mode aktif berupa label limau lembut bercentang, mode lain tombol stiker putih "Beralih". Baris sakelar Privasi diberi ruang 14 di atas dan bawah supaya tidak mepet tepi kartu.
- **Arah "Lapangan" (11 Desember 2026), menggantikan takaran stiker di atas:** gaya stiker terasa terlalu komik, jadi bayangan padat dikurangi. **Bayangan padat hanya untuk sorotan utama**: tiket sesi, kartu ajakan limau (Punya toko perlengkapan?, Punya catatan member lama?, kartu iuran di Beranda, promo Perlengkapan), dan tombol utama di `BottomActionBar`. Grup daftar, keadaan kosong, kartu PB, kolom isian, chip, pilihan bersegmen, pager, cap langkah, label relasi, tombol "Beralih", serta Tips Legenda kini **bertepi tegas tanpa bayangan**. Kartu Tahukah Kamu? dikecualikan: sejak 24 Desember 2026 berbayangan padat lagi, karena Hanzelius lebih suka bentuk itu. Penggantinya ciri badminton: `YbCardLook.board` (papan skor: isi biru malam, angka besar putih dan limau) untuk kartu angka ringkasan (ringkasan iuran, kehadiran, ringkasan admin). Sudut garis lapangan limau (`court`) sempat dipakai lalu dibuang karena terlalu samar dan tidak berdampak; kartu sesi berikutnya di dasbor kembali bertepi tegas biasa; `YbNetPattern` (jaring net miring yang sangat samar) di kartu ajakan limau, sampul toko tanpa foto, dan pita di belakang lencana keadaan kosong. Kemiringan hanya untuk label kecil (harga, Ramah pemula, Sisa slot, cap Slot penuh, label lomba); lencana dan kartu tegak.
- **Komunitas di Beranda (2 Desember 2026):** setelah bagian pribadi, seksi Tips dan Edukasi (`ArticleCarouselSection`). Tiap seksi berupa `YbSectionTitle` dengan "Lihat semua" dan baris `ArticleCard` yang digeser ke samping (lebar ±72 % layar, sama tinggi, seluruh kartu ditekan). Seksi artikel yang kosong tidak tampil. Kartu berisi topik berikon `primary`, judul 17, ringkasan `muted`, lalu "Sumber: …" atau penulis. Halaman artikel: lihat §5c. Sumbernya dibuka di browser dalam app. Tidak ada tab baru.
- **Gaya tiket dan komik (23 Desember 2026):** tiket sesi jadi induk gaya kartu sorotan, dan sentuhan komik mengikuti warnanya: biru malam, limau, dan putih.
  - Semua kartu sorotan bertepi dan berbayangan padat sama (`YbDepth.popEdge`).
  - **Panel miring dan titik cetak** (`YbPanelPainter`, `core/widgets/comic.dart`) hanya di kartu bergambar: Selamat datang, Tahukah Kamu?, dan lembar "Bukti terkirim". Tidak untuk daftar, formulir, layar pengurus, dan layar admin.
  - **Poster pengenalan** (`intro_posters.dart`): tiga layar pertama app adalah poster satu kata, "Cari", "Main", dan "Rapi", masing-masing dengan warna latar sendiri. Di bawah katanya ada contoh isi app, jadi orang langsung tahu app ini untuk apa. Contohnya memakai widget aslinya dengan data contoh: `PbListCard` (kartu PB di Peta), `SessionTicket` (tiket sesi di Beranda), dan `PbNumbers` (angka ringkas di Beranda pengurus). Jangan menggambar tiruannya; dengan widget asli, contohnya ikut berubah saat halamannya diubah. Tanpa maskot; maskot baru menyapa di Selamat datang.
  - **Tiket** (`YbTicket`, `core/widgets/ticket.dart`): tiket sesi di Beranda dan kartu PB-ku. Belum ada jadwal = potongan putus-putus berisi kok, "Jadwal belum keluar", dan maskot hanya di kartu pertama. Tombol kecil hanya muncul kalau ada yang perlu dilakukan; tidak ada "Semua beres".
  - **Cap** (`YbStamp`): "LUNAS" di tagihan terakhir yang sudah dibayar.
  - **Iuran di Profil PB** (`FeeCards`): member tetap = kartu gantung biru malam bertali limau, insidental = tiket limau berlekuk.
  - **Tips Legenda** = kartu pemain (foto penuh, nama di pita limau). **Tahukah Kamu?** = satu bentuk kartu (`FactCard`) di Beranda, Perlengkapan, dan "Lihat semua": pertanyaan dan tombol "Lihat jawaban" di panel limau, foto asli di balik sekat miring (tanpa foto: ikon topik), tepi tegas dan bayangan padat, tanpa maskot, semua kartu sama tinggi; judul faktanya berupa pertanyaan. Langkah di Tips Legenda bernomor, setiap kotak biru di artikel selalu berjudul, dan Tahukah Kamu? menaruh gambar perbandingannya sebelum penjelasan.
  - **Ucapan asli legenda** (`LegendQuote`) menutup Tips Legenda: kartu limau dengan tanda kutip besar, ucapannya, lalu namanya saja di kanan bawah. Bukan balon berekor, karena di dekatnya tidak ada gambar orang yang sedang bicara. Tidak ada foto kecil atau baris profil, karena wajahnya sudah besar di kepala halaman, dan tidak ada media atau tanggal, karena tautan sumbernya ada di bawah artikel. Baris "Sumber: …" itu menempel di bawah isinya, 17 px, dengan nama sumbernya `primary` tebal **bergaris bawah**: mudah dilihat, tetapi tetap di bawah isi artikelnya. Tanda kutip hanya untuk kata yang benar-benar diucapkan, dan pendek (di bawah 15 kata). Media, tanggal, dan keterangan terjemahan dicatat di baris bawah ucapannya di isi artikel; baris itu tidak tampil. Poin di papannya diringkas dari yang dikatakan atletnya, dengan bahasa sehari-hari.
  - **Gambar di dalam artikel** (`ArticlePicture`) dipilih admin. Poin Tips Legenda kosong dari awal dan hanya memakai unggahan sendiri. Jenis di Tahukah Kamu? wajib bergambar: dipilih dari galeri seperti wallpaper, atau foto sendiri. Tombol "Ganti gambar" di samping gambarnya, dan "Reset" di bawahnya kembali ke gambar saat formulir dibuka. Yang tidak punya gambar tampil tulisannya saja, memakai seluruh lebarnya. Kalau hanya sebagian yang bergambar, gambarnya di kanan supaya tulisannya tetap sejajar.
  - **Galeri Tahukah Kamu?** ada di server (`artikel-media/galeri`), bukan di app. Satu gaya: biru malam, biru, limau, dan putih, latar tembus pandang, 450 x 336. Gambar baru cukup diunggah ke folder itu, dan namanya jadi sebutannya (`kepala-berat.webp`).
  - **Gerak:** sederhana dan pelan (`YbLoop`, `Mascot(float: true)`): naik turun, tangan bergerak, kok memantul. Berhenti kalau HP memakai "kurangi gerakan". Satu maskot per layar, dan tidak di layar galat atau tagihan belum lunas.
  - **Masuk:** raket besar dan "Your badminton buddy" di hero (`RacketHero`). Tombol Google tetap mengikuti aturan Google.
  - **Toko, pengurus, dan admin** ikut warna dan tepinya, tapi tetap polos. Sesi berikutnya di Beranda pengurus memakai tiket yang sama (`YbTicket(fill: surface, edge: popEdge)`), tab Produk toko memakai kepala biru malam, dan semua pilihan aktif limau, termasuk kotak level.
  - **Pengecualian tepi dan bayangan:** kartu gantung dan tiket limau di Iuran Profil PB, karena bentuknya sudah berdiri sendiri.
  - **Tanpa garis miring limau:** dibuang dari judul seksi dan dari semua hero.
  - **Status uang tanpa pil:** lunas, belum dibayar, dan menunggu dicek ditulis dengan `YbStatusText` (teks berwarna), tanpa ikon jam atau centang. `YbTag` hanya untuk jenis dan kategori.
  - **Satu daftar, satu susunan:** nama dan nominal di atas, tombol sebaris sama lebar dan sama tinggi di bawah (Iuran sesi). Status yang teksnya panjang ditaruh di `footer` baris, bukan di kanan judul.
  - **Kalimat panjang bukan judul:** cara bayar dipecah jadi judul pendek dan rincian kecil (`paymentWays`).
  - **Pindah tab** memudar singkat (`YbTabFade`); kerangka (`YbListSkeleton`) hanya saat data benar-benar dimuat.
- **Info lomba (2 Desember 2026):** seksi pertama di bagian komunitas Beranda, sebelum Tips. `CompetitionCard` berisi kotak tanggal `accent` (`CompetitionDateBox`, sama dengan Jadwal pengurus), judul, kota · tempat, lalu "Daftar sampai …" (`primary`) atau "Pendaftaran ditutup". Lomba berbayar diberi teks kecil "Promosi" (`muted`), bukan warna mencolok. Detail memakai papan skor tanggal (§5c), tombol utama "Hubungi penyelenggara", dan catatan bahwa YukBadmin tidak menerima pendaftaran. Kartu bayar (`PromoPayCard`) berupa `YbCard` bergaris, dengan label "Mode demo" kalau pembayaran disimulasikan. **Seksinya selalu ada (30 Desember 2026)**, karena dulu hilang saat belum ada lomba dan orang mengira info lomba hanya ada di Akun. Kosong: `YbEmptyCard` "Belum ada lomba", tanpa "Lihat semua". Gagal dimuat: kartu yang sama dengan "Coba lagi", tidak menyebut belum ada lomba. Di bawahnya selalu ada tautan "Punya lomba? Promosikan di sini" ke Lombaku, satu-satunya tempat mulai promosi.
- **Langganan toko (2 Desember 2026):** kartu status di atas daftar produk toko (`ShopSubscriptionCard`). Ikon dan judul menunjukkan status (aktif hijau, belum/berakhir kuning, diturunkan abu-abu), satu kalimat akibatnya untuk pemain, lalu satu tombol utama hanya kalau perlu bayar. Tanggal langganan tidak ditampilkan ke toko; admin melihatnya di tab Toko.
- **Ringkasan admin:** kartu di atas menu Akun mode Admin (bukan tab sendiri), berisi pemasukan bulan ini `YbText.score` 30, rincian per jenis, lalu tiga angka (toko tampil, lomba tayang, menunggu bayar). Rincian pembayaran ada di subhalaman "Riwayat pembayaran" dengan tombol kembali.
- **Foto produk (4 Desember 2026):** 1–5 foto. Halaman produk memakai `PhotoCarousel` (digeser sendiri, penanda `PhotoCounter` "2/5" di kanan bawah, tekan untuk layar penuh `showPhotoViewer` dengan cubit-perbesar). Kartu di Perlengkapan hanya foto utama plus "1/5" di kanan atas; **tidak ada carousel otomatis** di kartu. Formulir memakai `PhotoStrip` (label "Utama"; tekan foto lain lalu konfirmasi untuk menjadikannya utama).
- **Foto profil:** lingkaran 60 di hero Akun dengan lencana kamera kecil; ditekan untuk kamera, galeri, atau hapus. Tanpa foto tampil inisial.
- **Mode Admin:** tab bar sendiri seperti Kelola PB dan Toko. Daftar memakai `YbNightLayout` + `YbNightPill` "Tulis"; formulir terang dengan `YbFormHeader` untuk baru, kepala biru malam untuk ubah. "Turunkan" selalu lewat `confirmDestructive` dan bisa dibalik ("Tayangkan lagi"). Status turun ditunjukkan kartu di layar, supaya tetap terlihat.
- **Aksen sporty**: hero berbusur, strip angka papan skor. Semua angka dari data asli.

## 5a. Aturan aksen per jenis layar (5 Desember 2026)

Masukan tim: sebagian layar masih polos (hanya latar krem dan kartu putih). Aksen dipasang lewat komponen bersama, bukan per layar.

Status: sudah diterapkan di app (branch `hanzel`), masih menunggu persetujuan tim dan pembaruan Figma oleh Jason. Kalau ada aturan yang ditolak, cukup ubah komponennya: `YbListRow(iconTone:)`.

1. **Layar tujuan** (daftar atau ringkasan yang dibuka dari layar lain) memakai `YbNightLayout` + `YbNightHeader(back: true)`.
2. **Formulir tetap terang**, dibuka dengan `YbFormHeader`: tombol kembali dan judul di tengah dalam satu baris, subjudul opsional. Tanpa ikon.
3. **Ikon di `YbListRow`** berada di lingkaran berwarna: bawaan `primarySoft` dengan ikon `primary`; ikon yang menyatakan status memakai pasangan `…Soft`/warna status yang sama dengan `YbTag`.
4. **`YbSectionTitle`** polos, tanpa hiasan di depannya.
5. **Isian yang boleh dilewati** ditandai "(opsional)" abu-abu di samping labelnya (`LabeledField(optional: true)`), bukan label pil.

Sejak 24 Desember 2026 layar baca (artikel, toko, detail lomba) juga berkepala biru malam. Detail PB dan detail produk dibuka dengan foto besar.

| Layar | Berkas | Kepala sebelumnya | Jenis | Kepala sekarang |
|---|---|---|---|---|
| Bantuan | `account/help_page.dart` | `PageHeader` | tujuan | `YbNightLayout` |
| Riwayat pembayaran | `admin/pages/admin_summary.dart` | `PageHeader` | tujuan | `YbNightLayout` |
| PB-ku (daftar) | `club/pages/club_pages.dart` | `PageHeader` | tujuan | `YbNightLayout` |
| Info lomba (daftar) | `competition/pages/competition_pages.dart` | `PageHeader` | tujuan | `YbNightLayout` |
| Lombaku | `competition/pages/competition_pages.dart` | `PageHeader` | tujuan | `YbNightLayout` |
| Artikel per jenis | `content/pages/article_pages.dart` | `PageHeader` | tujuan | `YbNightLayout` |
| PB tersimpan | `pb/pages/saved_page.dart` | `YbPageTitle` | tujuan | `YbNightLayout` |
| Preferensi | `auth/preferences_page.dart` | teks 32 polos | formulir | `YbFormHeader` (kembali hanya saat diubah dari Akun; "Lewati" saat pertama masuk) |
| Daftarkan PB | `manage/pages/register_pb_page.dart` | teks 32 polos | formulir | `YbFormHeader` |
| Tambah member | `manage/pages/members_page.dart` | `PageHeader` | formulir | `YbFormHeader` |
| Buat sesi (lembar bawah) | `manage/pages/sessions_page.dart` | teks 22 polos | formulir | `YbFormHeader(back: false)` |
| Tulis artikel | `admin/pages/article_form_page.dart` | `PageHeader` | formulir | `YbFormHeader` |
| Promosi lomba | `competition/pages/competition_form_page.dart` | `PageHeader` | formulir | `YbFormHeader` |
| Daftarkan toko | `shop/pages/shop_form.dart` | `YbPageTitle` | formulir | `YbFormHeader` |
| Tambah/ubah produk | `shop/pages/shop_pages.dart` | `YbPageTitle` | formulir | `YbFormHeader` |
| Saran perlengkapan | `gear/pages/advisor_page.dart` | `YbPageTitle` | formulir | `YbFormHeader` |
| Detail artikel, info lomba | `article_pages.dart`, `competition_pages.dart` | `PageHeader` | baca | `YbSheetHeader` atau kepala bergambar (§5c) |
| Detail produk | `gear/pages/product_detail_page.dart` | `PageHeader` | baca | foto produk besar |
| Detail toko | `gear/pages/shop_detail_page.dart` | kepala biru malam dengan sampul | sudah beraksen | tetap |
| Peta PB | `pb/pages/search_page.dart` | `PageHeader` | khusus | `YbNightHeader`, dengan peta di bawah lengkungnya (`YbSheetCorners`) |
| Hasil saran perlengkapan | `gear/pages/advisor_page.dart` | `YbFormHeader` | tujuan | `YbNightLayout` |

`PageHeader` dan `YbPageTitle` sudah tidak dipakai di mana pun, jadi dihapus (25 Desember 2026).

## 5b. Paywall dan action sheet (13 Desember 2026)

- **Fitur berbayar ditandai sebelum ditekan:** baris Laporan kas, Rekap kehadiran, dan Pengingat lewat app (`AutoReminderRow`) berlabel "PB Plus" untuk PB Gratis (`PlusListRow`), baris Paket toko berlabel "Aktifkan" untuk toko yang belum berlangganan. Yang sudah berlangganan melihat tampilan biasa.
- **`YbPaywall`** (`core/widgets/paywall.dart`): layar penuh biru malam, penanda "tanpa paket / dengan paket" yang bergeser, contoh tampilan yang bergerak (selalu berlabel "Contoh"), maskot yang menjelaskan, dan satu tombol limau. Adegan berganti sendiri satu putaran lalu berhenti di adegan awal, selalu bisa digeser, dan diam kalau "kurangi gerakan" aktif.
- **`showYbActionSheet`** (`core/widgets/action_sheet.dart`): menghapus dengan lebih dari satu cakupan (misalnya sesi berulang) memakai lembar pilihan, bukan dialog berisi chip.

## 5c. Cocok dulu, baru dipakai ulang (24 Desember 2026)

Masukan Hanzelius: beberapa halaman terasa tempelan karena komponen yang sudah ada langsung dipakai lagi. Aturannya:

1. **Nilai dulu apakah komponennya cocok** dengan isi halaman itu. Kalau tidak, buat bentuk baru dari bahan yang sama: biru malam, limau, putih, tepi tegas, garis lapangan. Halaman tidak perlu mirip satu sama lain, asal terasa satu app.
2. **Satu bentuk, satu arti.** Bentuk di tabel ini tidak dipakai untuk isi lain.
3. Desain yang benar-benar baru ditunjukkan sebagai gambar dulu sebelum dibuat.
4. Tidak ada tepi bergerigi, dan tidak lebih dari satu hiasan dalam satu kartu.

| Bentuk | Artinya | Dipakai di |
|---|---|---|
| Tiket (`YbTicket`) | satu sesi main | Beranda, PB-ku, beranda pengurus |
| Nota (`bill_slip.dart`) | uang yang harus dibayar | PB-ku |
| Papan skor balik (`FlipDigits`) | tanggal lomba | Info lomba dan detailnya |
| Papan gantung | jam buka toko | Halaman toko |
| Rak | paket yang menampung produk | Paket toko |
| Corong | dari dilihat sampai dihubungi | Statistik toko |
| Tabel tiga kolom | siapa boleh melakukan apa | Pengurus PB |
| Kartu ajakan biru malam berbayangan limau | mengurus PB: mendaftarkan PB sendiri, atau diajak jadi pengurus | Akun, Beranda |
| Papan strategi (`HandOverCard`) | PB berpindah tangan, dari pemilik lama ke pemilik baru | Hapus akun |
| Tabel dua kolom | beda dua paket | Paket PB |
| Balon chat | pesan yang akan dikirim | Kirim pengingat |
| Kotak tujuh hari | hari main dalam seminggu | Detail PB |
| Kartu terlipat per PB | notifikasi beruntun dari PB yang sama | Notifikasi |
| Kartu tanya | fakta badminton | Tahukah Kamu? dan halamannya |
| Kartu pemain | tokoh badminton | Tips Legenda dan halamannya |
| Kotak tanggal limau | tanggal satu sesi | Jadwal pengurus |
| Papan skor biru malam (`YbCardLook.board`, `ScoreBoard`, `MoneyBoard`) | angka ringkasan satu halaman | Laporan kas, Rekap kehadiran, Pengeluaran, Yang ikut dan Kehadiran |
| Baris berwarna penuh | ikut atau hadir | Yang ikut dan Kehadiran |
| Grafik batang (`YbBarChart`) | jumlah per waktu, dengan perkiraannya | Laporan kas, Rekap kehadiran, Statistik toko |
| Baris berbatang tipis (`YbMeterRow`) | bagian dari satu jumlah | Pengeluaran per jenis, kehadiran tiap member, asal pengunjung toko |

**Notifikasi.** Nama PB jadi kepala kartunya. Notifikasi berurutan dari PB yang sama digabung dalam satu kartu terlipat; begitu disela PB lain atau jedanya jauh, mulai kartu baru, supaya urutan tanggalnya tetap benar. Ditekan, kartunya membuka versi panjang. Yang tinggal dijawab (ajakan main, ajakan jadi pengurus) punya dua tombol bergaris yang sama polosnya, supaya tidak terlihat seolah sudah dijawab. Setelah dijawab, kabarnya hilang dan muncul pesan singkat.

**Kepala halaman.** Setiap halaman dibuka dengan kepala biru malam, hero, perkenalan paket, atau `YbFormHeader`. Pengecualiannya hanya detail PB dan detail produk, yang bagian atasnya penuh foto. Halaman baru yang kepalanya lain akan gagal di `test/nav_area_test.dart`.

**Bagian bawah layar.** Tombol HP (kembali, home, aplikasi terakhir) tidak boleh menutupi isi. `YbNavArea` di atas semua halaman menyediakan tempatnya, `YbNavTint` memberi warnanya, dan isi gulir memakai `ybScrollBottom(context)`. Dijaga tes yang sama, untuk tiga tombol, garis gestur, dan garis Home iPhone.

**Layar kecil dan huruf besar.** Tidak ada kata yang patah di tengah, judul yang terpotong, atau tulisan yang keluar dari tombolnya. Alatnya di `core/widgets/fit_text.dart`:

- `YbFitText`: judul mengecil sedikit supaya seluruhnya muat dalam batas barisnya. `ybFitLines` menghitung ukurannya untuk tempat yang tingginya tetap, misalnya pita nama.
- `YbFitLabel`: tulisan tombol tetap satu baris.
- `ybFitSize`: satu ukuran huruf untuk beberapa tulisan yang bersebelahan (pilihan bersegmen, kepala tabel).
- `ybCompact`: layarnya terlalu sempit untuk isi berdampingan, jadi isi sampingnya turun ke bawah tulisan. `YbListRow` (label status di `tag`), `YbSwitchTile`, dan `YbFacts` (tombol "Salin") sudah melakukannya sendiri.
- `ybStacked`: huruf HP-nya sangat besar, jadi kolom dan tombol yang biasanya berdampingan ditumpuk. Tombol sebaris memakai `YbButtonRow`, dan angka bersebelahan memakai `YbStatRow`; keduanya mengaturnya sendiri.
- `YbTextScaler` (dipasang sekali di `main.dart`): tulisan isi membesar penuh mengikuti setelan HP, sedangkan judul dan angka besar bertambah sebanyak poin yang sama, supaya tidak memenuhi layar.
- `ybWithText`: lebar kolom atau tinggi kotak yang harus ikut membesar bersama tulisannya. Jangan menulis ukuran tetap untuk kotak yang berisi tulisan.

Label status di baris daftar diisi lewat `tag`, bukan `trailing`, supaya ikut turun. Nama PB, member, toko, dan produk harus terbaca utuh: turun sampai tiga baris dulu, baru mengecil. Harga, tanggal, dan status juga tidak boleh terpotong.

`test/small_screen_test.dart` membuka semua halaman kelima peran, akun yang masih baru, nama yang sangat panjang, dan keadaan yang jarang (kuota penuh, status gabung, PB tersimpan) di tiga ukuran:

- **HP kecil** (320 × 640, huruf 1,3): tidak ada kata yang patah, judul atau tombol yang terpotong, dan tulisan yang keluar dari tombolnya.
- **HP biasa** (360 × 740, huruf 1,15): tidak ada satu pun tulisan yang terpotong.
- **Huruf dua kali** (360 × 800, huruf 2,0): syaratnya sama dengan HP kecil. [Panduan Apple](https://developer.apple.com/design/human-interface-guidelines/accessibility) meminta tulisan bisa dibesarkan sampai paling sedikit 200 persen.

**Tombol dan formulir.**

- Tombol terisi hanya kalau sudah waktunya ditekan. "Catat kehadiran" sebelum hari sesi memakai tombol bergaris.
- "Simpan" ada di bar bawah, bukan di kepala halaman.
- Nama kolom selalu di atasnya (`LabeledField` atau `FieldLabel`), bukan di dalam kotaknya, dan contoh isinya ditulis "Misal: …". Pilihan yang membuka lembar atau kalender memakai `PickerField`, dan nominal memakai `rupiahDecoration` ("Rp" selalu terlihat). Galat memakai `FieldError`, persis di bawah kolomnya.
- Bagian formulir bernomor memakai `YbStepNumber`, sama di semua formulir.
- Pesan singkat muncul di atas bar tombol, tidak menutupinya (`YbNavArea.liftMessages`, sudah otomatis). Pesan yang bertombol diberi `persist: false`, kalau tidak Flutter membiarkannya di layar sampai ditekan.
- Lembar bawah punya pegangan atau tombol tutup, dan tidak pernah masuk ke bawah jam dan baterai (`useSafeArea: true`).
- Sakelar yang belum tersambung ke apa pun tidak ditampilkan.

### Lokasi pemain (30 Desember 2026)

- **App ini untuk semua kota.** Jangan menulis daftar kota atau wilayah di kode tampilan. Contoh isian memakai nama yang ada di mana-mana, misalnya "GOR Merdeka" dan "PB Garuda Muda".
- **Nama tempat** ditulis "Kecamatan, Kota" lewat `placeLabel`, dan **jarak** lewat `formatKm` ("< 1 km", "4,2 km", "12 km"). Jaraknya garis lurus, jadi jangan disebut waktu tempuh.
- **Pilih lokasi** (`location_page.dart`): kolom cari di kepala biru malam, lalu "Lokasi saat ini", "Pilih di peta", yang sedang dipakai, dan yang terakhir dipakai (ikon jam). Begitu diketik, isinya berganti jadi hasil pencarian. Halaman lain yang butuh lokasi pemain membuka halaman ini, bukan membuat pilihannya sendiri.
- **Izin lokasi** hanya diminta saat pemain menekan "Lokasi saat ini" atau "Ke lokasiku". Kalau ditolak, sebabnya ditulis di baris itu dengan tautan ke pengaturan HP.
- **Pilih di peta** (`location_map_page.dart`): pin diam di tengah dan petanya yang digeser. Pinnya terangkat sedikit selama petanya bergerak. Alamatnya tertulis di atas tombol "Pakai lokasi ini", dan tombol itu mati selama petanya masih terlalu jauh.
- **Pilihan yang kosong tidak ditawarkan.** Filter jarak hanya memuat jarak yang ada PB-nya.
- **Atribusi OpenStreetMap** cukup tulisan kecil "© OpenStreetMap" di sudut peta (`OsmCredit`), tanpa kotak. Jangan dihapus atau disembunyikan, karena itu syarat memakai gambar petanya. Hasil pencarian tempat tidak memakai tulisan ini.
- **Peta bisa di-zoom** dengan mencubit atau mengetuk dua kali, tanpa tombol + dan −.
- **Daftar yang urut dari yang terdekat** (Cari PB dan Perlengkapan) menulis tempat asalnya di atas daftar lewat `NearestLink`: "Terdekat dari …". Yang belum punya titik di peta ada di akhir, bukan disembunyikan.
- **Tempat toko** ditulis lewat `shopPlace`. Di kartu produk cukup kota dan jaraknya, karena kartunya sempit. Di halaman toko dan detail produk ditulis lengkap: "Sukolilo, Surabaya · 4,2 km".

### Menghapus (24 Desember 2026)

- **Menghapus selalu bergambar tong sampah** (`YbDeleteButton`, `core/widgets/delete_button.dart`), bukan tulisan merah "Hapus gambar" atau tanda X. X hanya untuk menutup, mengosongkan kolom cari, dan menolak permintaan gabung.
- **Warnanya menurut tempat:** merah di formulir dan kepala halaman terang, abu-abu di baris yang berulang (sesi, poin artikel) supaya daftarnya tidak penuh merah, putih di kepala biru malam. `tooltip`-nya menyebut yang dihapus, misalnya "Hapus sampul".
- **Foto di formulir** memakai `PhotoField`: kosong berarti satu tombol "Tambah …", terisi berarti fotonya dengan "Ganti …" dan tong sampah di bawahnya. Gambar tiap poin artikel (`ArticlePictureField`) sama, dengan tombol di samping gambarnya kalau muat, atau di bawahnya di layar sempit. Sampul PB dan toko memakai `CoverButtons` di atas fotonya, dan foto yang lebih dari satu memakai `PhotoStrip` dengan tong sampah di tiap foto.
- **Yang belum disimpan** langsung hilang tanpa ditanya, dan bisa dikembalikan lewat "Batalkan" (`showYbUndo`). Layarnya tetap di tempat, supaya kolomnya tidak hilang dari pandangan.
- **Yang sudah tersimpan** selalu ditanya dulu (`confirmDestructive`).

### Hapus akun dan pemilik baru (25 Desember 2026)

- **Hapus akun ada di Akun, di bawah Keluar**, sebagai tulisan abu-abu: mudah ditemukan, tetapi tidak menonjol. Isinya di halamannya sendiri (`DeleteAccountPage`), bukan satu kotak tanya, karena yang ikut berubah bisa banyak.
- **Nasib setiap PB terbaca sebelum tombolnya.** Tiap PB di "PB milikmu" punya satu papan strategi (`HandOverCard`): pemilik lama di kiri net, pemilik barunya di kanan, dan koknya sedang menuju ke sana. "Ganti" muncul kalau ada lebih dari satu calon. "PB yang kamu ikuti" menulis yang perlu dibereskan dulu, misalnya iuran yang belum dibayar. Lalu "Ikut terhapus" dan "Tetap ada, tanpa namamu".
- **PB tanpa member yang punya akun tetap boleh ikut terhapus**, tidak dihalangi. Papannya kosong di sebelah kanan, koknya jatuh, dan di bawahnya ada tong sampah dengan "Ikut terhapus beserta kasnya" dan alasannya.
- **Kalimatnya pendek**, paling banyak satu baris per hal. Yang bisa ditunjukkan gambarnya tidak ditulis lagi.
- **Tombolnya bergaris merah di akhir isi**, bukan di bar bawah, supaya semuanya terlewati dulu. Kotak tanyanya menyebut nama tiap PB dan pemilik barunya.
- **Tidak ada maskot, animasi, atau bujukan** di halaman ini, dan tidak ditanya alasannya.
- **Serahkan PB** ada di halaman Pengurus PB, di bawah tabel hak, dan hanya tampil untuk pemilik. Pilihannya memakai lembar yang sama (`showSuccessorSheet`). Pengurus undangan melihat "Berhenti jadi pengurus" di tempat itu.
- **Pemilik baru** mendapat kabar di Notifikasi, dan kotak "Kamu pemilik baru PB ini" paling atas di beranda pengurus sampai nomor WhatsApp-nya diisi. "Isi sekarang" langsung membuka Profil PB di bagian "Iuran dan kontak", dengan nomornya sudah terisi dari daftar member tetapi baru tampil setelah disimpan. Selama kosong, tombol WhatsApp di PB itu menampilkan pesan, bukan membuka percakapan kosong.

### Hapus dan nonaktif PB, toko, dan lomba (25 Desember 2026)

- **Menghapus PB atau toko punya halaman sendiri**, berisi apa yang hilang dan kapan. Tombolnya bergaris merah di akhir isi, seperti Hapus akun. Setelahnya tampil kartu "sedang dihapus" dengan tanggal lengkap dan tombol batal, sampai 7 hari habis.
- **Nonaktif oleh admin** selalu menyebut alasannya di kartu paling atas, dengan tombol minta tinjau ulang di dalam app. Tidak ada tautan WhatsApp ke admin.
- **Lomba yang sudah lewat** dipisah di bagian "Riwayat", dan tertulis kapan terhapus sendiri.

### Fitur yang ada di paket lebih tinggi (25 Desember 2026)

- **Beri tahu di tempatnya**, di akhir isi, bukan lewat kotak yang tiba-tiba muncul. Satu kartu bertepi tegas, daftar pendek berikon gembok, dan satu tombol ke halaman paket.
- **Sisa jatah ditulis sebelum dipakai** ("Sisa 3 dari 5 foto percobaan"). Kalau habis, jalan gratisnya tetap disebut.
- **Batas pengaman ditulis apa adanya** di halaman paket, bukan disembunyikan di balik kata "Bebas".

### Undangan pengurus (25 Desember 2026)

- **Semuanya di dalam app**, tanpa WhatsApp. Pemilik memilih dari member yang punya akun, masing-masing dengan tombol "Undang" sendiri. Lembarnya tetap terbuka dan barisnya tidak bergeser, supaya beberapa orang bisa diundang sekaligus.
- **Yang diundang** mendapat notifikasi HP, kabar di Notifikasi, dan kartu ajakan di Beranda dan Akun, semuanya dengan "Terima" dan "Tolak". Setelah diterima, "Buka" langsung membuka PB-nya di Mode Pengurus.
- **Kartu ajakannya** (`ManagerInviteCards`, 29 Desember 2026) tepat di bawah hero dan hilang setelah dijawab. Dulu ajakannya hanya di balik lonceng, jadi yang diundang mengira sudah jadi pengurus dan mencarinya di Akun. Judulnya pertanyaan ("Jadi pengurus PB Smash?") supaya jelas belum dijawab.
- **Pemilik diberi tahu tempatnya:** selama masih ada yang menunggu, di bawah daftar pengurus tertulis "Mereka tinggal menekan Terima di Beranda."
- **Pemilik mendapat kabar jawabannya**, baik diterima maupun ditolak. Yang menolak ditulis "belum bisa jadi pengurus", bukan "menolak ajakanmu".
- **Status di Pengurus PB** memakai `YbStatusText`: "Aktif" hijau, "Menunggu jawaban" abu-abu, "Menolak ajakan" kuning, dan "Belum punya akun" abu-abu untuk undangan lama yang hanya berisi nomor. Tong sampah di tiap baris selalu bertanya dulu, termasuk untuk undangan yang sudah ditolak.
- **Batas paket PB** tetap berlaku. Yang menolak tidak memakan tempat.

### Notifikasi pengurus (30 Desember 2026)

- **Lonceng yang sama untuk pemain dan pengurus** (`NoticeBell`), di kanan atas hero. Dulu di beranda pengurus tempat itu berisi tanda tanya untuk tur. Turnya sekarang dibuka dari Akun, dan pengurus baru tetap ditawari di beranda.
- **Kartunya juga sama** (`NoticeFrame`): siapa dan kapan, lalu gelembung berisi kabarnya. Yang harus dikerjakan punya satu tombol ("Terima", "Cek bukti", "Ingatkan").
- **Angka di lonceng** hanya menghitung yang menunggu pengurus, bukan semua kabar.

### Sesi dan kehadiran (30 Desember 2026)

- **Kotak tanggal** di Jadwal pengurus menulis hari, tanggal, bulan, dan tahun ("KAM 31 DES 2026"). Dulu hanya "KAM 31", jadi bulannya harus ditebak.
- **Yang ikut dan yang hadir terlihat dari jauh:** seluruh barisnya limau muda dengan label "Ikut" atau "Hadir", bukan kotak centang kecil. Sebelum hari sesi halamannya bernama "Yang ikut", sesudahnya "Kehadiran". Bentuknya sama supaya pengurus tidak belajar dua kali.
- **Jumlah lapangan** diisi dengan tombol kurang dan tambah (`CourtsField`), dan saran kuotanya 8 orang per lapangan. Yang sudah diketik pengurus tidak pernah ditimpa: muncul tautan "Pakai 24 orang untuk 3 lapangan".
- **Isian opsional yang jarang dipakai**, misalnya pelatih (`CoachField`), berupa sakelar. Kolom nominalnya baru muncul setelah dinyalakan.
- **Yang belum diisi pengurus tidak ditampilkan dan tidak ditebak**: isi iuran (`FeeCoversField`), jumlah lapangan, dan pelatih di halaman PB hanya muncul kalau ada isinya.

### Laporan dan grafik (31 Desember 2026)

- **Angka terpenting paling atas**, di papan skor biru malam, baru grafik, lalu rinciannya. Tidak perlu menggulir untuk tahu sisa kasnya.
- **Grafik batang** (`YbBarChart`): batang penuh sudah terjadi, batang bergaris putus-putus perkiraan. Paling banyak dua deret, satu sumbu, dan keterangan warna selalu ada. Satu kolom selalu terpilih, dan angkanya ditulis di halamannya, jadi grafiknya tidak pernah jadi satu-satunya cara membaca nilainya.
- **Perkiraan selalu disebut perkiraan**, dengan cara menghitungnya. Kalau datanya belum cukup, tertulis kapan perkiraannya muncul, bukan angka karangan.
- **Angka per baris berjajar lurus** (Masuk, Keluar, Sisa). Di layar kecil satu angka per baris, dan nominal turun ke bawah nama.
- **Salin dan Ekspor Excel** ada di bar bawah (`ReportBar`), sama di semua laporan.

### Kategori lomba (31 Desember 2026)

- **Satu baris per kategori** (`CategoryField`): nama, lalu usia dan level di bawahnya. Ditekan untuk mengubah, tong sampah untuk menghapus.
- **Lembarnya** bisa memilih beberapa kategori sekaligus dengan usia dan level yang sama, karena begitulah biasanya lomba dibagi. Usia dan level boleh kosong, artinya untuk semua.

### Paket PB saat mendaftar (30 Desember 2026)

- **Batas PB Gratis disebut di kolom kuotanya**, sejak diketik. Kalau lebih dari 35, pilihan paket muncul di langkah terakhir, berdampingan dengan harganya. Tidak ada yang dipaksa: PB Gratis tetap bisa dipilih, dengan kuota 35.

### Batas bayar (24 Desember 2026)

- **Kata yang dipakai: "batas bayar"**, bukan "jatuh tempo", "tenggat", atau "deadline".
- **Kartu tagihan** (kepala nota di halaman PB, Iuranku di Beranda, dan pil di PB-ku) berubah warna menurut lama telatnya (`DueStage`): limau selama belum telat, kuning `YbBrand.dueLate` setelah lewat batas bayar, merah `YbBrand.dueVeryLate` setelah telat 7 hari. Warnanya sama di mode terang dan gelap.
- **Susunan dan tinggi kartunya sama di semua warna:** judul ("Iuran belum dibayar" atau "Telat 3 hari"), nominal, lalu batas bayarnya. Jumlah harinya selalu yang sebenarnya. Tidak ada denda, layar yang menghalangi, atau tanda seru.
- **Yang buktinya sedang dicek tetap tenang**, karena tinggal menunggu pengurus.
- **Tanggal di kartu iuran ditulis lengkap** dengan tahunnya (`formatFullDate`): "Selasa, 8 Desember 2026, 19.00–21.00". `YbOneLine` membuatnya tetap satu baris, dan baru turun baris kalau layarnya sempit atau hurufnya besar.

### Ikon nota dan pengingat iuran (23 Desember 2026)

- **Ikon app (Android):** logo YukBadmin selalu utuh, ditemani nota "Rp" yang makin gawat menurut lama telatnya, dihitung sejak batas bayar. Belum telat sehari: logo biasa. 1–2 hari: nota di latar kuning. 3–6 hari: oranye, notanya tersulut. 7–13 hari: merah, notanya terbakar. 14–29 hari: hitam penuh api. 30 hari ke atas: membeku di balok es. Kalau menunggak di beberapa PB atau sesi, yang dipakai yang paling lama. Kembali ke logo biasa begitu semuanya lunas. Digambar `tool/mood_icons.py`; gambar kanan notifikasinya sama. Di iPhone tidak ada, karena iOS memunculkan peringatan setiap kali ikon diganti.
- **Kalimat notifikasi iuran:** ekspresif tetapi cocok untuk semua umur, dan tiap tahap punya rasa sendiri: santai, mengingatkan, menyentil, mendesak, serius, beku. Boleh huruf besar dan satu emoji, tetapi tidak genit, tidak mempermalukan, dan tidak memaksakan lelucon. Isinya selalu dibuka "Dari {nama PB}:", lalu nominal dan sesinya. Teksnya ada di `push_due_reminder` (migrasi `20261224100000`), dan "telat 3 hari" di sana sama dengan yang tertulis di app.
- **Lembar "Ingatkan"** (`reminder_sheet.dart`): "Kirim sekarang" dan "Pengingat otomatis" dalam satu lembar, sama untuk satu orang dan untuk semua.
- **Hanya untuk PB Plus** (30 Desember 2026): pengingat lewat app, yang terjadwal, dan ikon yang berubah. Di PB Gratis, "Ingatkan" membuka WhatsApp dengan pesan yang sudah terisi, dan satu baris berlabel "PB Plus" menawarkan yang otomatis.

## 6. Gerak

- Pindah layar bawaan platform (§1a). Tidak ada kartu yang memudar saat digulir, atau paralaks. Carousel otomatis hanya di Beranda untuk Tips Legenda dan Tahukah Kamu? (`YbAutoCarousel`): maju tiap 5 detik, berhenti saat disentuh atau saat gerak dikurangi.
- Komponen gerak kecil ada di `lib/core/widgets/motion.dart`: `YbRollingText` (angka bergulir), `YbSubmitButton` (tombol, memuat, centang), `YbCollapse` (item mengecil sebelum dihapus), dan `YbPop` (ikon membesar sebentar saat dinyalakan, misalnya bintang simpan).
- Durasi 150–250ms, yang masuk pakai ease-out, yang keluar lebih cepat (`YbMotion`).
- Hormati "kurangi gerak" (`MediaQuery.disableAnimations`).

**Kartu yang membesar menjadi halamannya (24 Desember 2026).** Yang ditekan menjadi kepala halamannya, dan kembali ke tempatnya saat ditutup. Geraknya mengikuti bentuk masing-masing, bukan satu gerak untuk semua:

| Dari | Ke | Yang terjadi |
|---|---|---|
| Kartu PB (Beranda, Cari PB, tersimpan, peta) | Profil PB | Fotonya membesar, nama PB ikut bergerak |
| Kartu produk, saran raket | Halaman produk | Gambarnya membesar |
| Tahukah Kamu? | Artikelnya | Sekat miringnya berputar menjadi batas foto dan jawaban |
| Tips Legenda | Artikelnya | Kartu pemainnya membesar, nama di pita ikut bergerak |
| Tiket sesi dan tiket PB-ku | Halaman PB-ku | Badan tiketnya membesar, sobekan tanggalnya tinggal |
| Halaman PB-ku | Profil PB | Kepalanya membuka menjadi foto |
| Info lomba | Detail lomba | Posternya membesar. Tanpa poster, tanggalnya terbalik seperti papan skor |
| Baris toko di produk | Halaman toko | Logonya pindah ke kepala halaman |
| Foto yang ditekan | Penampil foto | Fotonya membesar dari tempatnya |

- Dibuat dengan `YbSharedSource` dan `YbShared` (`lib/core/widgets/shared.dart`). Penandanya diteruskan lewat `extra` saat membuka halaman, jadi yang membesar selalu kartu yang ditekan. Bentuk yang geraknya khusus memakai `YbShared.custom`.
- Kartu yang sebagian tertutup judul ringkas atau tab bar tetap terpotong di sana saat mulai membesar dan saat kembali (`YbBehindBars`), jadi tidak pernah menimpa bilahnya.
- **Isi yang berganti di halaman yang sama** (kategori, topik, filter, halaman daftar, hari di Jadwalmu, pin peta) memudar masuk sekitar 0,2 detik dengan `YbFresh` dan `YbFreshRow`. Selama mengetik kata kunci, isinya langsung berganti.
- **Tidak diberi gerakan:** formulir, daftar di layar pengurus, toko, dan admin, baris menu, riwayat, dan bantuan. Di sana yang penting cepat.
- Halaman baru yang dibuka dari kartu bergambar memakai pola ini. Yang dibuka dari baris tulisan biasa memakai perpindahan bawaan HP saja.
- Dijaga `test/shared_transition_test.dart`: semua kartu di tabel, "kurangi gerakan", dan geser dari tepi di iPhone.

### 6a. Ringan di HP lama (24 Desember 2026)

Di Android, satu gambar kecil yang bergerak membuat seluruh layar digambar ulang di tiap bingkai. HP lama tidak sanggup kalau itu terjadi terus-menerus, jadi yang bergerak dan yang digambar dijaga sedikit.

- **Gerak yang berulang sendiri** (maskot, kok, raket) memakai `YbIdleMotion` (`idle_motion.dart`): jalan sekitar 13 detik selama terlihat, berhenti saat halaman digulir, lalu istirahat. Digulir atau dibuka lagi, geraknya mulai lagi. Jangan membuat `AnimationController.repeat()` sendiri untuk hiasan.
- **Yang tertutup tidak digambar.** Isi di bawah layar pembuka atau kerangka masuk dibungkus `YbCovered`.
- **Kartu yang membesar** hanya menggambar kartunya sendiri di atas halaman, dan tulisan yang sudah tidak terlihat tidak digambar lagi.
- **Pola dari banyak garis atau titik** digambar sekali jalan: `paintLines`, `paintNet`, serta `dashedPath` dan `dashedBox` untuk garis putus-putus (`batch_paint.dart`), `paintPrintDots` (`comic.dart`). Satu garis satu perintah membuat satu kartu berisi ratusan perintah gambar.
- **Tanpa lapisan tembus pandang sebesar layar** (`Opacity`, `FadeTransition`, `ShaderMask`). Untuk memudar, tutup dengan warna latar yang menipis (`YbTabCover`).
- **Android 13 ke bawah** memakai `YbLightPageTurn`: geraknya sama, tetapi yang digambar selalu satu halaman saja.
- **Halaman gulir** yang bukan daftar dibagi jadi beberapa `RepaintBoundary`, supaya saat digulir cukup digeser. `YbArcHero`, `YbSheetHeader`, dan `YbGroup` sudah melakukannya sendiri.
- **Daftar panjang** hanya membangun yang terlihat: baris langsung di `ListView` (`productRows`) atau berhalaman (`YbPagedGroup`).
- **Foto** dibaca sebesar yang tampil. Avatar, logo, dan pin peta memakai `YbPhoto(thumb: true)`, gambar produk di baris daftar `ProductImage(thumb: true)`.
- **Halaman promosi** (`YbPaywall`) berganti adegan satu putaran, lalu berhenti. Jeda antaradegan memakai `Timer`, bukan animasi, karena animasi tetap menggambar walau tidak ada yang bergerak.

Data dan kuota internet (26 Desember 2026):

- **Yang dibaca ulang hanya yang berubah.** Kabar realtime memuat sesi itu saja (`reload(events: …)`). Memuat semuanya memakai penanda versi (`SessionEvent.revision`): sesi yang versinya sama tidak diunduh lagi.
- **Satu halaman data, satu permintaan.** Jangan menanyakan sesuatu untuk tiap baris. Jumlah dan hitungan ikut dikirim bersama barisnya, lewat kolom hitungan di server (`docs/SUPABASE.md`).
- **Perubahan sejenis dikirim sekaligus** (`nextBatch`, paling banyak 50 baris). Ubahan untuk banyak orang ditulis sekali ke data, bukan satu per satu.
- **Foto publik diunduh sekali** lalu disimpan di HP selama 30 hari, paling banyak 50 MB (`PhotoCache`). Bukti transfer tidak pernah disimpan.
- **Izin di server** (RLS) mencari daftar id sekali, `event_id in (select …)`, bukan memanggil fungsi untuk tiap baris.

Dijaga `test/light_phone_test.dart` (layar yang didiamkan tidak menggambar apa pun, dan halaman yang digulir hanya menggambar ulang sedikit), `test/light_data_test.dart` (jumlah permintaan ke server), dan `test/photo_cache_test.dart`.

## 7. Foto dan ikon

- Foto GOR atau sesi PB sungguhan (dengan izin). Teks di atas foto memakai gradasi gelap di bagian bawah.
- Ikon isi layar: Material versi `_rounded`/`_outlined`, satu gaya. Ikon tab dan tombol kembali mengikuti HP (§1a). Tidak memakai emoji sebagai ikon.

## 8. Teks

- Kalimat aktif, sapaan "kamu", Bahasa Indonesia yang wajar.
- Tombol kata kerja + benda. Pesan galat menyebut cara memperbaiki.
- Tidak mengarang nomor kontak, ulasan, atau jumlah. Fitur yang menunggu server diberi tahu lewat pesan, bukan dipura-purakan jalan.

## 9. Aksesibilitas di Flutter

- Tombol ikon punya `tooltip`. Judul seksi `Semantics(header: true)`.
- Semua yang bisa ditekan minimal 48 dp di Android dan 44 pt di iPhone, dan punya nama untuk pembaca layar. `test/tap_target_test.dart` memeriksanya di setiap halaman, kedua gaya HP, dengan pemeriksa resmi Flutter. Satu pengecualian: di layar 360 dp, dua kotak terluar dari tujuh kotak hari atau level hanya 44 dp, karena tujuh kotak 48 dp tidak muat.
- Nama kolom dibacakan bersama kolomnya. `LabeledField` melakukannya sendiri; kolom tanpa `LabeledField` dibungkus `Semantics(label: …)`.
- Isian: `keyboardType` dan `autofillHints` yang sesuai, galat di bawah kolom.
- Tindakan menghapus selalu minta konfirmasi (`confirmDestructive`) atau ada "Batalkan" di snackbar.
- Lolos tes layar 320 × 640 dengan skala teks 1,3, termasuk balon tur, dan huruf dua kali lebih besar di layar 360 × 800. Semua halaman dibuka otomatis oleh `test/small_screen_test.dart` (§5c).

## 10. Yang tidak boleh

- Meniru identitas merek lain.
- Limau sebagai latar area luas di luar hero, atau lebih dari satu tombol utama limau di luar hero.
- Teks contoh yang tertinggal atau data karangan yang terlihat asli.

### Iuran sesi (13 Desember 2026)

Satu daftar untuk semua orang, dibagi "Belum bayar" dan "Sudah beres"; bayar di muka tidak punya daftar sendiri. "Tandai lunas" membuka action sheet Tunai atau Transfer. Transfer baru lunas setelah fotonya dilampirkan, baik oleh member maupun pengurus. Lunas tanpa bukti berarti tunai.

**Cek bukti** punya tiga pilihan: "Setujui, lunas" (uangnya pas), "Uangnya kurang" (pengurus mengisi berapa yang masuk), dan "Tolak" (fotonya salah atau uangnya belum masuk). Yang mengirim bukti selalu member; pengurus hanya mengecek. Kalau kurang:

- Uang yang masuk dibagi ke semua sesi dalam transfer itu, jadi tidak ada sesi yang lunas duluan.
- Member mendapat satu kabar "Transfermu kurang Rp…" untuk satu transfer, bukan satu per sesi. Notanya berjudul "Kurang bayar" dan menagih sisanya saja: jumlah iuran, sudah masuk, kurang.
- Member menambah satu bukti. Bukti pertama tetap tersimpan, dan pengurus melihat semuanya berdampingan ("Sudah dihitung", "Bukti baru").
- Sisanya bisa juga ditutup tunai lewat "Tandai lunas".

### Penanda member di kartu PB (13 Desember 2026)

PB yang sudah diikuti memakai stiker bersusunan sama dengan "Sisa N slot" ("Member **tetap**" atau "Member **insidental**") dan tepi kartu tebal: hijau untuk tetap, kuning (`YbBrand.amber`) untuk insidental. Pengurus dan "Menunggu diterima" tidak berubah.
