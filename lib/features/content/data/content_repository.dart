import '../../../core/data/local_store.dart';
import 'content_models.dart';

/// Sumber Tips dan Edukasi. Mode lokal menyimpan di perangkat; dengan
/// Supabase memakai tabel `articles`.
abstract interface class ContentRepository {
  /// Semua artikel, termasuk yang diturunkan (layar pemain menyaringnya).
  Future<List<Article>> fetchAll();

  /// Menyimpan artikel baru (id kosong) atau perubahan. Mengembalikan
  /// artikel dengan id dari penyimpanan.
  Future<Article> save(Article article);

  Future<void> remove(String id);
}

/// Mode lokal: isi contoh di awal, lalu perubahan admin disimpan di
/// [LocalStore].
class LocalContentRepository implements ContentRepository {
  LocalContentRepository(this.store);

  final LocalStore store;

  List<Article> _read() => readCached<List<Article>>(
    store,
    CacheKeys.articles,
    (json) => [for (final a in json! as List) articleFromJson(a)],
    seedArticles,
  );

  void _write(List<Article> list) => writeCached(store, CacheKeys.articles, [
    for (final a in list) articleToJson(a),
  ]);

  @override
  Future<List<Article>> fetchAll() async => _read();

  @override
  Future<Article> save(Article article) async {
    final list = _read();
    final saved = article.id.isEmpty
        ? Article(
            id: 'a-${maxIdSeq(list.map((a) => a.id)) + 1}',
            topic: article.topic,
            title: article.title,
            summary: article.summary,
            body: article.body,
            publishedAt: article.publishedAt,
            sourceName: article.sourceName,
            sourceUrl: article.sourceUrl,
            author: article.author,
            hidden: article.hidden,
            personName: article.personName,
            personRole: article.personRole,
            photoPath: article.photoPath,
            photoCredit: article.photoCredit,
            coverPath: article.coverPath,
            itemsTitle: article.itemsTitle,
            items: article.items,
          )
        : article;
    final exists = list.any((a) => a.id == saved.id);
    _write(
      exists
          ? [for (final a in list) a.id == saved.id ? saved : a]
          : [saved, ...list],
    );
    return saved;
  }

  @override
  Future<void> remove(String id) async =>
      _write(_read().where((a) => a.id != id).toList());
}

/// Isi awal Tips dan Edukasi, ditulis tim YukBadmin dengan kata sendiri.
/// Tips Legenda: pesan atlet, dengan nama dan prestasinya. Edukasi: fakta perlengkapan
/// dan permainan. Setiap sumber sudah dicek isinya (Desember 2026).
/// Isi yang sama dipasang ke server lewat supabase/isi_artikel.sql.
final seedArticles = <Article>[
  // ---------------------------------------------------------------- Tips
  Article(
    id: 'a-1',
    topic: ArticleTopic.strategi,
    title: 'Susy Susanti: belajar membaca lawan sendiri',
    summary: 'Legenda tunggal putri Indonesia mengingatkan: saat bertanding, pemain sendiri yang paling menentukan, bukan pelatih.',
    body:
        'Kepada CNN Indonesia (Januari 2026), Susy Susanti menasihati pemain muda agar tidak selalu bergantung pada pelatih. Menurutnya, saat pertandingan berjalan, peran pelatih hanya sekitar 20 sampai 30 persen. Sisanya ada di tangan pemain: membaca permainan lawan dan mengubah cara main sendiri.\n\n'
        'Cara melatihnya di PB:\n'
        '1. Di gim pertama, perhatikan satu hal saja dari lawan, misalnya sisi mana yang lebih lemah, forehand atau backhand.\n'
        '2. Saat jeda, tentukan rencanamu sendiri sebelum bertanya ke teman atau pelatih.\n'
        '3. Setelah main, catat satu hal yang berhasil dan satu yang belum.\n\n'
        'Pelatih tetap penting saat latihan. Tetapi di lapangan, kebiasaan berpikir sendiri inilah yang membuat permainanmu berkembang.',
    publishedAt: DateTime(2026, 12, 4),
    sourceName: 'CNN Indonesia',
    sourceUrl: 'https://www.cnnindonesia.com/olahraga/20260131120049-170-1323080/nasihat-susy-susanti-pemain-jangan-selalu-andalkan-pelatih',
    personName: 'Susy Susanti',
    personRole: 'Emas Olimpiade Barcelona 1992',
  ),
  Article(
    id: 'a-2',
    topic: ArticleTopic.strategi,
    title: 'Hendra Setiawan: di ganda, komunikasi nomor satu',
    summary: 'Ditanya soal kunci kekompakannya dengan Mohammad Ahsan, Hendra menjawab singkat: komunikasi.',
    body:
        'Saat ditanya kunci sukses berpasangan dengan Mohammad Ahsan, Hendra Setiawan menjawab kepada Antara (2019) bahwa di ganda, komunikasi adalah yang terpenting.\n\n'
        'Komunikasi tidak harus panjang. Untuk ganda di PB, sepakati tiga hal sebelum main:\n'
        '- Kata singkat untuk bola di tengah, misalnya "aku" atau "kamu", supaya tidak saling menunggu.\n'
        '- Siapa yang mengambil bola tanggung di depan net.\n'
        '- Satu kalimat penyemangat setelah kehilangan poin, bukan saling menyalahkan.\n\n'
        'Setelah gim, luangkan satu menit untuk membahas satu poin yang kacau. Pasangan yang terbiasa bicara makin jarang bertabrakan di lapangan.',
    publishedAt: DateTime(2026, 12, 3),
    sourceName: 'Antara Jogja',
    sourceUrl: 'https://jogja.antaranews.com/berita/390940/ini-kunci-sukses-ahsanhendra',
    personName: 'Hendra Setiawan',
    personRole: 'Emas Olimpiade Beijing 2008',
  ),
  Article(
    id: 'a-3',
    topic: ArticleTopic.mental,
    title: 'Greysia Polii: kalau mental siap, fisik akan mengikuti',
    summary: 'Juara Olimpiade Tokyo 2020 ini menempatkan kesiapan mental sebagai dasar sebelum fisik.',
    body:
        'Menjelang Olimpiade Paris 2024, Greysia Polii berbicara tentang Apriyani Rahayu dan Siti Fadia Silva Ramadhanti. Kepada Antara (Februari 2024) ia menyampaikan bahwa kalau mentalnya sudah siap, fisiknya akan mengikuti.\n\n'
        'Untuk pemain biasa, artinya: sebelum memaksa badan, siapkan kepala dulu.\n'
        '- Datang ke lapangan dengan satu tujuan kecil, misalnya servis pendek masuk 8 dari 10.\n'
        '- Saat lelah atau tertinggal, ingat tujuan itu, bukan skornya.\n'
        '- Tidur cukup sebelum hari main. Badan yang lelah membuat pikiran cepat menyerah.\n\n'
        'Mental yang siap bukan berarti tidak pernah gugup. Artinya kamu tetap tahu apa yang mau dilakukan walau sedang gugup.',
    publishedAt: DateTime(2026, 12, 2),
    sourceName: 'Antara Kalbar',
    sourceUrl: 'https://kalbar.antaranews.com/berita/568638/apri-fadia-berada-dalam-kondisi-mental-yang-siap-jelang-olimpiade-2024-paris',
    personName: 'Greysia Polii',
    personRole: 'Emas Olimpiade Tokyo 2020',
  ),
  Article(
    id: 'a-4',
    topic: ArticleTopic.mental,
    title: 'Viktor Axelsen: kerja keras, tapi tetap bersenang-senang',
    summary: 'Juara Olimpiade asal Denmark ini mengingatkan pemain muda bahwa menikmati permainan sama pentingnya dengan latihan keras.',
    body:
        'Dalam tips untuk pemain muda yang dimuat The Star (November 2024), Viktor Axelsen menekankan dua hal yang berjalan bersama: bekerja keras dan bersenang-senang.\n\n'
        'Banyak pemain berhenti main bukan karena kurang bakat, tetapi karena latihan terasa seperti beban. Beberapa cara menjaga rasa senang:\n'
        '- Selingi latihan drill dengan gim santai bersama teman.\n'
        '- Rayakan kemajuan kecil, misalnya rally pertama yang lebih dari 20 pukulan.\n'
        '- Main dengan lawan yang sedikit lebih kuat, bukan yang jauh lebih kuat, supaya tetap tertantang tanpa patah semangat.\n\n'
        'Kalau kamu menikmati prosesnya, kamu akan datang lagi minggu depan. Kebiasaan datang rutin itulah yang membuatmu naik level.',
    publishedAt: DateTime(2026, 12, 1),
    sourceName: 'The Star',
    sourceUrl: 'https://thestar.com.my/sport/badminton/2024/11/02/viktor-offers-tips-for-youngsters-to-achieve-smashing-success',
    personName: 'Viktor Axelsen',
    personRole: 'Emas Olimpiade Tokyo 2020 dan Paris 2024',
  ),
  Article(
    id: 'a-5',
    topic: ArticleTopic.mental,
    title: 'Hendra Setiawan: fokus, sabar, jangan buang poin sendiri',
    summary: 'Hendra meminta Leo/Bagas lebih fokus, dan mengakui ia dan Ahsan pernah kalah karena kurang sabar.',
    body:
        'Usai Olimpiade Paris 2024, Hendra Setiawan berpesan kepada ganda putra Leo Rolly Carnando/Bagas Maulana agar lebih fokus, menjaga keinginan untuk menang, serta tetap kompak dan saling bicara. Kepada iNews ia juga mengakui bahwa dalam pertandingannya bersama Ahsan, mereka kurang sabar dan terlalu banyak membuat kesalahan sendiri.\n\n'
        'Di level PB pun begitu: banyak poin hilang bukan karena pukulan lawan, tetapi karena pukulan sendiri yang keluar atau menyangkut di net.\n'
        '- Saat rally panjang, pilih pukulan aman ke tengah lapangan lawan daripada memaksa smash dari posisi sulit.\n'
        '- Hitung kesalahan sendiri dalam satu gim, lalu targetkan berkurang di gim berikutnya.\n'
        '- Tunggu bola yang benar-benar tanggung sebelum menyerang.',
    publishedAt: DateTime(2026, 11, 30),
    sourceName: 'iNews',
    sourceUrl: 'https://www.inews.id/sport/all-sport/hendra-setiawan-beri-wejangan-ke-leobagas-harus-lebih-fokus-lagi/all',
    personName: 'Hendra Setiawan',
    personRole: 'Emas Olimpiade Beijing 2008',
  ),
  Article(
    id: 'a-6',
    topic: ArticleTopic.teknik,
    title: 'Viktor Axelsen: kuasai dasar-dasarnya dulu',
    summary: 'Menurut Axelsen, pemain muda perlu menguasai pukulan serang dasar, bertahan, kuda-kuda, dan langkah kaki.',
    body:
        'Dalam tipsnya di The Star, Viktor Axelsen menyebut fondasi yang perlu dikuasai pemain muda: pukulan serang dasar, bertahan, kuda-kuda, dan langkah kaki. Ia juga menekankan pentingnya mengikuti arahan pelatih.\n\n'
        'Untuk pemula di PB, urutan latihannya bisa seperti ini:\n'
        '1. Kuda-kuda: lutut sedikit ditekuk, berat badan di ujung kaki, raket di depan dada.\n'
        '2. Langkah kaki: latihan bayangan ke enam sudut lapangan tanpa shuttlecock.\n'
        '3. Bertahan: minta teman melakukan smash pelan, kembalikan ke belakang lapangan.\n'
        '4. Serangan dasar: clear, drop, dan smash dari posisi yang sudah siap.\n\n'
        'Pukulan tipuan bisa menunggu. Dasar yang kuat membuat pukulan lain lebih mudah dipelajari.',
    publishedAt: DateTime(2026, 11, 29),
    sourceName: 'The Star',
    sourceUrl: 'https://thestar.com.my/sport/badminton/2024/11/02/viktor-offers-tips-for-youngsters-to-achieve-smashing-success',
    personName: 'Viktor Axelsen',
    personRole: 'Emas Olimpiade Tokyo 2020 dan Paris 2024',
  ),
  Article(
    id: 'a-7',
    topic: ArticleTopic.fisik,
    title: 'Viktor Axelsen: pemulihan jangan dibuat rumit dulu',
    summary: 'Axelsen menyarankan pemain muda tidak terburu-buru memakai cara pemulihan yang rumit. Jaga dulu kebiasaan dasarnya.',
    body:
        'Axelsen juga berpesan soal pemulihan. Kepada The Star, ia menyarankan pemain muda tidak membuat pemulihan terlalu rumit terlalu dini.\n\n'
        'Pemulihan dasar untuk pemain PB:\n'
        '- Tidur cukup, terutama malam sebelum dan sesudah main.\n'
        '- Minum air sebelum, selama, dan sesudah main.\n'
        '- Pendinginan ringan lima menit setelah main: jalan santai, lalu peregangan.\n'
        '- Beri jeda satu hari kalau badan masih sangat pegal.\n\n'
        'Kebiasaan sederhana yang dilakukan rutin lebih berguna daripada cara rumit yang hanya dicoba sekali.',
    publishedAt: DateTime(2026, 11, 28),
    sourceName: 'The Star',
    sourceUrl: 'https://thestar.com.my/sport/badminton/2024/11/02/viktor-offers-tips-for-youngsters-to-achieve-smashing-success',
    personName: 'Viktor Axelsen',
    personRole: 'Emas Olimpiade Tokyo 2020 dan Paris 2024',
  ),
  // ------------------------------------------------------------- Edukasi
  Article(
    id: 'a-8',
    topic: ArticleTopic.raket,
    title: 'Apa arti kode 3U, 4U, dan 5U di raket?',
    summary: 'Kode U menunjukkan kelas berat raket. Makin besar angkanya, justru makin ringan raketnya.',
    body:
        'Di raket sering tertulis kode seperti 3U, 4U, atau 5U. Kode ini menunjukkan kelas berat raket tanpa senar. Menurut panduan Central Sports:\n'
        '- 3U: sekitar 85–89 gram\n'
        '- 4U: sekitar 80–84 gram\n'
        '- 5U: sekitar 75–79 gram\n\n'
        'Selisihnya hanya beberapa gram, tetapi terasa saat mengayun ratusan kali dalam satu sesi. Raket yang lebih ringan lebih mudah digerakkan cepat.\n\n'
        'Fakta kecil: angka U yang makin besar berarti raket makin ringan, kebalikan dari yang sering dikira orang.',
    publishedAt: DateTime(2026, 12, 4),
    sourceName: 'Central Sports',
    sourceUrl: 'https://centralsports.co.uk/blogs/badminton-blog/badminton-racket-weight-guide-uk-3u-vs-4u-vs-5u',
    itemsTitle: 'Kelas berat raket',
    items: [
      ArticleItem(
        name: '3U',
        description: '85–89 gram. Paling berat di antara ketiganya.',
      ),
      ArticleItem(name: '4U', description: '80–84 gram.'),
      ArticleItem(
        name: '5U',
        description: '75–79 gram. Paling ringan, paling mudah diayun cepat.',
      ),
    ],
  ),
  Article(
    id: 'a-9',
    topic: ArticleTopic.raket,
    title: 'Head heavy, even, atau head light, apa bedanya?',
    summary: 'Titik keseimbangan mengubah rasa raket saat diayun, tetapi tidak menjamin pukulan jadi lebih kuat.',
    body:
        'Titik keseimbangan (balance point) menunjukkan di mana berat raket terkumpul.\n\n'
        '- Head heavy (kepala berat): berat lebih banyak di kepala raket. Menurut Badminton Warehouse, raket ini bisa butuh usaha lebih untuk dipercepat dan disiapkan lagi saat adu pukulan cepat.\n'
        '- Head light (kepala ringan): berat lebih dekat ke gagang, sehingga ganti arah terasa lebih mudah.\n'
        '- Even balance (seimbang): jalan tengah di antara keduanya.\n\n'
        'Fakta yang sering keliru: titik keseimbangan bukan janji tenaga lebih besar. Rasa raket berubah, tetapi kuatnya pukulan tetap ditentukan teknik dan cara mengayun.',
    publishedAt: DateTime(2026, 12, 3),
    sourceName: 'Badminton Warehouse',
    sourceUrl: 'https://www.badmintonwarehouse.com/blogs/news/badminton-racket-balance-point-explained',
    itemsTitle: 'Titik keseimbangan',
    items: [
      ArticleItem(
        name: 'Head heavy',
        description: 'Berat lebih banyak di kepala raket.',
      ),
      ArticleItem(
        name: 'Even balance',
        description: 'Seimbang, jalan tengah di antara keduanya.',
      ),
      ArticleItem(
        name: 'Head light',
        description:
            'Berat lebih dekat ke gagang, ganti arah terasa lebih mudah.',
      ),
    ],
  ),
  Article(
    id: 'a-10',
    topic: ArticleTopic.senar,
    title: 'Senar kencang, apa pasti lebih baik?',
    summary: 'Pemain baru disarankan memakai tegangan sekitar 22–24 lbs. Senar yang lebih kendur lebih memaafkan dan ramah untuk lengan.',
    body:
        'Tegangan senar diukur dalam pon (lbs). Panduan Central Sports menyarankan sekitar 22–24 lbs untuk pemain di 12 bulan pertamanya, dan 20–22 lbs untuk anak-anak atau pemain yang sangat baru.\n\n'
        'Tegangan yang lebih rendah:\n'
        '- lebih memaafkan saat shuttlecock tidak kena tengah senar;\n'
        '- membuat tenaga lebih mudah keluar;\n'
        '- lebih ramah untuk lengan dan bahu.\n\n'
        'Tegangan yang lebih tinggi memberi kontrol lebih tajam, tetapi butuh ayunan yang sudah terlatih. Jadi senar sekencang milik pemain profesional belum tentu cocok untuk pemula.',
    publishedAt: DateTime(2026, 12, 2),
    sourceName: 'Central Sports',
    sourceUrl:
        'https://centralsports.co.uk/pages/badminton-string-tension-guide',
    itemsTitle: 'Tegangan senar',
    items: [
      ArticleItem(
        name: 'Lebih kendur',
        description: 'Sekitar 20–24 lbs. Lebih memaafkan dan ramah untuk lengan, disarankan untuk pemain baru.',
      ),
      ArticleItem(
        name: 'Lebih kencang',
        description:
            'Kontrol lebih tajam, tetapi butuh ayunan yang sudah terlatih.',
      ),
    ],
  ),
  Article(
    id: 'a-11',
    topic: ArticleTopic.grip,
    title: 'Grip handuk dan overgrip, bedanya apa?',
    summary: 'Grip handuk terbuat dari katun dan unggul menyerap keringat. Overgrip menambah tebal gagang raket.',
    body:
        'Grip adalah lapisan pembungkus gagang raket. Dua jenis yang sering ditemui:\n\n'
        '- Grip handuk (towel grip): terbuat dari katun, dan keunggulan utamanya menyerap keringat. Cocok untuk tangan yang mudah berkeringat.\n'
        '- Overgrip: lapisan tipis yang dipasang di atas grip bawaan, dan menambah ukuran gagang.\n\n'
        'Karena overgrip menambah tebal gagang, satu lapis tambahan bisa membantu kalau gagang terasa terlalu kecil di tangan.',
    publishedAt: DateTime(2026, 12, 1),
    sourceName: 'Decathlon',
    sourceUrl: 'https://decathlon.com/blogs/sports-advice/how-to-choose-your-badminton-grip-or-overgrip',
    itemsTitle: 'Jenis grip',
    items: [
      ArticleItem(
        name: 'Grip handuk',
        description: 'Bahan katun, unggul menyerap keringat.',
      ),
      ArticleItem(
        name: 'Overgrip',
        description:
            'Lapisan tipis di atas grip bawaan yang menambah tebal gagang.',
      ),
    ],
  ),
  Article(
    id: 'a-12',
    topic: ArticleTopic.kok,
    title: 'Ada berapa helai bulu di satu shuttlecock?',
    summary: 'Shuttlecock bulu dibuat dari sekitar 16 helai bulu angsa atau bebek yang ditancapkan pada dasar gabus.',
    body:
        'Shuttlecock bulu terdiri dari sekitar 16 helai bulu angsa atau bebek yang saling menumpuk dan ditancapkan pada dasar gabus berbentuk setengah bola. Beratnya hanya sekitar 4,75–5,50 gram.\n\n'
        'Bulu ini rapuh, sehingga shuttlecock bulu cepat rusak kalau sering dipakai. Karena itulah shuttlecock sintetis dikembangkan sebagai pilihan yang lebih awet.\n\n'
        'Fakta kecil: lain kali kamu membuka tabung shuttlecock baru, coba hitung bulunya.',
    publishedAt: DateTime(2026, 11, 30),
    sourceName: 'Wikipedia',
    sourceUrl: 'https://en.wikipedia.org/wiki/Shuttlecock',
    itemsTitle: 'Jenis shuttlecock',
    items: [
      ArticleItem(
        name: 'Shuttlecock bulu',
        description:
            'Sekitar 16 helai bulu angsa atau bebek. Rapuh, jadi cepat rusak.',
      ),
      ArticleItem(
        name: 'Shuttlecock sintetis',
        description: 'Dikembangkan sebagai pilihan yang lebih awet.',
      ),
    ],
  ),
  Article(
    id: 'a-13',
    topic: ArticleTopic.kok,
    title: 'Apa arti angka 76–79 di tabung shuttlecock?',
    summary: 'Angka di tabung shuttlecock menunjukkan kecepatannya. Makin kecil angkanya, makin lambat shuttlecock-nya.',
    body:
        'Di tabung shuttlecock sering tertulis angka seperti 76, 77, 78, atau 79, kadang juga 1 sampai 4. Angka ini menunjukkan kecepatan shuttlecock. Menurut panduan Decathlon, makin kecil angkanya, makin lambat shuttlecock tersebut.\n\n'
        'Kenapa ada beberapa kecepatan? Udara memengaruhi laju shuttlecock. Untuk tempat yang panas, lembap, atau tinggi di atas permukaan laut, disarankan shuttlecock dengan angka lebih kecil.\n\n'
        'Jadi kalau shuttlecock di GOR-mu terasa terlalu cepat atau terlalu lambat, cek angka di tabungnya.',
    publishedAt: DateTime(2026, 11, 29),
    sourceName: 'Decathlon',
    sourceUrl: 'https://www.decathlon.com/blogs/sports-advice/how-to-choose-the-right-shuttlecock',
    itemsTitle: 'Angka kecepatan',
    items: [
      ArticleItem(
        name: '76',
        description:
            'Paling lambat. Cocok untuk tempat panas, lembap, atau tinggi.',
      ),
      ArticleItem(name: '77', description: 'Sedikit lebih cepat dari 76.'),
      ArticleItem(name: '78', description: 'Lebih cepat lagi.'),
      ArticleItem(
        name: '79',
        description: 'Paling cepat di antara keempatnya.',
      ),
    ],
  ),
  Article(
    id: 'a-14',
    topic: ArticleTopic.kok,
    title: 'Seberapa cepat smash tercepat di dunia?',
    summary: 'Rekor Guinness pukulan badminton tercepat dipegang Satwiksairaj Rankireddy dari India, tercatat pada 2023.',
    body:
        'Pada 14 April 2023, pemain ganda India Satwiksairaj Rankireddy mencatat pukulan badminton tercepat versi Guinness World Records: 565 km/jam. Pengukurannya dilakukan di pabrik Yonex di Soka, Saitama, Jepang.\n\n'
        'Kecepatan itu jauh melampaui kecepatan puncak mobil balap Formula 1.\n\n'
        'Fakta kecil: shuttlecock bisa melesat secepat itu karena sangat ringan, tetapi bulunya juga membuatnya cepat melambat. Itu sebabnya smash sekeras apa pun tetap bisa jatuh di dalam lapangan.',
    publishedAt: DateTime(2026, 11, 28),
    sourceName: 'Guinness World Records',
    sourceUrl: 'https://www.guinnessworldrecords.com/world-records/92507-fastest-badminton-hit-male',
  ),
  Article(
    id: 'a-15',
    topic: ArticleTopic.sepatu,
    title: 'Kenapa sepatu lari tidak cocok untuk badminton?',
    summary: 'Sepatu lari kurang stabil untuk gerak ke samping. Sepatu badminton memakai sol karet yang anti-selip.',
    body:
        'Badminton penuh gerak ke samping, berhenti mendadak, dan lompatan. Menurut Victor, sepatu lari kurang punya kestabilan ke samping yang dibutuhkan badminton karena banyak bagian jaring (mesh), tumit lebih tinggi, dan bantalan tengah yang lebih empuk. Victor juga menyebut sepatu lari bisa menambah risiko pergelangan kaki terkilir.\n\n'
        'Sepatu badminton memakai sol karet yang anti-selip dan tahan aus, supaya kaki tetap mencengkeram saat bergerak cepat.\n\n'
        'Fakta kecil: sepatu yang terlihat mirip belum tentu sama fungsinya. Pembedanya ada di kestabilan ke samping dan cengkeraman sol.',
    publishedAt: DateTime(2026, 11, 27),
    sourceName: 'Victor Indonesia',
    sourceUrl: 'https://id.victorsport.com/blog/article/why-are-badminton-shoes-a-must',
    photoCredit:
        'Foto: E. Setyawardani, P. Milošević, G. Capron (CC BY-SA), Wikimedia',
    itemsTitle: 'Bedanya',
    items: [
      ArticleItem(
        name: 'Sepatu lari',
        description: 'Banyak jaring, tumit lebih tinggi, dan bantalan empuk. Kurang stabil untuk gerak ke samping.',
      ),
      ArticleItem(
        name: 'Sepatu badminton',
        description:
            'Sol karet anti-selip yang tetap mencengkeram saat bergerak cepat.',
      ),
    ],
  ),
];
