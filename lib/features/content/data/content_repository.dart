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

/// Isi awal mode lokal, ditulis tim YukBadmin. Tanpa kutipan atau tautan
/// karangan: sumber hanya diisi admin dengan tautan asli.
final seedArticles = <Article>[
  Article(
    id: 'a-1',
    topic: ArticleTopic.teknik,
    title: 'Main terus tapi tidak naik level? Mulai dari langkah kaki',
    summary: 'Pukulan bagus percuma kalau telat sampai ke kok. Latih langkah kaki dulu.',
    body:
        'Banyak pemain merasa mentok padahal sudah rutin main. Penyebab paling sering bukan pukulan, tetapi langkah kaki: telat bergerak, langkah terlalu besar, dan tidak kembali ke tengah.\n\n'
        'Coba tiga kebiasaan ini selama dua minggu:\n'
        '1. Lompatan kecil (split step) tepat saat lawan memukul, supaya badan siap ke arah mana pun.\n'
        '2. Setelah memukul, kembali ke tengah lapangan sebelum melihat hasil pukulanmu.\n'
        '3. Langkah terakhir ke kok memakai kaki raket di depan, supaya bisa mendorong balik dengan cepat.\n\n'
        'Minta teman merekam satu gim dari belakang lapangan. Lihat kapan kamu masih berdiri diam saat lawan memukul.',
    publishedAt: DateTime(2026, 11, 28),
  ),
  Article(
    id: 'a-2',
    topic: ArticleTopic.teknik,
    title: 'Pegangan forehand dan backhand yang benar',
    summary: 'Pegang raket seperti berjabat tangan, lalu geser ibu jari untuk backhand.',
    body:
        'Pegangan forehand: pegang gagang seperti berjabat tangan, dengan bentuk V antara ibu jari dan telunjuk di sisi gagang. Jangan menggenggam terlalu erat; genggaman longgar membuat pergelangan bisa melecut.\n\n'
        'Pegangan backhand: dari pegangan forehand, putar raket sedikit dan letakkan ibu jari menempel di sisi lebar gagang. Ibu jari inilah yang mendorong kok.\n\n'
        'Latihan cepat: pantulkan kok ke atas bergantian forehand dan backhand sambil berganti pegangan. Kalau sudah lancar 20 kali tanpa jatuh, pindah ke latihan dinding.',
    publishedAt: DateTime(2026, 11, 25),
  ),
  Article(
    id: 'a-3',
    topic: ArticleTopic.fisik,
    title: 'Pemanasan 10 menit sebelum main',
    summary: 'Jalan cepat, gerakan sendi, lalu bayangan langkah kaki. Cukup 10 menit.',
    body:
        'Pemanasan mengurangi risiko cedera betis dan pergelangan kaki, dua cedera yang paling sering di badminton.\n\n'
        '- 3 menit: jalan cepat atau lari kecil mengelilingi lapangan.\n'
        '- 3 menit: putar bahu, pergelangan tangan, pinggul, dan pergelangan kaki.\n'
        '- 4 menit: latihan bayangan, yaitu bergerak ke enam sudut lapangan tanpa kok.\n\n'
        'Peregangan lama (menahan posisi 30 detik) lebih cocok setelah main, bukan sebelum.',
    publishedAt: DateTime(2026, 11, 22),
  ),
  Article(
    id: 'a-4',
    topic: ArticleTopic.strategi,
    title: 'Ganda: kapan sejajar, kapan depan-belakang',
    summary: 'Menyerang: depan-belakang. Bertahan: sejajar kiri-kanan. Pindah begitu kok naik.',
    body:
        'Saat timmu menyerang (kok turun ke lapangan lawan), berdirilah depan-belakang: pemain belakang memukul, pemain depan menunggu bola tanggung di net.\n\n'
        'Saat timmu bertahan (kamu baru mengangkat kok tinggi), berdirilah sejajar kiri-kanan supaya smash lawan ke mana pun bisa dijangkau.\n\n'
        'Kuncinya: begitu kamu mengangkat kok, langsung pindah ke posisi sejajar. Jangan menunggu lawan memukul.',
    publishedAt: DateTime(2026, 11, 19),
  ),
  Article(
    id: 'a-5',
    topic: ArticleTopic.mental,
    title: 'Tenang lagi setelah salah pukul',
    summary: 'Buat rutinitas singkat di antara poin supaya satu kesalahan tidak jadi tiga.',
    body:
        'Kesalahan beruntun biasanya datang dari kepala yang masih memikirkan poin sebelumnya.\n\n'
        'Coba rutinitas lima detik: tarik napas panjang, rapikan senar dengan jari, lalu tentukan satu rencana sederhana untuk poin berikutnya ("servis pendek", "angkat ke belakang").\n\n'
        'Rencana kecil lebih mudah dijalankan daripada "jangan salah lagi".',
    publishedAt: DateTime(2026, 11, 16),
  ),
  Article(
    id: 'a-6',
    topic: ArticleTopic.raket,
    title: 'Arti 3U, 4U, dan 5U pada raket',
    summary: 'Makin besar angkanya, makin ringan raketnya. Pemula biasanya nyaman di 4U atau 5U.',
    body:
        'Kode U menunjukkan berat raket tanpa senar:\n'
        '- 3U: 85–89 gram\n'
        '- 4U: 80–84 gram\n'
        '- 5U: 75–79 gram\n\n'
        'Raket ringan lebih mudah diayun dan cepat untuk bertahan, cocok untuk pemula dan pemain ganda depan. Raket lebih berat terasa stabil dan menambah tenaga, tetapi lebih cepat membuat lengan lelah.\n\n'
        'Kalau ragu, mulai dari 4U. Cek juga di Saran Perlengkapan untuk rekomendasi sesuai gaya mainmu.',
    publishedAt: DateTime(2026, 11, 27),
  ),
  Article(
    id: 'a-7',
    topic: ArticleTopic.raket,
    title: 'Kepala berat, seimbang, atau kepala ringan?',
    summary: 'Titik berat menentukan rasa raket: tenaga smash atau kecepatan bertahan.',
    body:
        'Kepala berat: titik berat dekat kepala raket. Smash terasa bertenaga, tetapi raket lebih lambat dikembalikan. Cocok untuk pemain tunggal yang suka menyerang.\n\n'
        'Kepala ringan: titik berat dekat gagang. Raket cepat untuk bertahan dan permainan net. Cocok untuk pemain depan di ganda.\n\n'
        'Seimbang: di antara keduanya. Pilihan aman kalau belum tahu gaya mainmu.',
    publishedAt: DateTime(2026, 11, 24),
  ),
  Article(
    id: 'a-8',
    topic: ArticleTopic.senar,
    title: 'Tegangan senar untuk pemain baru',
    summary: 'Tegangan rendah lebih memantul dan memaafkan pukulan yang meleset dari tengah.',
    body:
        'Tegangan diukur dalam lbs. Tegangan rendah (sekitar 20–24 lbs) membuat kok lebih mudah memantul jauh dan lebih ramah untuk pukulan yang tidak tepat di tengah senar.\n\n'
        'Tegangan tinggi memberi kontrol lebih tajam, tetapi butuh teknik dan tenaga yang baik. Tegangan terlalu tinggi untuk raket tertentu juga bisa merusak frame, jadi ikuti batas yang tertulis di raket.\n\n'
        'Senar tipis memantul lebih baik; senar tebal lebih awet.',
    publishedAt: DateTime(2026, 11, 21),
  ),
  Article(
    id: 'a-9',
    topic: ArticleTopic.sepatu,
    title: 'Kenapa sepatu badminton, bukan sepatu lari',
    summary: 'Badminton banyak gerak ke samping. Sepatu lari tidak dirancang untuk itu.',
    body:
        'Sepatu lari dibuat untuk gerak lurus ke depan dengan sol tebal. Di lapangan badminton, sol tebal membuat pergelangan kaki lebih mudah terkilir saat berhenti mendadak atau bergerak ke samping.\n\n'
        'Sepatu badminton punya sol tipis berbahan karet yang mencengkeram lantai, penahan di sisi samping, dan bantalan di tumit untuk lompatan.\n\n'
        'Pakai sepatu ini khusus di lapangan supaya solnya tetap bersih dan tidak licin.',
    publishedAt: DateTime(2026, 11, 18),
  ),
  Article(
    id: 'a-10',
    topic: ArticleTopic.grip,
    title: 'Kapan mengganti grip raket',
    summary: 'Grip yang licin membuat genggaman terlalu erat. Ganti begitu mulai licin atau robek.',
    body:
        'Grip sintetis terasa halus dan mudah dibersihkan; grip handuk menyerap keringat lebih baik tetapi cepat kotor.\n\n'
        'Ganti grip kalau sudah licin, robek, atau terasa keras. Genggaman yang licin membuatmu tanpa sadar menggenggam terlalu erat, dan itu membuat pergelangan kaku.\n\n'
        'Grip juga mengatur tebal gagang. Kalau gagang terasa kecil di tangan, tambahkan satu lapis grip.',
    publishedAt: DateTime(2026, 11, 15),
  ),
];
