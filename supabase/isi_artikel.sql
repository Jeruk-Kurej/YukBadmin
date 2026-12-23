-- Isi awal Tips dan Edukasi untuk server.
-- Sama dengan seedArticles di lib/features/content/data/content_repository.dart.
-- Jalankan sekali di Supabase SQL Editor. Aman dijalankan ulang:
-- artikel dengan id yang sama diperbarui, bukan digandakan.

begin;

insert into public.articles
  (id, kind, topic, title, summary, body, source_name, source_url, author, published_at)
values
  ('artikel-01', 'tips', 'strategi',
   'Susy Susanti: belajar membaca lawan sendiri',
   'Legenda tunggal putri Indonesia mengingatkan: saat bertanding, pemain sendiri yang paling menentukan, bukan pelatih.',
   'Kepada CNN Indonesia (Januari 2026), Susy Susanti menasihati pemain muda agar tidak selalu bergantung pada pelatih. Menurutnya, saat pertandingan berjalan, peran pelatih hanya sekitar 20 sampai 30 persen. Sisanya ada di tangan pemain: membaca permainan lawan dan mengubah cara main sendiri.

Cara melatihnya di PB:
1. Di gim pertama, perhatikan satu hal saja dari lawan, misalnya sisi mana yang lebih lemah, forehand atau backhand.
2. Saat jeda, tentukan rencanamu sendiri sebelum bertanya ke teman atau pelatih.
3. Setelah main, catat satu hal yang berhasil dan satu yang belum.

Pelatih tetap penting saat latihan. Tetapi di lapangan, kebiasaan berpikir sendiri inilah yang membuat permainanmu berkembang.',
   'CNN Indonesia', 'https://www.cnnindonesia.com/olahraga/20260131120049-170-1323080/nasihat-susy-susanti-pemain-jangan-selalu-andalkan-pelatih', 'Tim YukBadmin', '2026-12-04 09:00:00+07'),
  ('artikel-02', 'tips', 'strategi',
   'Hendra Setiawan: di ganda, komunikasi nomor satu',
   'Ditanya soal kunci kekompakannya dengan Mohammad Ahsan, Hendra menjawab singkat: komunikasi.',
   'Saat ditanya kunci sukses berpasangan dengan Mohammad Ahsan, Hendra Setiawan menjawab kepada Antara (2019) bahwa di ganda, komunikasi adalah yang terpenting.

Komunikasi tidak harus panjang. Untuk ganda di PB, sepakati tiga hal sebelum main:
- Kata singkat untuk bola di tengah, misalnya "aku" atau "kamu", supaya tidak saling menunggu.
- Siapa yang mengambil bola tanggung di depan net.
- Satu kalimat penyemangat setelah kehilangan poin, bukan saling menyalahkan.

Setelah gim, luangkan satu menit untuk membahas satu poin yang kacau. Pasangan yang terbiasa bicara makin jarang bertabrakan di lapangan.',
   'Antara Jogja', 'https://jogja.antaranews.com/berita/390940/ini-kunci-sukses-ahsanhendra', 'Tim YukBadmin', '2026-12-03 09:00:00+07'),
  ('artikel-03', 'tips', 'mental',
   'Greysia Polii: kalau mental siap, fisik akan mengikuti',
   'Juara Olimpiade Tokyo 2020 ini menempatkan kesiapan mental sebagai dasar sebelum fisik.',
   'Menjelang Olimpiade Paris 2024, Greysia Polii berbicara tentang Apriyani Rahayu dan Siti Fadia Silva Ramadhanti. Kepada Antara (Februari 2024) ia menyampaikan bahwa kalau mentalnya sudah siap, fisiknya akan mengikuti.

Untuk pemain biasa, artinya: sebelum memaksa badan, siapkan kepala dulu.
- Datang ke lapangan dengan satu tujuan kecil, misalnya servis pendek masuk 8 dari 10.
- Saat lelah atau tertinggal, ingat tujuan itu, bukan skornya.
- Tidur cukup sebelum hari main. Badan yang lelah membuat pikiran cepat menyerah.

Mental yang siap bukan berarti tidak pernah gugup. Artinya kamu tetap tahu apa yang mau dilakukan walau sedang gugup.',
   'Antara Kalbar', 'https://kalbar.antaranews.com/berita/568638/apri-fadia-berada-dalam-kondisi-mental-yang-siap-jelang-olimpiade-2024-paris', 'Tim YukBadmin', '2026-12-02 09:00:00+07'),
  ('artikel-04', 'tips', 'mental',
   'Viktor Axelsen: kerja keras, tapi tetap bersenang-senang',
   'Juara Olimpiade asal Denmark ini mengingatkan pemain muda bahwa menikmati permainan sama pentingnya dengan latihan keras.',
   'Dalam tips untuk pemain muda yang dimuat The Star (November 2024), Viktor Axelsen menekankan dua hal yang berjalan bersama: bekerja keras dan bersenang-senang.

Banyak pemain berhenti main bukan karena kurang bakat, tetapi karena latihan terasa seperti beban. Beberapa cara menjaga rasa senang:
- Selingi latihan drill dengan gim santai bersama teman.
- Rayakan kemajuan kecil, misalnya rally pertama yang lebih dari 20 pukulan.
- Main dengan lawan yang sedikit lebih kuat, bukan yang jauh lebih kuat, supaya tetap tertantang tanpa patah semangat.

Kalau kamu menikmati prosesnya, kamu akan datang lagi minggu depan. Kebiasaan datang rutin itulah yang membuatmu naik level.',
   'The Star', 'https://thestar.com.my/sport/badminton/2024/11/02/viktor-offers-tips-for-youngsters-to-achieve-smashing-success', 'Tim YukBadmin', '2026-12-01 09:00:00+07'),
  ('artikel-05', 'tips', 'mental',
   'Hendra Setiawan: fokus, sabar, jangan buang poin sendiri',
   'Hendra meminta Leo/Bagas lebih fokus, dan mengakui ia dan Ahsan pernah kalah karena kurang sabar.',
   'Usai Olimpiade Paris 2024, Hendra Setiawan berpesan kepada ganda putra Leo Rolly Carnando/Bagas Maulana agar lebih fokus, menjaga keinginan untuk menang, serta tetap kompak dan saling bicara. Kepada iNews ia juga mengakui bahwa dalam pertandingannya bersama Ahsan, mereka kurang sabar dan terlalu banyak membuat kesalahan sendiri.

Di level PB pun begitu: banyak poin hilang bukan karena pukulan lawan, tetapi karena pukulan sendiri yang keluar atau menyangkut di net.
- Saat rally panjang, pilih pukulan aman ke tengah lapangan lawan daripada memaksa smash dari posisi sulit.
- Hitung kesalahan sendiri dalam satu gim, lalu targetkan berkurang di gim berikutnya.
- Tunggu bola yang benar-benar tanggung sebelum menyerang.',
   'iNews', 'https://www.inews.id/sport/all-sport/hendra-setiawan-beri-wejangan-ke-leobagas-harus-lebih-fokus-lagi/all', 'Tim YukBadmin', '2026-11-30 09:00:00+07'),
  ('artikel-06', 'tips', 'teknik',
   'Viktor Axelsen: kuasai dasar-dasarnya dulu',
   'Menurut Axelsen, pemain muda perlu menguasai pukulan serang dasar, bertahan, kuda-kuda, dan langkah kaki.',
   'Dalam tipsnya di The Star, Viktor Axelsen menyebut fondasi yang perlu dikuasai pemain muda: pukulan serang dasar, bertahan, kuda-kuda, dan langkah kaki. Ia juga menekankan pentingnya mengikuti arahan pelatih.

Untuk pemula di PB, urutan latihannya bisa seperti ini:
1. Kuda-kuda: lutut sedikit ditekuk, berat badan di ujung kaki, raket di depan dada.
2. Langkah kaki: latihan bayangan ke enam sudut lapangan tanpa shuttlecock.
3. Bertahan: minta teman melakukan smash pelan, kembalikan ke belakang lapangan.
4. Serangan dasar: clear, drop, dan smash dari posisi yang sudah siap.

Pukulan tipuan bisa menunggu. Dasar yang kuat membuat pukulan lain lebih mudah dipelajari.',
   'The Star', 'https://thestar.com.my/sport/badminton/2024/11/02/viktor-offers-tips-for-youngsters-to-achieve-smashing-success', 'Tim YukBadmin', '2026-11-29 09:00:00+07'),
  ('artikel-07', 'tips', 'fisik',
   'Viktor Axelsen: pemulihan jangan dibuat rumit dulu',
   'Axelsen menyarankan pemain muda tidak terburu-buru memakai cara pemulihan yang rumit. Jaga dulu kebiasaan dasarnya.',
   'Axelsen juga berpesan soal pemulihan. Kepada The Star, ia menyarankan pemain muda tidak membuat pemulihan terlalu rumit terlalu dini.

Pemulihan dasar untuk pemain PB:
- Tidur cukup, terutama malam sebelum dan sesudah main.
- Minum air sebelum, selama, dan sesudah main.
- Pendinginan ringan lima menit setelah main: jalan santai, lalu peregangan.
- Beri jeda satu hari kalau badan masih sangat pegal.

Kebiasaan sederhana yang dilakukan rutin lebih berguna daripada cara rumit yang hanya dicoba sekali.',
   'The Star', 'https://thestar.com.my/sport/badminton/2024/11/02/viktor-offers-tips-for-youngsters-to-achieve-smashing-success', 'Tim YukBadmin', '2026-11-28 09:00:00+07'),
  ('artikel-08', 'edukasi', 'raket',
   'Apa arti kode 3U, 4U, dan 5U di raket?',
   'Kode U menunjukkan kelas berat raket. Makin besar angkanya, justru makin ringan raketnya.',
   'Di raket sering tertulis kode seperti 3U, 4U, atau 5U. Kode ini menunjukkan kelas berat raket tanpa senar. Menurut panduan Central Sports:
- 3U: sekitar 85–89 gram
- 4U: sekitar 80–84 gram
- 5U: sekitar 75–79 gram

Selisihnya hanya beberapa gram, tetapi terasa saat mengayun ratusan kali dalam satu sesi. Raket yang lebih ringan lebih mudah digerakkan cepat.

Fakta kecil: angka U yang makin besar berarti raket makin ringan, kebalikan dari yang sering dikira orang.',
   'Central Sports', 'https://centralsports.co.uk/blogs/badminton-blog/badminton-racket-weight-guide-uk-3u-vs-4u-vs-5u', 'Tim YukBadmin', '2026-12-04 09:00:00+07'),
  ('artikel-09', 'edukasi', 'raket',
   'Head heavy, even, atau head light, apa bedanya?',
   'Titik keseimbangan mengubah rasa raket saat diayun, tetapi tidak menjamin pukulan jadi lebih kuat.',
   'Titik keseimbangan (balance point) menunjukkan di mana berat raket terkumpul.

- Head heavy (kepala berat): berat lebih banyak di kepala raket. Menurut Badminton Warehouse, raket ini bisa butuh usaha lebih untuk dipercepat dan disiapkan lagi saat adu pukulan cepat.
- Head light (kepala ringan): berat lebih dekat ke gagang, sehingga ganti arah terasa lebih mudah.
- Even balance (seimbang): jalan tengah di antara keduanya.

Fakta yang sering keliru: titik keseimbangan bukan janji tenaga lebih besar. Rasa raket berubah, tetapi kuatnya pukulan tetap ditentukan teknik dan cara mengayun.',
   'Badminton Warehouse', 'https://www.badmintonwarehouse.com/blogs/news/badminton-racket-balance-point-explained', 'Tim YukBadmin', '2026-12-03 09:00:00+07'),
  ('artikel-10', 'edukasi', 'senar',
   'Senar kencang, apa pasti lebih baik?',
   'Pemain baru disarankan memakai tegangan sekitar 22–24 lbs. Senar yang lebih kendur lebih memaafkan dan ramah untuk lengan.',
   'Tegangan senar diukur dalam pon (lbs). Panduan Central Sports menyarankan sekitar 22–24 lbs untuk pemain di 12 bulan pertamanya, dan 20–22 lbs untuk anak-anak atau pemain yang sangat baru.

Tegangan yang lebih rendah:
- lebih memaafkan saat shuttlecock tidak kena tengah senar;
- membuat tenaga lebih mudah keluar;
- lebih ramah untuk lengan dan bahu.

Tegangan yang lebih tinggi memberi kontrol lebih tajam, tetapi butuh ayunan yang sudah terlatih. Jadi senar sekencang milik pemain profesional belum tentu cocok untuk pemula.',
   'Central Sports', 'https://centralsports.co.uk/pages/badminton-string-tension-guide', 'Tim YukBadmin', '2026-12-02 09:00:00+07'),
  ('artikel-11', 'edukasi', 'grip',
   'Grip handuk dan overgrip, bedanya apa?',
   'Grip handuk terbuat dari katun dan unggul menyerap keringat. Overgrip menambah tebal gagang raket.',
   'Grip adalah lapisan pembungkus gagang raket. Dua jenis yang sering ditemui:

- Grip handuk (towel grip): terbuat dari katun, dan keunggulan utamanya menyerap keringat. Cocok untuk tangan yang mudah berkeringat.
- Overgrip: lapisan tipis yang dipasang di atas grip bawaan, dan menambah ukuran gagang.

Karena overgrip menambah tebal gagang, satu lapis tambahan bisa membantu kalau gagang terasa terlalu kecil di tangan.',
   'Decathlon', 'https://decathlon.com/blogs/sports-advice/how-to-choose-your-badminton-grip-or-overgrip', 'Tim YukBadmin', '2026-12-01 09:00:00+07'),
  ('artikel-12', 'edukasi', 'kok',
   'Ada berapa helai bulu di satu shuttlecock?',
   'Shuttlecock bulu dibuat dari sekitar 16 helai bulu angsa atau bebek yang ditancapkan pada dasar gabus.',
   'Shuttlecock bulu terdiri dari sekitar 16 helai bulu angsa atau bebek yang saling menumpuk dan ditancapkan pada dasar gabus berbentuk setengah bola. Beratnya hanya sekitar 4,75–5,50 gram.

Bulu ini rapuh, sehingga shuttlecock bulu cepat rusak kalau sering dipakai. Karena itulah shuttlecock sintetis dikembangkan sebagai pilihan yang lebih awet.

Fakta kecil: lain kali kamu membuka tabung shuttlecock baru, coba hitung bulunya.',
   'Wikipedia', 'https://en.wikipedia.org/wiki/Shuttlecock', 'Tim YukBadmin', '2026-11-30 09:00:00+07'),
  ('artikel-13', 'edukasi', 'kok',
   'Apa arti angka 76–79 di tabung shuttlecock?',
   'Angka di tabung shuttlecock menunjukkan kecepatannya. Makin kecil angkanya, makin lambat shuttlecock-nya.',
   'Di tabung shuttlecock sering tertulis angka seperti 76, 77, 78, atau 79, kadang juga 1 sampai 4. Angka ini menunjukkan kecepatan shuttlecock. Menurut panduan Decathlon, makin kecil angkanya, makin lambat shuttlecock tersebut.

Kenapa ada beberapa kecepatan? Udara memengaruhi laju shuttlecock. Untuk tempat yang panas, lembap, atau tinggi di atas permukaan laut, disarankan shuttlecock dengan angka lebih kecil.

Jadi kalau shuttlecock di GOR-mu terasa terlalu cepat atau terlalu lambat, cek angka di tabungnya.',
   'Decathlon', 'https://www.decathlon.com/blogs/sports-advice/how-to-choose-the-right-shuttlecock', 'Tim YukBadmin', '2026-11-29 09:00:00+07'),
  ('artikel-14', 'edukasi', 'kok',
   'Seberapa cepat smash tercepat di dunia?',
   'Rekor Guinness pukulan badminton tercepat dipegang Satwiksairaj Rankireddy dari India, tercatat pada 2023.',
   'Pada 14 April 2023, pemain ganda India Satwiksairaj Rankireddy mencatat pukulan badminton tercepat versi Guinness World Records: 565 km/jam. Pengukurannya dilakukan di pabrik Yonex di Soka, Saitama, Jepang.

Kecepatan itu jauh melampaui kecepatan puncak mobil balap Formula 1.

Fakta kecil: shuttlecock bisa melesat secepat itu karena sangat ringan, tetapi bulunya juga membuatnya cepat melambat. Itu sebabnya smash sekeras apa pun tetap bisa jatuh di dalam lapangan.',
   'Guinness World Records', 'https://www.guinnessworldrecords.com/world-records/92507-fastest-badminton-hit-male', 'Tim YukBadmin', '2026-11-28 09:00:00+07'),
  ('artikel-15', 'edukasi', 'sepatu',
   'Kenapa sepatu lari tidak cocok untuk badminton?',
   'Sepatu lari kurang stabil untuk gerak ke samping. Sepatu badminton memakai sol karet yang anti-selip.',
   'Badminton penuh gerak ke samping, berhenti mendadak, dan lompatan. Menurut Victor, sepatu lari kurang punya kestabilan ke samping yang dibutuhkan badminton karena banyak bagian jaring (mesh), tumit lebih tinggi, dan bantalan tengah yang lebih empuk. Victor juga menyebut sepatu lari bisa menambah risiko pergelangan kaki terkilir.

Sepatu badminton memakai sol karet yang anti-selip dan tahan aus, supaya kaki tetap mencengkeram saat bergerak cepat.

Fakta kecil: sepatu yang terlihat mirip belum tentu sama fungsinya. Pembedanya ada di kestabilan ke samping dan cengkeraman sol.',
   'Victor Indonesia', 'https://id.victorsport.com/blog/article/why-are-badminton-shoes-a-must', 'Tim YukBadmin', '2026-11-27 09:00:00+07')
on conflict (id) do update set
  kind = excluded.kind, topic = excluded.topic, title = excluded.title,
  summary = excluded.summary, body = excluded.body,
  source_name = excluded.source_name, source_url = excluded.source_url,
  author = excluded.author, published_at = excluded.published_at;

commit;
