-- Isi Tips Legenda dan Tahukah Kamu? untuk server. Sama dengan seedArticles di
-- lib/features/content/data/content_repository.dart.
--
-- Jalankan di Supabase SQL Editor setelah 20261206170000_tahukah_kamu.sql.
-- Aman dijalankan ulang:
-- - artikel yang belum ada ditambahkan;
-- - artikel yang tulisannya masih bawaan diperbarui;
-- - artikel yang tulisannya pernah diubah lewat halaman admin tidak disentuh;
-- - gambar yang diganti atau dihapus lewat halaman admin tetap begitu.
--
-- Poin Tips Legenda tidak bergambar sampai admin mengunggahnya sendiri. Jenis di
-- Tahukah Kamu? memakai galeri di Storage ("gambar:nama", berkasnya
-- artikel-media/galeri/nama.webp). Foto atlet, sampul, dan foto asli per jenis
-- (artikel-12 dan artikel-15) tetap dipakai. Hasil tiap artikel tampil sebagai
-- tabel setelah dijalankan.

-- Versi sebelumnya memasang gambar bawaan di Tips Legenda. Dilepas dulu; foto
-- yang diunggah admin tidak disentuh.
update public.articles set items = (
  select jsonb_agg(
    case when t.j ->> 'image_url' like 'gambar:%' then t.j - 'image_url' else t.j end
    order by t.n
  )
  from jsonb_array_elements(items) with ordinality as t (j, n)
)
where kind = 'tips' and items @? '$[*].image_url ? (@ starts with "gambar:")';

with baru (
  id, kind, topic, title, summary, body, source_name, source_url,
  person_name, person_role, items_title, items, published_at
) as (values
  ('artikel-01', 'tips', 'strategi',
   'Susy Susanti: baca lawanmu, jangan tunggu pelatih',
   'Pelatih bisa membantu, tapi di lapangan kamu sendiri yang menentukan. Ini cara Susy Susanti membaca lawan.',
   'Susy minta pemain **tidak bergantung pada pelatih**. Begitu gim dimulai, kamu sendiri yang harus memutuskan.

“Pelatih itu hanya 20-30 persen saat pertandingan. Untuk mengingatkan, tidak untuk diandalkan.”
CNN Indonesia, 31 Januari 2026',
   'CNN Indonesia', 'https://www.cnnindonesia.com/olahraga/20260131120049-170-1323080/nasihat-susy-susanti-pemain-jangan-selalu-andalkan-pelatih',
   'Susy Susanti', 'Emas Olimpiade Barcelona 1992',
   '3 pesan Susy buat kamu', '[
    {"name": "Amati lawanmu", "description": "Cari kelebihan dan kelemahannya, sampai kamu hafal ke mana bolanya biasa diarahkan."},
    {"name": "Cari tahu kenapa kalah", "description": "Jangan cuma mendengar kata pelatih. Coba telusuri sendiri sebabnya."},
    {"name": "Siapkan strategi", "description": "Masuk lapangan dengan rencana, bukan menunggu diberi tahu."}
  ]',
   '2026-12-04 09:00:00+07'),
  ('artikel-02', 'tips', 'strategi',
   'Hendra Setiawan: di ganda, komunikasi nomor satu',
   'Tidak ada latihan rahasia. Hendra dan Ahsan jadi juara dunia karena kompak dan terus saling bicara.',
   'Apa rahasia Hendra dan Ahsan jadi juara dunia 2019? Bukan latihan khusus, tapi **terus saling bicara**.

“Menjaga kekompakan itu dari segi komunikasi. Di ganda itu komunikasi yang terpenting.”
Antara, 28 Agustus 2019',
   'Antara Jogja', 'https://jogja.antaranews.com/berita/390940/ini-kunci-sukses-ahsanhendra',
   'Hendra Setiawan', 'Emas Olimpiade Beijing 2008',
   'Coba sepakati ini sebelum main ganda', '[
    {"name": "Teriak “aku” atau “kamu”", "description": "Buat bola di tengah, biar tidak saling menunggu."},
    {"name": "Bagi tugas di depan net", "description": "Tentukan siapa yang mengambil bola tanggung."},
    {"name": "Saling menyemangati", "description": "Habis kehilangan poin, beri semangat. Jangan saling menyalahkan."}
  ]',
   '2026-12-03 09:00:00+07'),
  ('artikel-03', 'tips', 'mental',
   'Greysia Polii: capek itu wajar, siapkan mentalnya',
   'Kata Greysia, tidak ada atlet yang 100 persen fit. Yang perlu disiapkan lebih dulu adalah mentalnya.',
   'Kata Greysia, **tidak ada atlet yang 100 persen fit**. Latihan terus pasti capek, jadi mentalnya yang perlu disiapkan.

“Kalau mentalnya siap, otomatis fisiknya juga akan mengikuti.”
Antara, 27 Februari 2024',
   'Antara Kalbar', 'https://kalbar.antaranews.com/berita/568638/apri-fadia-berada-dalam-kondisi-mental-yang-siap-jelang-olimpiade-2024-paris',
   'Greysia Polii', 'Emas Olimpiade Tokyo 2020',
   'Mental juara menurut Greysia', '[
    {"name": "Kalahkan dirimu sendiri", "description": "Harapan orang lain jangan jadi beban. Jadikan pemicu semangat."},
    {"name": "Tetap konsisten", "description": "Berprestasi terus memang tidak gampang. Jaga latihanmu tetap rutin."},
    {"name": "Keluarkan yang terbaik", "description": "Apa pun hasilnya nanti, yang penting semua kemampuanmu sudah keluar."}
  ]',
   '2026-12-02 09:00:00+07'),
  ('artikel-04', 'tips', 'mental',
   'Viktor Axelsen: latihan keras, tapi tetap seru',
   'Sampai umur 15, Axelsen lebih sering main bareng teman daripada latihan privat. Rasa senang itu ia jaga sampai sekarang.',
   'Sampai umur 15, Axelsen **jarang sekali latihan privat**. Ia lebih sering main bareng teman-temannya.

“Aku masih anak kecil yang mulai main karena suka badminton.”
Video YouTube, 29 Oktober 2024. Diterjemahkan dari bahasa Inggris.',
   'YouTube Viktor Axelsen', 'https://www.youtube.com/watch?v=iUjLTT2RYFU',
   'Viktor Axelsen', 'Emas Olimpiade Tokyo 2020 dan Paris 2024',
   'Cara Axelsen menjaga rasa senang', '[
    {"name": "Serius saat latihan", "description": "Dengarkan pelatih, lalu kerjakan porsi latihanmu sampai tuntas."},
    {"name": "Sisihkan waktu main-main", "description": "Coba trick shot atau gim lucu bareng teman dan keluarga."},
    {"name": "Jangan terlalu cepat serius", "description": "Kalau semuanya terasa berat sejak awal, orang mudah berhenti."}
  ]',
   '2026-12-01 09:00:00+07'),
  ('artikel-05', 'tips', 'mental',
   'Hendra Setiawan: sudah unggul pun tetap harus sabar',
   'Hendra dan Ahsan pernah unggul 11-4, lalu kalah 17-21. Ini pelajaran yang Hendra ambil dari gim itu.',
   'Di gim pertama Japan Open 2024, Hendra dan Ahsan **unggul 11-4, tapi akhirnya kalah 17-21**.

“Lawan bermain bertahan dulu. Sementara kami jadi kurang sabar.”
iNews, 20 Agustus 2024, setelah melawan Leo/Bagas',
   'iNews', 'https://www.inews.id/sport/all-sport/hendra-setiawan-beri-wejangan-ke-leobagas-harus-lebih-fokus-lagi/all',
   'Hendra Setiawan', 'Emas Olimpiade Beijing 2008',
   '3 pelajaran dari Hendra', '[
    {"name": "Jangan lengah saat unggul", "description": "Lawan yang tertinggal bisa langsung mengubah cara mainnya."},
    {"name": "Sabar saat lawan bertahan", "description": "Kalau buru-buru ingin mematikan bola, kamu malah salah sendiri."},
    {"name": "Jaga fokus sampai akhir", "description": "Tetap kompak, terus bicara, dan jaga keinginan untuk menang."}
  ]',
   '2026-11-30 09:00:00+07'),
  ('artikel-06', 'tips', 'teknik',
   'Viktor Axelsen: kuasai yang sederhana dulu',
   'Banyak pemain ingin cepat belajar yang sulit. Axelsen menyarankan mulai dari empat dasar ini.',
   'Kata Axelsen, banyak pemain **mau belajar terlalu banyak, terlalu cepat**. Padahal yang dibutuhkan dasar yang kuat.

“Jadilah jago banget di semua hal sederhana yang kadang membosankan.”
Video YouTube, 29 Oktober 2024. Diterjemahkan dari bahasa Inggris.',
   'YouTube Viktor Axelsen', 'https://www.youtube.com/watch?v=iUjLTT2RYFU',
   'Viktor Axelsen', 'Emas Olimpiade Tokyo 2020 dan Paris 2024',
   '4 dasar yang harus kuat dulu', '[
    {"name": "Pukulan serang", "description": "Latih clear, drop, dan smash yang sederhana sampai rapi."},
    {"name": "Bertahan", "description": "Kembalikan smash lawan dengan tenang, tidak perlu gaya."},
    {"name": "Kuda-kuda", "description": "Tekuk lutut sedikit, siap bergerak ke mana saja."},
    {"name": "Langkah kaki", "description": "Bergeraklah luwes dan mengalir ke semua sudut lapangan."}
  ]',
   '2026-11-29 09:00:00+07'),
  ('artikel-07', 'tips', 'fisik',
   'Viktor Axelsen: mandi es bisa nanti, dasarnya dulu',
   'Axelsen sering ditanya soal mandi es, meditasi, dan menu makan. Jawabannya selalu sama: jangan buru-buru.',
   'Axelsen sering ditanya soal mandi es, meditasi, sampai menu makan. Jawabannya: **kuatkan dasarnya dulu**.

“Jangan bikin semuanya rumit terlalu cepat.”
Video YouTube, 29 Oktober 2024. Diterjemahkan dari bahasa Inggris.',
   'YouTube Viktor Axelsen', 'https://www.youtube.com/watch?v=iUjLTT2RYFU',
   'Viktor Axelsen', 'Emas Olimpiade Tokyo 2020 dan Paris 2024',
   'Urutannya menurut Axelsen', '[
    {"name": "Pilih latihan utama", "description": "Jangan mencoba semua cara yang kamu lihat di internet."},
    {"name": "Tambah pelan-pelan", "description": "Perkuat keseimbangan tubuh, lalu naikkan bebannya sedikit demi sedikit."},
    {"name": "Yang rumit belakangan", "description": "Mandi es dan cara pemulihan khusus bisa menunggu sampai levelmu tinggi."}
  ]',
   '2026-11-28 09:00:00+07'),
  ('artikel-08', 'edukasi', 'raket',
   'Apa arti kode 3U, 4U, dan 5U di raket?',
   'Itu kelas berat raket. Makin besar angkanya, justru makin ringan raketnya.',
   'Keliru: Angka besar berarti raketnya berat.
Benar: Angka besar justru raketnya ringan.

Selisihnya cuma beberapa gram, tapi **terasa setelah ratusan ayunan**. Raket yang ringan juga lebih mudah digerakkan cepat.

Catatan: Beratnya dihitung tanpa senar.',
   'Central Sports', 'https://centralsports.co.uk/blogs/badminton-blog/badminton-racket-weight-guide-uk-3u-vs-4u-vs-5u',
   null, null,
   'Kelas berat raket', '[
    {"name": "3U", "description": "85–89 gram. Paling berat.", "image_url": "gambar:3u"},
    {"name": "4U", "description": "80–84 gram. Di tengah.", "image_url": "gambar:4u"},
    {"name": "5U", "description": "75–79 gram. Paling ringan.", "image_url": "gambar:5u"}
  ]',
   '2026-12-04 09:00:00+07'),
  ('artikel-09', 'edukasi', 'raket',
   'Head heavy, even, atau head light, apa bedanya?',
   'Bedanya di letak beratnya: di kepala, di tengah, atau di gagang raket.',
   'Keliru: Head heavy pasti membuat pukulan lebih kuat.
Benar: Tenaga tetap datang dari teknik dan cara mengayun.',
   'Badminton Warehouse', 'https://www.badmintonwarehouse.com/blogs/news/badminton-racket-balance-point-explained',
   null, null,
   'Di mana beratnya?', '[
    {"name": "Head heavy", "description": "Berat di kepala raket. Butuh usaha lebih saat adu pukulan cepat.", "image_url": "gambar:kepala-berat"},
    {"name": "Even balance", "description": "Berat di tengah. Seimbang di antara keduanya.", "image_url": "gambar:seimbang"},
    {"name": "Head light", "description": "Berat di gagang. Lebih mudah ganti arah.", "image_url": "gambar:kepala-ringan"}
  ]',
   '2026-12-03 09:00:00+07'),
  ('artikel-10', 'edukasi', 'senar',
   'Senar kencang, apa pasti lebih baik?',
   'Belum tentu. Untuk pemain baru, senar 22–24 lbs malah lebih cocok.',
   'Mulai dari berapa?
- 20–22 lbs: Anak-anak atau pemain yang sangat baru.
- 22–24 lbs: Pemain di 12 bulan pertamanya.

Keliru: Ikuti saja tegangan senar pemain profesional.
Benar: Pemula lebih cocok dengan senar yang lebih kendur.

Catatan: Lbs (pon) adalah satuan tegangan senar.',
   'Central Sports', 'https://centralsports.co.uk/pages/badminton-string-tension-guide',
   null, null,
   'Kendur atau kencang?', '[
    {"name": "Lebih kendur", "description": "+ Tetap enak walau tidak kena tengah; + Tenaga lebih mudah keluar; + Ramah untuk lengan dan bahu", "image_url": "gambar:kendur"},
    {"name": "Lebih kencang", "description": "+ Kontrol lebih tajam; - Butuh ayunan yang sudah terlatih", "image_url": "gambar:kencang"}
  ]',
   '2026-12-02 09:00:00+07'),
  ('artikel-11', 'edukasi', 'grip',
   'Grip handuk dan overgrip, bedanya apa?',
   'Grip handuk menyerap keringat. Overgrip menambah tebal gagang raket.',
   'Kamu cocok yang mana?
- Tangan mudah berkeringat: Pakai grip handuk.
- Gagang terasa kekecilan: Tambah satu lapis overgrip.',
   'Decathlon', 'https://decathlon.com/blogs/sports-advice/how-to-choose-your-badminton-grip-or-overgrip',
   null, null,
   'Dua jenis grip', '[
    {"name": "Grip handuk", "description": "+ Menyerap keringat; Dibuat dari katun", "image_url": "gambar:handuk"},
    {"name": "Overgrip", "description": "+ Menambah tebal gagang; Lapisan tipis di atas grip bawaan", "image_url": "gambar:overgrip"}
  ]',
   '2026-12-01 09:00:00+07'),
  ('artikel-12', 'edukasi', 'kok',
   'Ada berapa helai bulu di satu shuttlecock?',
   'Sekitar 16 helai bulu angsa atau bebek, ditancapkan pada dasar gabus.',
   'Isi satu shuttlecock bulu:
- Sekitar 16 helai: Bulu yang saling menumpuk.
- 4,75–5,50 gram: Berat seluruhnya.
- Gabus: Dasarnya, berbentuk setengah bola.

Penasaran? Lain kali kamu membuka tabung baru, **coba hitung bulunya**.',
   'Wikipedia', 'https://en.wikipedia.org/wiki/Shuttlecock',
   null, null,
   'Bulu atau sintetis?', '[
    {"name": "Shuttlecock bulu", "description": "- Rapuh, cepat rusak; Dari bulu angsa atau bebek", "image_url": "gambar:bulu"},
    {"name": "Shuttlecock sintetis", "description": "+ Lebih awet; Dibuat karena bulu asli rapuh", "image_url": "gambar:sintetis"}
  ]',
   '2026-11-30 09:00:00+07'),
  ('artikel-13', 'edukasi', 'kok',
   'Apa arti angka 76–79 di tabung shuttlecock?',
   'Itu kecepatannya. Makin kecil angkanya, makin lambat lajunya.',
   'Kapan pilih angka kecil?
Di tempat yang **panas, lembap, atau tinggi** dari permukaan laut, karena udara memengaruhi laju shuttlecock.

Shuttlecock di GOR-mu terasa terlalu cepat atau lambat? **Cek angka di tabungnya.**

Catatan: Ada juga tabung yang memakai angka 1 sampai 4.',
   'Decathlon', 'https://www.decathlon.com/blogs/sports-advice/how-to-choose-the-right-shuttlecock',
   null, null,
   'Dari lambat ke cepat', '[
    {"name": "76", "description": "Paling lambat.", "image_url": "gambar:76"},
    {"name": "77", "image_url": "gambar:77"},
    {"name": "78", "image_url": "gambar:78"},
    {"name": "79", "description": "Paling cepat.", "image_url": "gambar:79"}
  ]',
   '2026-11-29 09:00:00+07'),
  ('artikel-14', 'edukasi', 'kok',
   'Seberapa cepat smash tercepat di dunia?',
   '565 km/jam. Rekor Guinness ini milik Satwiksairaj Rankireddy, pemain ganda dari India.',
   'Kenapa tetap jatuh di dalam lapangan?
Shuttlecock sangat ringan, jadi **melesat cepat di awal**. Tapi bulunya juga membuatnya **cepat melambat**.',
   'Guinness World Records', 'https://www.guinnessworldrecords.com/world-records/92507-fastest-badminton-hit-male',
   null, null,
   'Rekor smash tercepat', '[
    {"name": "565 km/jam", "description": "Jauh lebih cepat dari mobil Formula\u00a01. Tercatat 14 April 2023 di pabrik Yonex di Soka, Jepang.", "image_url": "gambar:79"}
  ]',
   '2026-11-28 09:00:00+07'),
  ('artikel-15', 'edukasi', 'sepatu',
   'Kenapa sepatu lari tidak cocok untuk badminton?',
   'Kurang stabil untuk gerak ke samping, jadi pergelangan kaki lebih berisiko terkilir.',
   'Badminton penuh **gerak ke samping, berhenti mendadak, dan lompatan**. Sepatumu harus siap untuk semuanya.

Keliru: Bentuknya mirip, jadi fungsinya sama saja.
Benar: Bedanya di kestabilan dan cengkeraman sol.',
   'Victor Indonesia', 'https://id.victorsport.com/blog/article/why-are-badminton-shoes-a-must',
   null, null,
   'Bedanya di mana?', '[
    {"name": "Sepatu lari", "description": "- Tumit lebih tinggi; - Bantalan empuk; - Banyak bagian jaring", "image_url": "gambar:lari"},
    {"name": "Sepatu badminton", "description": "+ Stabil ke samping; + Sol karet antiselip; + Tahan aus", "image_url": "gambar:badminton"}
  ]',
   '2026-11-27 09:00:00+07')
),
-- Sidik tulisan bawaan versi sebelumnya, untuk mengenali artikel yang belum
-- pernah diubah. Di versi 1 gambar jenisnya masih gambar lama; mulai versi 2
-- gambar yang ada berarti pilihan admin.
lama (id, sidik, versi) as (values
  ('artikel-01', '82e15893f7b1364f6a3f301bf45a84ce', 1),
  ('artikel-01', '8b6ef46f1cf6852ad21c65bfc126f1c9', 2),
  ('artikel-02', 'ea1845ea5cb63f4e67789fe50af7e2d5', 1),
  ('artikel-02', '0a72dd610a357d6ad2cf6889200bece9', 2),
  ('artikel-03', 'f0c36efba45504b88b7b88d553552a72', 1),
  ('artikel-03', 'f39e3358a4b92f56d1e608612dbe92e8', 2),
  ('artikel-04', '9d88ce9e7d78107b74321e4024e91875', 1),
  ('artikel-04', '5d3caebf181f2fcb3e623ee3f1b48315', 2),
  ('artikel-05', '1cafc68e5ca95da3f46bded8a35598de', 1),
  ('artikel-05', 'b0e8ad5aabc7443e5b9fe261e79b87b1', 2),
  ('artikel-06', '72018743406e30e37240b23609cbc71a', 1),
  ('artikel-06', 'f488efbf79849da6e5a806ed90efc36b', 1),
  ('artikel-06', '2b9d412733dc3482a5b84c1090b8b5e6', 2),
  ('artikel-07', '9edc1c2c5945ee20a6b7377a90ea643c', 1),
  ('artikel-07', 'a38788d79b5a639f7cdd25cad5f653fb', 2),
  ('artikel-08', '08d1d7c84d39ccdf714b8bf8a1a354b3', 1),
  ('artikel-08', '08e4bb1feca258ee4f3a033e558762a8', 1),
  ('artikel-08', '15e97bc473debf6c1fbec871e1d862aa', 1),
  ('artikel-08', '2d92d1ebfa93eb4565b03be4df136242', 2),
  ('artikel-08', 'ba79c008924a85b62c8a09d810d00295', 2),
  ('artikel-09', '55cca20cd8196fa0a0aeb37f323e645c', 1),
  ('artikel-09', '0895c903d41d999ed1dbc8ccabdb1fef', 1),
  ('artikel-09', 'd8a0f561049cb85fa9c1df62eb22a5a7', 2),
  ('artikel-09', 'bbf6a3fd4b698db0f76a3dfbb3d86512', 2),
  ('artikel-10', '14aaf8e104bda179a81f81e09d0b90b3', 1),
  ('artikel-10', '1e5c37ede335ac06c14517c9634c0290', 1),
  ('artikel-10', '20d5a8e551ca8db700ab2a456acd8fe8', 1),
  ('artikel-10', 'c015698027a531fdc034dbc01f8a30ca', 1),
  ('artikel-10', 'd45646f1d64c6cbef959572954478f6b', 1),
  ('artikel-10', 'e96ed5c5d4b93a09729f95b8464ac68e', 2),
  ('artikel-10', 'f4b2609fa76d43e7c7735092d7320d2b', 2),
  ('artikel-11', 'ee079261b2d8bbb78d6b061a4d74f00b', 1),
  ('artikel-11', '269c93e9e1ad271a87bb66aaec01d777', 1),
  ('artikel-11', '8b7dc8d38988c8cd7da849a64a401640', 2),
  ('artikel-11', '4647891f45ba9fe42516090aaf7b0af7', 2),
  ('artikel-12', '4e5a8ca0384f32da617405314d30f74f', 1),
  ('artikel-12', 'b5d9a8b64279da51d9535f69eb8de723', 1),
  ('artikel-12', 'fffa12f23ab752110552aa2bd85dfd4d', 1),
  ('artikel-12', '02c16e52e881a8943f0824f255d42c2e', 1),
  ('artikel-12', '38ae94f64238f4f6eccbf17275de2ee3', 2),
  ('artikel-12', '34129f00b973f7fe1acb51966ad836e4', 2),
  ('artikel-13', '8024ca2cbfea6a5aefa8a2c90f7f3bd9', 1),
  ('artikel-13', '9c4039efa2ed6b2cd867baeb441a0705', 1),
  ('artikel-13', 'f35b7b77a92030990abc72c231f74e3e', 1),
  ('artikel-13', '468861e9144888b74ca9ebd6779bd692', 1),
  ('artikel-13', '3dcfebef2182a946a15f402d1b72b84e', 2),
  ('artikel-13', 'fe77af296732ff42b75ae1ef9b17c828', 2),
  ('artikel-14', '6feecdfe9c8ec328a86ae3dcef6213de', 1),
  ('artikel-14', '75c0a7da944c0edf3e297a8e68ef38bb', 1),
  ('artikel-14', '9a956b7e019e0fb47ac22cf66af9d176', 1),
  ('artikel-14', 'eadcbebe6c48a0db701a89c98a56d2ef', 1),
  ('artikel-14', '6e2e9e52d24de17aa6a7c95dcd20534f', 2),
  ('artikel-14', 'c7e5716dab6269266aea70ef1e09f6fa', 2),
  ('artikel-15', '00494da983341dbad69bea26f4c07758', 1),
  ('artikel-15', 'fa4741160d54f9cb37a2d9d4f098b78b', 1),
  ('artikel-15', '4345d407f3906f6691c6a13d05729b16', 1),
  ('artikel-15', '582f193f57c457063dd6eea69fafce4c', 2),
  ('artikel-15', '16398831a4f56830649b90a8a32f412b', 2)
),
-- Nama dan keterangan semua poin atau jenis, tanpa gambarnya.
poin as (
  select x.asal, x.id, md5(string_agg(
    concat_ws('|', y.j ->> 'name', nullif(y.j ->> 'description', '')),
    '|' order by y.n
  )) as sidik
  from (
    select 'server' as asal, id, items from public.articles
    union all
    select 'baru', id, items::jsonb from baru
  ) as x, jsonb_array_elements(x.items) with ordinality as y (j, n)
  group by x.asal, x.id
),
sekarang as (
  select a.id, a.title, a.summary, a.body, a.items, l.versi, p.sidik as poin,
    l.versi is not null and case
      when p.sidik is null then l.versi = 1 or a.kind = 'tips'
      else exists (
        select from lama j where j.id = a.id and j.sidik = p.sidik
      )
    end as bawaan
  from public.articles a
  left join poin p on p.asal = 'server' and p.id = a.id
  left join lama l on l.id = a.id and l.sidik = md5(regexp_replace(
    concat_ws('|', a.title, a.summary, a.body), '\s+', ' ', 'g'
  ))
),
siap as (
  select b.*, (
    select jsonb_agg(x.j || coalesce((
      select jsonb_build_object('image_url', y.j ->> 'image_url')
      from jsonb_array_elements(s.items) as y (j)
      where y.j ->> 'name' = x.j ->> 'name'
        and case s.versi
          when 2 then y.j ->> 'image_url' is not null
          else b.id in ('artikel-12', 'artikel-15')
            and y.j ->> 'image_url' like 'https://%'
        end
      limit 1
    ), '{}'::jsonb) order by x.n)
    from jsonb_array_elements(b.items::jsonb) with ordinality as x (j, n)
  ) as isi_poin
  from baru b left join sekarang s on s.id = b.id
),
hasil as (
  insert into public.articles as a
    (id, kind, topic, title, summary, body, source_name, source_url,
     person_name, person_role, items_title, items, published_at)
  select id, kind, topic, title, summary, body, source_name, source_url,
    person_name, person_role, items_title, isi_poin, published_at::timestamptz
  from siap
  on conflict (id) do update set
    title = excluded.title, summary = excluded.summary, body = excluded.body,
    source_name = excluded.source_name, source_url = excluded.source_url,
    person_name = coalesce(a.person_name, excluded.person_name),
    person_role = coalesce(a.person_role, excluded.person_role),
    items_title = excluded.items_title, items = excluded.items
  where a.id in (select s.id from sekarang s where s.bawaan)
    and (a.title, a.summary, a.body, jsonb_strip_nulls(a.items))
      is distinct from (
        excluded.title, excluded.summary, excluded.body, excluded.items
      )
  returning a.id
)
select b.id as artikel, b.title as judul,
  case
    when h.id is not null and s.id is null then 'ditambahkan'
    when h.id is not null then 'diperbarui'
    when s.title = b.title and s.summary = b.summary and s.body = b.body
      and s.poin = p.sidik then 'sudah terbaru'
    else 'dilewati, tulisannya pernah diubah lewat halaman admin'
  end as hasil
from baru b
join poin p on p.asal = 'baru' and p.id = b.id
left join hasil h on h.id = b.id
left join sekarang s on s.id = b.id
order by b.id;
