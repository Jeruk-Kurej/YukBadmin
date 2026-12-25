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

/// Isi awal Tips Legenda dan Tahukah Kamu?, ditulis tim YukBadmin dengan kata
/// sendiri. Cara menulisnya dijelaskan di article_text.dart.
///
/// Poin Tips Legenda diringkas dari yang benar-benar dikatakan atletnya, dan
/// kalimat di antara tanda kutip adalah ucapan aslinya. Setiap sumber sudah
/// dicek isinya (Desember 2026). Isi yang sama dipasang ke server lewat
/// supabase/isi_artikel.sql.
final seedArticles = <Article>[
  // -------------------------------------------------------- Tips Legenda
  Article(
    id: 'a-1',
    topic: ArticleTopic.strategi,
    title: 'Susy Susanti: baca lawanmu, jangan tunggu pelatih',
    summary: 'Pelatih bisa membantu, tapi di lapangan kamu sendiri yang menentukan. Ini cara Susy Susanti membaca lawan.',
    body:
        'Susy minta pemain **tidak bergantung pada pelatih**. Begitu gim dimulai, kamu sendiri yang harus memutuskan.\n\n'
        '“Pelatih itu hanya 20-30 persen saat pertandingan. Untuk mengingatkan, tidak untuk diandalkan.”\n'
        'CNN Indonesia, 31 Januari 2026',
    publishedAt: DateTime(2026, 12, 4),
    sourceName: 'CNN Indonesia',
    sourceUrl: 'https://www.cnnindonesia.com/olahraga/20260131120049-170-1323080/nasihat-susy-susanti-pemain-jangan-selalu-andalkan-pelatih',
    personName: 'Susy Susanti',
    personRole: 'Emas Olimpiade Barcelona 1992',
    itemsTitle: '3 pesan Susy buat kamu',
    items: [
      ArticleItem(
        name: 'Amati lawanmu',
        description: 'Cari kelebihan dan kelemahannya, sampai kamu hafal ke mana bolanya biasa diarahkan.',
      ),
      ArticleItem(
        name: 'Cari tahu kenapa kalah',
        description: 'Jangan cuma mendengar kata pelatih. Coba telusuri sendiri sebabnya.',
      ),
      ArticleItem(
        name: 'Siapkan strategi',
        description:
            'Masuk lapangan dengan rencana, bukan menunggu diberi tahu.',
      ),
    ],
  ),
  Article(
    id: 'a-2',
    topic: ArticleTopic.strategi,
    title: 'Hendra Setiawan: di ganda, komunikasi nomor satu',
    summary: 'Tidak ada latihan rahasia. Hendra dan Ahsan jadi juara dunia karena kompak dan terus saling bicara.',
    body:
        'Apa rahasia Hendra dan Ahsan jadi juara dunia 2019? Bukan latihan khusus, tapi **terus saling bicara**.\n\n'
        '“Menjaga kekompakan itu dari segi komunikasi. Di ganda itu komunikasi yang terpenting.”\n'
        'Antara, 28 Agustus 2019',
    publishedAt: DateTime(2026, 12, 3),
    sourceName: 'Antara Jogja',
    sourceUrl: 'https://jogja.antaranews.com/berita/390940/ini-kunci-sukses-ahsanhendra',
    personName: 'Hendra Setiawan',
    personRole: 'Emas Olimpiade Beijing 2008',
    itemsTitle: 'Coba sepakati ini sebelum main ganda',
    items: [
      ArticleItem(
        name: 'Teriak “aku” atau “kamu”',
        description: 'Buat bola di tengah, biar tidak saling menunggu.',
      ),
      ArticleItem(
        name: 'Bagi tugas di depan net',
        description: 'Tentukan siapa yang mengambil bola tanggung.',
      ),
      ArticleItem(
        name: 'Saling menyemangati',
        description:
            'Habis kehilangan poin, beri semangat. Jangan saling menyalahkan.',
      ),
    ],
  ),
  Article(
    id: 'a-3',
    topic: ArticleTopic.mental,
    title: 'Greysia Polii: capek itu wajar, siapkan mentalnya',
    summary: 'Kata Greysia, tidak ada atlet yang 100 persen fit. Yang perlu disiapkan lebih dulu adalah mentalnya.',
    body:
        'Kata Greysia, **tidak ada atlet yang 100 persen fit**. Latihan terus pasti capek, jadi mentalnya yang perlu disiapkan.\n\n'
        '“Kalau mentalnya siap, otomatis fisiknya juga akan mengikuti.”\n'
        'Antara, 27 Februari 2024',
    publishedAt: DateTime(2026, 12, 2),
    sourceName: 'Antara Kalbar',
    sourceUrl: 'https://kalbar.antaranews.com/berita/568638/apri-fadia-berada-dalam-kondisi-mental-yang-siap-jelang-olimpiade-2024-paris',
    personName: 'Greysia Polii',
    personRole: 'Emas Olimpiade Tokyo 2020',
    itemsTitle: 'Mental juara menurut Greysia',
    items: [
      ArticleItem(
        name: 'Kalahkan dirimu sendiri',
        description:
            'Harapan orang lain jangan jadi beban. Jadikan pemicu semangat.',
      ),
      ArticleItem(
        name: 'Tetap konsisten',
        description: 'Berprestasi terus memang tidak gampang. Jaga latihanmu tetap rutin.',
      ),
      ArticleItem(
        name: 'Keluarkan yang terbaik',
        description: 'Apa pun hasilnya nanti, yang penting semua kemampuanmu sudah keluar.',
      ),
    ],
  ),
  Article(
    id: 'a-4',
    topic: ArticleTopic.mental,
    title: 'Viktor Axelsen: latihan keras, tapi tetap seru',
    summary: 'Sampai umur 15, Axelsen lebih sering main bareng teman daripada latihan privat. Rasa senang itu ia jaga sampai sekarang.',
    body:
        'Sampai umur 15, Axelsen **jarang sekali latihan privat**. Ia lebih sering main bareng teman-temannya.\n\n'
        '“Aku masih anak kecil yang mulai main karena suka badminton.”\n'
        'Video YouTube, 29 Oktober 2024. Diterjemahkan dari bahasa Inggris.',
    publishedAt: DateTime(2026, 12, 1),
    sourceName: 'YouTube Viktor Axelsen',
    sourceUrl: 'https://www.youtube.com/watch?v=iUjLTT2RYFU',
    personName: 'Viktor Axelsen',
    personRole: 'Emas Olimpiade Tokyo 2020 dan Paris 2024',
    itemsTitle: 'Cara Axelsen menjaga rasa senang',
    items: [
      ArticleItem(
        name: 'Serius saat latihan',
        description:
            'Dengarkan pelatih, lalu kerjakan porsi latihanmu sampai tuntas.',
      ),
      ArticleItem(
        name: 'Sisihkan waktu main-main',
        description: 'Coba trick shot atau gim lucu bareng teman dan keluarga.',
      ),
      ArticleItem(
        name: 'Jangan terlalu cepat serius',
        description:
            'Kalau semuanya terasa berat sejak awal, orang mudah berhenti.',
      ),
    ],
  ),
  Article(
    id: 'a-5',
    topic: ArticleTopic.mental,
    title: 'Hendra Setiawan: sudah unggul pun tetap harus sabar',
    summary: 'Hendra dan Ahsan pernah unggul 11-4, lalu kalah 17-21. Ini pelajaran yang Hendra ambil dari gim itu.',
    body:
        'Di gim pertama Japan Open 2024, Hendra dan Ahsan **unggul 11-4, tapi akhirnya kalah 17-21**.\n\n'
        '“Lawan bermain bertahan dulu. Sementara kami jadi kurang sabar.”\n'
        'iNews, 20 Agustus 2024, setelah melawan Leo/Bagas',
    publishedAt: DateTime(2026, 11, 30),
    sourceName: 'iNews',
    sourceUrl: 'https://www.inews.id/sport/all-sport/hendra-setiawan-beri-wejangan-ke-leobagas-harus-lebih-fokus-lagi/all',
    personName: 'Hendra Setiawan',
    personRole: 'Emas Olimpiade Beijing 2008',
    itemsTitle: '3 pelajaran dari Hendra',
    items: [
      ArticleItem(
        name: 'Jangan lengah saat unggul',
        description:
            'Lawan yang tertinggal bisa langsung mengubah cara mainnya.',
      ),
      ArticleItem(
        name: 'Sabar saat lawan bertahan',
        description:
            'Kalau buru-buru ingin mematikan bola, kamu malah salah sendiri.',
      ),
      ArticleItem(
        name: 'Jaga fokus sampai akhir',
        description:
            'Tetap kompak, terus bicara, dan jaga keinginan untuk menang.',
      ),
    ],
  ),
  Article(
    id: 'a-6',
    topic: ArticleTopic.teknik,
    title: 'Viktor Axelsen: kuasai yang sederhana dulu',
    summary: 'Banyak pemain ingin cepat belajar yang sulit. Axelsen menyarankan mulai dari empat dasar ini.',
    body:
        'Kata Axelsen, banyak pemain **mau belajar terlalu banyak, terlalu cepat**. Padahal yang dibutuhkan dasar yang kuat.\n\n'
        '“Jadilah jago banget di semua hal sederhana yang kadang membosankan.”\n'
        'Video YouTube, 29 Oktober 2024. Diterjemahkan dari bahasa Inggris.',
    publishedAt: DateTime(2026, 11, 29),
    sourceName: 'YouTube Viktor Axelsen',
    sourceUrl: 'https://www.youtube.com/watch?v=iUjLTT2RYFU',
    personName: 'Viktor Axelsen',
    personRole: 'Emas Olimpiade Tokyo 2020 dan Paris 2024',
    itemsTitle: '4 dasar yang harus kuat dulu',
    items: [
      ArticleItem(
        name: 'Pukulan serang',
        description: 'Latih clear, drop, dan smash yang sederhana sampai rapi.',
      ),
      ArticleItem(
        name: 'Bertahan',
        description: 'Kembalikan smash lawan dengan tenang, tidak perlu gaya.',
      ),
      ArticleItem(
        name: 'Kuda-kuda',
        description: 'Tekuk lutut sedikit, siap bergerak ke mana saja.',
      ),
      ArticleItem(
        name: 'Langkah kaki',
        description: 'Bergeraklah luwes dan mengalir ke semua sudut lapangan.',
      ),
    ],
  ),
  Article(
    id: 'a-7',
    topic: ArticleTopic.fisik,
    title: 'Viktor Axelsen: mandi es bisa nanti, dasarnya dulu',
    summary: 'Axelsen sering ditanya soal mandi es, meditasi, dan menu makan. Jawabannya selalu sama: jangan buru-buru.',
    body:
        'Axelsen sering ditanya soal mandi es, meditasi, sampai menu makan. Jawabannya: **kuatkan dasarnya dulu**.\n\n'
        '“Jangan bikin semuanya rumit terlalu cepat.”\n'
        'Video YouTube, 29 Oktober 2024. Diterjemahkan dari bahasa Inggris.',
    publishedAt: DateTime(2026, 11, 28),
    sourceName: 'YouTube Viktor Axelsen',
    sourceUrl: 'https://www.youtube.com/watch?v=iUjLTT2RYFU',
    personName: 'Viktor Axelsen',
    personRole: 'Emas Olimpiade Tokyo 2020 dan Paris 2024',
    itemsTitle: 'Urutannya menurut Axelsen',
    items: [
      ArticleItem(
        name: 'Pilih latihan utama',
        description: 'Jangan mencoba semua cara yang kamu lihat di internet.',
      ),
      ArticleItem(
        name: 'Tambah pelan-pelan',
        description: 'Perkuat keseimbangan tubuh, lalu naikkan bebannya sedikit demi sedikit.',
      ),
      ArticleItem(
        name: 'Yang rumit belakangan',
        description: 'Mandi es dan cara pemulihan khusus bisa menunggu sampai levelmu tinggi.',
      ),
    ],
  ),
  // ------------------------------------------------------- Tahukah Kamu?
  Article(
    id: 'a-8',
    topic: ArticleTopic.raket,
    title: 'Apa arti kode 3U, 4U, dan 5U di raket?',
    summary: 'Itu kelas berat raket. Makin besar angkanya, justru makin ringan raketnya.',
    body:
        'Keliru: Angka besar berarti raketnya berat.\n'
        'Benar: Angka besar justru raketnya ringan.\n\n'
        'Selisihnya cuma beberapa gram, tapi **terasa setelah ratusan ayunan**. Raket yang ringan juga lebih mudah digerakkan cepat.\n\n'
        'Catatan: Beratnya dihitung tanpa senar.',
    publishedAt: DateTime(2026, 12, 4),
    sourceName: 'Central Sports',
    sourceUrl: 'https://centralsports.co.uk/blogs/badminton-blog/badminton-racket-weight-guide-uk-3u-vs-4u-vs-5u',
    itemsTitle: 'Kelas berat raket',
    items: [
      ArticleItem(
        name: '3U',
        description: '85–89 gram. Paling berat.',
        imagePath: articleArt('3u'),
      ),
      ArticleItem(
        name: '4U',
        description: '80–84 gram. Di tengah.',
        imagePath: articleArt('4u'),
      ),
      ArticleItem(
        name: '5U',
        description: '75–79 gram. Paling ringan.',
        imagePath: articleArt('5u'),
      ),
    ],
  ),
  Article(
    id: 'a-9',
    topic: ArticleTopic.raket,
    title: 'Head heavy, even, atau head light, apa bedanya?',
    summary: 'Bedanya di letak beratnya: di kepala, di tengah, atau di gagang raket.',
    body:
        'Keliru: Head heavy pasti membuat pukulan lebih kuat.\n'
        'Benar: Tenaga tetap datang dari teknik dan cara mengayun.',
    publishedAt: DateTime(2026, 12, 3),
    sourceName: 'Badminton Warehouse',
    sourceUrl: 'https://www.badmintonwarehouse.com/blogs/news/badminton-racket-balance-point-explained',
    itemsTitle: 'Di mana beratnya?',
    items: [
      ArticleItem(
        name: 'Head heavy',
        description:
            'Berat di kepala raket. Butuh usaha lebih saat adu pukulan cepat.',
        imagePath: articleArt('kepala-berat'),
      ),
      ArticleItem(
        name: 'Even balance',
        description: 'Berat di tengah. Seimbang di antara keduanya.',
        imagePath: articleArt('seimbang'),
      ),
      ArticleItem(
        name: 'Head light',
        description: 'Berat di gagang. Lebih mudah ganti arah.',
        imagePath: articleArt('kepala-ringan'),
      ),
    ],
  ),
  Article(
    id: 'a-10',
    topic: ArticleTopic.senar,
    title: 'Senar kencang, apa pasti lebih baik?',
    summary:
        'Belum tentu. Untuk pemain baru, senar 22–24 lbs malah lebih cocok.',
    body:
        'Mulai dari berapa?\n'
        '- 20–22 lbs: Anak-anak atau pemain yang sangat baru.\n'
        '- 22–24 lbs: Pemain di 12 bulan pertamanya.\n\n'
        'Keliru: Ikuti saja tegangan senar pemain profesional.\n'
        'Benar: Pemula lebih cocok dengan senar yang lebih kendur.\n\n'
        'Catatan: Lbs (pon) adalah satuan tegangan senar.',
    publishedAt: DateTime(2026, 12, 2),
    sourceName: 'Central Sports',
    sourceUrl:
        'https://centralsports.co.uk/pages/badminton-string-tension-guide',
    itemsTitle: 'Kendur atau kencang?',
    items: [
      ArticleItem(
        name: 'Lebih kendur',
        description: '+ Tetap enak walau tidak kena tengah; + Tenaga lebih mudah keluar; + Ramah untuk lengan dan bahu',
        imagePath: articleArt('kendur'),
      ),
      ArticleItem(
        name: 'Lebih kencang',
        description:
            '+ Kontrol lebih tajam; - Butuh ayunan yang sudah terlatih',
        imagePath: articleArt('kencang'),
      ),
    ],
  ),
  Article(
    id: 'a-11',
    topic: ArticleTopic.grip,
    title: 'Grip handuk dan overgrip, bedanya apa?',
    summary:
        'Grip handuk menyerap keringat. Overgrip menambah tebal gagang raket.',
    body:
        'Kamu cocok yang mana?\n'
        '- Tangan mudah berkeringat: Pakai grip handuk.\n'
        '- Gagang terasa kekecilan: Tambah satu lapis overgrip.',
    publishedAt: DateTime(2026, 12, 1),
    sourceName: 'Decathlon',
    sourceUrl: 'https://decathlon.com/blogs/sports-advice/how-to-choose-your-badminton-grip-or-overgrip',
    itemsTitle: 'Dua jenis grip',
    items: [
      ArticleItem(
        name: 'Grip handuk',
        description: '+ Menyerap keringat; Dibuat dari katun',
        imagePath: articleArt('handuk'),
      ),
      ArticleItem(
        name: 'Overgrip',
        description:
            '+ Menambah tebal gagang; Lapisan tipis di atas grip bawaan',
        imagePath: articleArt('overgrip'),
      ),
    ],
  ),
  Article(
    id: 'a-12',
    topic: ArticleTopic.kok,
    title: 'Ada berapa helai bulu di satu shuttlecock?',
    summary:
        'Sekitar 16 helai bulu angsa atau bebek, ditancapkan pada dasar gabus.',
    body:
        'Isi satu shuttlecock bulu:\n'
        '- Sekitar 16 helai: Bulu yang saling menumpuk.\n'
        '- 4,75–5,50 gram: Berat seluruhnya.\n'
        '- Gabus: Dasarnya, berbentuk setengah bola.\n\n'
        'Penasaran? Lain kali kamu membuka tabung baru, **coba hitung bulunya**.',
    publishedAt: DateTime(2026, 11, 30),
    sourceName: 'Wikipedia',
    sourceUrl: 'https://en.wikipedia.org/wiki/Shuttlecock',
    itemsTitle: 'Bulu atau sintetis?',
    items: [
      ArticleItem(
        name: 'Shuttlecock bulu',
        description: '- Rapuh, cepat rusak; Dari bulu angsa atau bebek',
        imagePath: articleArt('bulu'),
      ),
      ArticleItem(
        name: 'Shuttlecock sintetis',
        description: '+ Lebih awet; Dibuat karena bulu asli rapuh',
        imagePath: articleArt('sintetis'),
      ),
    ],
  ),
  Article(
    id: 'a-13',
    topic: ArticleTopic.kok,
    title: 'Apa arti angka 76–79 di tabung shuttlecock?',
    summary: 'Itu kecepatannya. Makin kecil angkanya, makin lambat lajunya.',
    body:
        'Kapan pilih angka kecil?\n'
        'Di tempat yang **panas, lembap, atau tinggi** dari permukaan laut, karena udara memengaruhi laju shuttlecock.\n\n'
        'Shuttlecock di GOR-mu terasa terlalu cepat atau lambat? **Cek angka di tabungnya.**\n\n'
        'Catatan: Ada juga tabung yang memakai angka 1 sampai 4.',
    publishedAt: DateTime(2026, 11, 29),
    sourceName: 'Decathlon',
    sourceUrl: 'https://www.decathlon.com/blogs/sports-advice/how-to-choose-the-right-shuttlecock',
    itemsTitle: 'Dari lambat ke cepat',
    items: [
      ArticleItem(
        name: '76',
        description: 'Paling lambat.',
        imagePath: articleArt('76'),
      ),
      ArticleItem(name: '77', imagePath: articleArt('77')),
      ArticleItem(name: '78', imagePath: articleArt('78')),
      ArticleItem(
        name: '79',
        description: 'Paling cepat.',
        imagePath: articleArt('79'),
      ),
    ],
  ),
  Article(
    id: 'a-14',
    topic: ArticleTopic.kok,
    title: 'Seberapa cepat smash tercepat di dunia?',
    summary: '565 km/jam. Rekor Guinness ini milik Satwiksairaj Rankireddy, pemain ganda dari India.',
    body:
        'Kenapa tetap jatuh di dalam lapangan?\n'
        'Shuttlecock sangat ringan, jadi **melesat cepat di awal**. Tapi bulunya juga membuatnya **cepat melambat**.',
    publishedAt: DateTime(2026, 11, 28),
    sourceName: 'Guinness World Records',
    sourceUrl: 'https://www.guinnessworldrecords.com/world-records/92507-fastest-badminton-hit-male',
    itemsTitle: 'Rekor smash tercepat',
    items: [
      ArticleItem(
        name: '565 km/jam',
        description: 'Jauh lebih cepat dari mobil Formula\u00A01. Tercatat 14 April 2023 di pabrik Yonex di Soka, Jepang.',
        imagePath: articleArt('79'),
      ),
    ],
  ),
  Article(
    id: 'a-15',
    topic: ArticleTopic.sepatu,
    title: 'Kenapa sepatu lari tidak cocok untuk badminton?',
    summary: 'Kurang stabil untuk gerak ke samping, jadi pergelangan kaki lebih berisiko terkilir.',
    body:
        'Badminton penuh **gerak ke samping, berhenti mendadak, dan lompatan**. Sepatumu harus siap untuk semuanya.\n\n'
        'Keliru: Bentuknya mirip, jadi fungsinya sama saja.\n'
        'Benar: Bedanya di kestabilan dan cengkeraman sol.',
    publishedAt: DateTime(2026, 11, 27),
    sourceName: 'Victor Indonesia',
    sourceUrl: 'https://id.victorsport.com/blog/article/why-are-badminton-shoes-a-must',
    photoCredit:
        'Foto: E. Setyawardani, P. Milošević, G. Capron (CC BY-SA), Wikimedia',
    itemsTitle: 'Bedanya di mana?',
    items: [
      ArticleItem(
        name: 'Sepatu lari',
        description:
            '- Tumit lebih tinggi; - Bantalan empuk; - Banyak bagian jaring',
        imagePath: articleArt('lari'),
      ),
      ArticleItem(
        name: 'Sepatu badminton',
        description: '+ Stabil ke samping; + Sol karet antiselip; + Tahan aus',
        imagePath: articleArt('badminton'),
      ),
    ],
  ),
];
